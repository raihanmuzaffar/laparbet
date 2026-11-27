<?php

namespace App\Http\Controllers\Api\V1;

use App\Events\ChatMessageSent;
use App\Http\Controllers\Controller;
use App\Models\ChatMessage;
use App\Models\ChatParticipant;
use App\Models\ChatRoom;
use App\Models\Order;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class ChatController extends Controller
{
    public function index(Request $request, Order $order): JsonResponse
    {
        $room = $this->authorizedRoom($request, $order);

        $messages = $room->messages()
            ->with('sender:id,name')
            ->latest()
            ->paginate(30);

        return response()->json([
            'message' => 'Riwayat chat berhasil diambil.',
            'data' => [
                'room' => [
                    'id' => $room->id,
                    'order_id' => $room->order_id,
                    'status' => $room->status,
                ],
                'messages' => $messages,
            ],
        ]);
    }

    public function store(Request $request, Order $order): JsonResponse
    {
        $room = $this->authorizedRoom($request, $order);

        abort_unless($room->status === 'active', 409, 'Ruang chat sudah ditutup.');

        $validated = $request->validate([
            'body' => ['required', 'string', 'min:1', 'max:5000'],
        ]);

        $body = trim($validated['body']);

        if ($body === '') {
            throw ValidationException::withMessages([
                'body' => ['Pesan tidak boleh hanya berisi spasi.'],
            ]);
        }

        $message = $room->messages()->create([
            'sender_id' => $request->user()->id,
            'type' => 'text',
            'body' => $body,
        ]);

        $message->load('sender:id,name');

        broadcast(new ChatMessageSent($message))->toOthers();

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
                ],
            ],
        ], 201);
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
