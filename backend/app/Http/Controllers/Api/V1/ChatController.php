<?php

namespace App\Http\Controllers\Api\V1;

use App\Events\ChatMessageSent;
use App\Events\ChatReceiptUpdated;
use App\Events\ChatTyping;
use App\Http\Controllers\Controller;
use App\Models\ChatMessage;
use App\Models\ChatParticipant;
use App\Models\ChatRoom;
use App\Models\Order;
use App\Notifications\DomainUserNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class ChatController extends Controller
{
    public function index(Request $request, Order $order): JsonResponse
    {
        $room = $this->authorizedRoom($request, $order);
        $order->load(['restaurant:id,name', 'items:id,order_id,menu_name,quantity,unit_price,notes,customization_snapshot']);

        $query = $room->messages()
            ->with('sender:id,name')
            ->orderByDesc('id');
        if ($request->filled('before_id')) $query->where('id', '<', $request->integer('before_id'));
        $messages = $query->paginate(min(max($request->integer('per_page', 30), 1), 50));

        return response()->json([
            'message' => 'Riwayat chat berhasil diambil.',
            'data' => [
                'room' => [
                    'id' => $room->id,
                    'order_id' => $room->order_id,
                    'status' => $room->status,
                    'order_number' => $order->order_number,
                    'restaurant' => $order->restaurant?->name,
                    'order_status' => $order->status,
                    'items' => $order->items->map(fn ($item) => [
                        'menu_name' => $item->menu_name, 'quantity' => $item->quantity,
                        'unit_price' => $item->unit_price, 'notes' => $item->notes,
                        'customization_snapshot' => $item->customization_snapshot,
                    ]),
                    'modification_requests' => $order->modificationRequests()->with(['additionalPayment.payment:id,status,amount', 'refund:id,order_modification_request_id,status,amount'])->latest()->get(['id', 'status', 'reason', 'snapshot_before', 'snapshot_after', 'price_before', 'price_after', 'price_delta', 'financial_status', 'created_at']),
                ],
                'messages' => $messages,
            ],
        ]);
    }

    public function conversations(Request $request): JsonResponse
    {
        $userId = (int) $request->user()->id;
        $participants = ChatParticipant::query()->where('user_id', $userId)->whereNull('left_at')
            ->with(['room.order.restaurant', 'room.latestMessage.sender', 'room.participants' => fn ($q) => $q->whereNull('left_at')->with('user:id,name')])
            ->orderByDesc(ChatMessage::query()->select('created_at')->whereColumn('chat_room_id', 'chat_participants.chat_room_id')->latest('id')->limit(1))
            ->paginate(min(max($request->integer('per_page', 20), 1), 50));
        $rows = $participants->getCollection()->map(function (ChatParticipant $participant) use ($userId): array {
            $room = $participant->room;
            $last = $room->latestMessage;
            $unread = $room->messages()->where('sender_id', '!=', $userId)
                ->when($participant->last_read_message_id, fn ($q, $id) => $q->where('id', '>', $id))->count();
            $other = $room->participants->first(fn (ChatParticipant $item) => (int) $item->user_id !== $userId)?->user;
            return [
                'room_id' => $room->id, 'order_id' => $room->order_id, 'room_status' => $room->status,
                'order' => ['id' => $room->order?->id, 'number' => $room->order?->order_number, 'status' => $room->order?->status, 'restaurant' => $room->order?->restaurant?->name],
                'counterpart' => $other?->only(['id', 'name']),
                'last_message' => $last ? ['id' => $last->id, 'sender_id' => $last->sender_id, 'body' => $last->body, 'created_at' => $last->created_at?->toISOString()] : null,
                'unread_count' => $unread,
            ];
        });
        return response()->json(['data' => [...$participants->toArray(), 'data' => $rows->values()]]);
    }

    public function store(Request $request, Order $order): JsonResponse
    {
        $room = $this->authorizedRoom($request, $order);

        abort_unless($room->status === 'active', 409, 'Ruang chat sudah ditutup.');

        $validated = $request->validate([
            'body' => ['required', 'string', 'min:1', 'max:5000'],
            'client_message_id' => ['nullable', 'uuid'],
        ]);

        $body = trim($validated['body']);

        if ($body === '') {
            throw ValidationException::withMessages([
                'body' => ['Pesan tidak boleh hanya berisi spasi.'],
            ]);
        }

        $message = DB::transaction(function () use ($room, $request, $validated, $body): ChatMessage {
            $lockedRoom = ChatRoom::query()->whereKey($room->id)->lockForUpdate()->firstOrFail();
            $clientId = $validated['client_message_id'] ?? null;
            if ($clientId) {
                $existing = $lockedRoom->messages()->where('sender_id', $request->user()->id)->where('client_message_id', $clientId)->first();
                if ($existing) {
                    if ($existing->body !== $body) abort(409, 'Client message ID sudah digunakan untuk isi pesan lain.');
                    return $existing;
                }
            }
            return $lockedRoom->messages()->create([
                'sender_id' => $request->user()->id, 'type' => 'text', 'body' => $body, 'client_message_id' => $clientId,
            ]);
        }, 3);

        $message->load('sender:id,name');
        if ($message->wasRecentlyCreated) {
            broadcast(new ChatMessageSent($message))->toOthers();
            $room->participants()->whereNull('left_at')->where('user_id', '!=', $request->user()->id)->with('user')->get()->each(function (ChatParticipant $participant) use ($order): void {
                $participant->user?->notify(new DomainUserNotification([
                    'title' => 'Pesan baru', 'message' => 'Anda menerima pesan baru terkait pesanan '.$order->order_number.'.',
                    'type' => 'chat_message', 'resource_type' => 'chat', 'resource_id' => $order->id,
                    'action_url' => '/orders/'.$order->id.'/chat',
                ]));
            });
        }

        return response()->json([
            'message' => 'Pesan berhasil dikirim.',
            'data' => [
                'message' => [
                    'id' => $message->id,
                    'chat_room_id' => $message->chat_room_id,
                    'sender' => $message->sender?->only(['id', 'name']),
                    'type' => $message->type,
                    'body' => $message->body,
                    'created_at' => $message->created_at?->toISOString(),
                    'client_message_id' => $message->client_message_id,
                    'delivered_at' => $message->delivered_at?->toISOString(),
                    'read_at' => $message->read_at?->toISOString(),
                ],
            ],
        ], $message->wasRecentlyCreated ? 201 : 200);
    }

    public function receipt(Request $request, Order $order, string $status): JsonResponse
    {
        abort_unless(in_array($status, ['read', 'delivered'], true), 404);
        $room = $this->authorizedRoom($request, $order);
        $participant = $room->participants()->where('user_id', $request->user()->id)->whereNull('left_at')->firstOrFail();
        $lastId = $room->messages()->where('sender_id', '!=', $request->user()->id)->max('id');
        if ($lastId) {
            $column = $status === 'read' ? 'last_read_message_id' : 'last_delivered_message_id';
            if ((int) ($participant->{$column} ?? 0) < (int) $lastId) $participant->forceFill([$column => $lastId])->save();
            $room->messages()->where('sender_id', '!=', $request->user()->id)->where('id', '<=', $lastId)->whereNull($status.'_at')->update([$status.'_at' => now()]);
            broadcast(new ChatReceiptUpdated($room, (int) $request->user()->id, (int) $lastId, $status))->toOthers();
        }
        return response()->json(['message' => 'Status pesan diperbarui.', 'data' => ['message_id' => $lastId, 'status' => $status]]);
    }

    public function readReceipt(Request $request, Order $order): JsonResponse
    {
        return $this->receipt($request, $order, 'read');
    }

    public function deliveredReceipt(Request $request, Order $order): JsonResponse
    {
        return $this->receipt($request, $order, 'delivered');
    }

    public function typing(Request $request, Order $order): JsonResponse
    {
        $data = $request->validate(['typing' => ['required', 'boolean']]);
        $room = $this->authorizedRoom($request, $order);
        abort_unless($room->status === 'active', 409, 'Ruang chat sudah ditutup.');
        broadcast(new ChatTyping($room, $request->user(), (bool) $data['typing']))->toOthers();
        return response()->json(['message' => 'Status mengetik dikirim.']);
    }

    private function authorizedRoom(Request $request, Order $order): ChatRoom
    {
        $room = ChatRoom::query()
            ->where('order_id', $order->id)
            ->firstOrFail();

        $isParticipant = ChatParticipant::query()
            ->where('chat_room_id', $room->id)
            ->where('user_id', $request->user()->id)
            ->whereNull('left_at')
            ->exists();

        abort_unless($isParticipant, 403, 'Anda bukan peserta ruang chat ini.');

        return $room;
    }
}
