<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\MenuItem;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\OrderModificationRequest;
use App\Models\Restaurant;
use App\Notifications\DomainUserNotification;
use App\Services\MenuCustomizationPricing;
use App\Services\OrderModificationFinancialService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class OrderModificationController extends Controller
{
    public function store(Request $request, Restaurant $restaurant, Order $order): JsonResponse
    {
        abort_unless($restaurant->user_id === $request->user()->id && $order->restaurant_id === $restaurant->id, 404);
        $data = $request->validate([
            'reason' => ['required', 'string', 'min:3', 'max:1000'],
            'changes' => ['required', 'array', 'min:1', 'max:30'],
            'changes.*.order_item_id' => ['required', 'integer', 'distinct'],
            'changes.*.menu_item_id' => ['nullable', 'integer'],
            'changes.*.quantity' => ['required', 'integer', 'min:0', 'max:99'],
            'changes.*.customization_option_ids' => ['sometimes', 'array', 'max:30'],
            'changes.*.customization_option_ids.*' => ['integer', 'distinct'],
            'changes.*.notes' => ['nullable', 'string', 'max:1000'],
        ]);
        $change = DB::transaction(function () use ($order, $restaurant, $request, $data): OrderModificationRequest {
            $lockedOrder = Order::query()->whereKey($order->id)->lockForUpdate()->firstOrFail();
            abort_unless(in_array($lockedOrder->status, ['pending', 'confirmed', 'preparing'], true), 409, 'Status order tidak mengizinkan perubahan item.');
            $payment = $lockedOrder->payments()->lockForUpdate()->first();
            abort_unless($payment && ($payment->payment_method === 'cod' || $payment->status === 'paid'), 409, 'Pembayaran order belum terverifikasi.');
            abort_if($lockedOrder->modificationRequests()->where('status', 'pending')->exists(), 409, 'Masih ada permintaan perubahan yang menunggu respons.');
            [$after, $newSubtotal] = $this->resolve($lockedOrder, $restaurant, $data['changes']);
            $newTotal = $newSubtotal + (int) $lockedOrder->delivery_fee + (int) $lockedOrder->service_fee - (int) $lockedOrder->discount;
            $before = $this->orderSnapshot($lockedOrder);
            $delta = $newTotal - (int) $lockedOrder->total;
            return $lockedOrder->modificationRequests()->create([
                'restaurant_id' => $restaurant->id, 'created_by' => $request->user()->id,
                'status' => 'pending', 'reason' => $data['reason'], 'changes' => $data['changes'],
                'snapshot_before' => $before, 'snapshot_after' => $after,
                'price_before' => $lockedOrder->total, 'price_after' => $newTotal, 'price_delta' => $delta,
                'financial_status' => $delta === 0 || $payment->payment_method === 'cod' ? 'not_required' : ($delta > 0 ? 'additional_payment_unavailable' : 'refund_review_required'),
                'expires_at' => now()->addHours(24),
            ]);
        }, 3);
        $order->user->notify(new DomainUserNotification(['title' => 'Permintaan perubahan pesanan', 'message' => $data['reason'], 'type' => 'order_modification', 'resource_type' => 'order_modification', 'resource_id' => $change->id, 'action_url' => '/orders/'.$order->id.'/modifications/'.$change->id]));
        return response()->json(['data' => $change], 201);
    }

    public function index(Request $request, Order $order): JsonResponse
    {
        abort_unless($order->user_id === $request->user()->id || $order->restaurant?->user_id === $request->user()->id, 404);
        return response()->json(['data' => $order->modificationRequests()->with(['additionalPayment.payment:id,payment_number,status,amount', 'refund'])->latest()->get()]);
    }

    public function respond(Request $request, Order $order, OrderModificationRequest $modification): JsonResponse
    {
        abort_unless($order->user_id === $request->user()->id && $modification->order_id === $order->id, 404);
        $data = $request->validate(['decision' => ['required', 'in:approve,reject'], 'note' => ['nullable', 'string', 'max:1000']]);
        $result = DB::transaction(function () use ($order, $modification, $data): OrderModificationRequest {
            $lockedOrder = Order::query()->whereKey($order->id)->lockForUpdate()->firstOrFail();
            $change = OrderModificationRequest::query()->whereKey($modification->id)->lockForUpdate()->firstOrFail();
            abort_unless($change->status === 'pending' && (! $change->expires_at || $change->expires_at->isFuture()), 409, 'Permintaan sudah diproses atau kedaluwarsa.');
            if ($data['decision'] === 'reject') {
                $change->update(['status' => 'rejected', 'customer_note' => $data['note'] ?? null, 'responded_at' => now()]);
                return $change->fresh();
            }
            abort_unless(in_array($lockedOrder->status, ['pending', 'confirmed', 'preparing'], true), 409, 'Status order sudah berubah.');
            $payment = $lockedOrder->payments()->lockForUpdate()->firstOrFail();
            abort_unless($payment->payment_method === 'cod' || $payment->status === 'paid', 409, 'Status pembayaran tidak mengizinkan perubahan.');
            if ($this->orderSnapshot($lockedOrder) != $change->snapshot_before) {
                $change->update(['status' => 'expired', 'responded_at' => now(), 'customer_note' => 'Snapshot order berubah sebelum persetujuan.']);
                return $change->fresh();
            }
            if ($payment->payment_method === 'midtrans' && $change->price_delta > 0) {
                app(OrderModificationFinancialService::class)->createAdditionalPayment($change, $payment);
                return $change->fresh(['additionalPayment.payment', 'refund']);
            }
            if ($payment->payment_method === 'midtrans' && $change->price_delta < 0) {
                app(OrderModificationFinancialService::class)->createManualRefund($change, $payment);
                return $change->fresh(['additionalPayment.payment', 'refund']);
            }
            $restaurant = $lockedOrder->restaurant;
            [$after, $newSubtotal] = $this->resolve($lockedOrder, $restaurant, $change->changes);
            abort_unless($newSubtotal + $lockedOrder->delivery_fee + $lockedOrder->service_fee - $lockedOrder->discount === $change->price_after, 409, 'Harga katalog berubah; seller harus mengajukan ulang permintaan.');
            foreach ($change->changes as $row) {
                $item = $lockedOrder->items()->whereKey($row['order_item_id'])->lockForUpdate()->firstOrFail();
                $oldMenu = MenuItem::query()->whereKey($item->menu_item_id)->lockForUpdate()->first();
                if ($oldMenu?->stock !== null) $oldMenu->increment('stock', $item->quantity);
                if (empty($row['menu_item_id']) || (int) $row['quantity'] === 0) { $item->delete(); continue; }
                $menu = MenuItem::query()->whereKey($row['menu_item_id'])->firstOrFail();
                $menu = MenuItem::query()->whereKey($menu->id)->lockForUpdate()->firstOrFail();
                abort_unless($menu->restaurant_id === $restaurant->id && $menu->is_available && $menu->hasStock((int) $row['quantity']), 409, 'Menu pengganti berubah atau stok tidak cukup.');
                if ($menu->stock !== null) $menu->decrement('stock', (int) $row['quantity']);
                $priced = app(MenuCustomizationPricing::class)->resolve($menu, array_map('intval', $row['customization_option_ids'] ?? []));
                $item->update(['menu_item_id' => $menu->id, 'menu_name' => $menu->name, 'menu_image_path' => $menu->image_path, 'unit_price' => $priced['unit_price'], 'quantity' => $row['quantity'], 'subtotal' => $priced['unit_price'] * $row['quantity'], 'notes' => $row['notes'] ?? null, 'customization_snapshot' => $priced['snapshot']]);
            }
            $lockedOrder->update(['subtotal' => $newSubtotal, 'total' => $change->price_after]);
            if ($payment->payment_method === 'cod') $payment->update(['amount' => $change->price_after]);
            $change->update(['status' => 'approved', 'customer_note' => $data['note'] ?? null, 'responded_at' => now(), 'snapshot_after' => $after]);
            return $change->fresh(['additionalPayment.payment', 'refund']);
        }, 3);
        if ($result->status === 'expired') return response()->json(['message' => 'Permintaan kedaluwarsa karena item order telah berubah.', 'data' => $result], 409);
        $message = match ($result->status) {
            'awaiting_additional_payment' => 'Customer menyetujui; pembayaran tambahan menunggu.',
            'awaiting_refund' => 'Customer menyetujui; refund menunggu tindak lanjut admin.',
            'approved' => 'Customer menyetujui perubahan.',
            default => 'Customer menolak perubahan.',
        };
        $result->creator->notify(new DomainUserNotification(['title' => 'Respons perubahan pesanan', 'message' => $message.(($data['note'] ?? '') ? ' Catatan: '.$data['note'] : ''), 'type' => 'order_modification_'.$result->status, 'resource_type' => 'order_modification', 'resource_id' => $result->id, 'action_url' => '/orders/'.$order->id]));
        return response()->json(['data' => $result]);
    }

    private function resolve(Order $order, Restaurant $restaurant, array $changes): array
    {
        $items = $order->items()->get()->keyBy('id');
        $resolved = [];
        $subtotal = 0;
        $changedIds = collect($changes)->pluck('order_item_id')->map(fn ($id) => (int) $id);
        abort_if($changedIds->unique()->count() !== count($changes) || $changedIds->diff($items->keys())->isNotEmpty(), 422, 'Item yang diubah tidak termasuk dalam order ini.');
        foreach ($items as $item) {
            $row = collect($changes)->firstWhere('order_item_id', $item->id);
            if ($row === null) { $snap = $this->itemSnapshot($item); $resolved[] = $snap; $subtotal += $item->subtotal; continue; }
            if (empty($row['menu_item_id']) || (int) $row['quantity'] === 0) continue;
            $menu = MenuItem::query()->whereKey($row['menu_item_id'])->where('restaurant_id', $restaurant->id)->where('is_available', true)->first();
            abort_unless($menu && $menu->hasStock((int) $row['quantity']), 422, 'Menu pengganti tidak tersedia atau stok tidak cukup.');
            $priced = app(MenuCustomizationPricing::class)->resolve($menu, array_map('intval', $row['customization_option_ids'] ?? []));
            $price = $priced['unit_price'] * (int) $row['quantity']; $subtotal += $price;
            $resolved[] = ['order_item_id' => $item->id, 'menu_item_id' => $menu->id, 'menu_name' => $menu->name, 'unit_price' => $priced['unit_price'], 'quantity' => (int) $row['quantity'], 'subtotal' => $price, 'notes' => $row['notes'] ?? null, 'customization_snapshot' => $priced['snapshot']];
        }
        abort_if($resolved === [], 422, 'Order tidak dapat dikosongkan.');
        return [$resolved, $subtotal];
    }

    private function itemSnapshot(OrderItem $item): array
    {
        return $item->only(['id', 'menu_item_id', 'menu_name', 'unit_price', 'quantity', 'subtotal', 'notes', 'customization_snapshot']);
    }

    private function orderSnapshot(Order $order): array
    {
        return $order->items()->get()->map(fn (OrderItem $item) => $this->itemSnapshot($item))->sortBy('id')->values()->all();
    }
}
