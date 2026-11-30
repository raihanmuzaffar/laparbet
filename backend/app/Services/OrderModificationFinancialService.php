<?php

namespace App\Services;

use App\Models\MenuItem;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\OrderModificationPayment;
use App\Models\OrderModificationRefund;
use App\Models\OrderModificationRequest;
use App\Models\Payment;
use App\Models\User;
use App\Notifications\DomainUserNotification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/** Financial gate for post-payment order changes. */
class OrderModificationFinancialService
{
    public function createAdditionalPayment(OrderModificationRequest $modification, Payment $original): OrderModificationPayment
    {
        return DB::transaction(function () use ($modification, $original): OrderModificationPayment {
            $change = OrderModificationRequest::query()->whereKey($modification->id)->lockForUpdate()->firstOrFail();
            abort_unless($change->status === 'pending' && $change->price_delta > 0, 409, 'Permintaan tidak memerlukan pembayaran tambahan.');
            $existing = $change->additionalPayment()->lockForUpdate()->first();
            if ($existing) return $existing;
            $payment = Payment::query()->whereKey($original->id)->lockForUpdate()->firstOrFail();
            abort_unless($payment->payment_method === 'midtrans' && $payment->status === 'paid', 409, 'Pembayaran awal harus Midtrans paid.');
            $additional = $payment->user->payments()->create([
                'payment_number' => 'LADD-'.Str::ulid(), 'payment_method' => 'midtrans', 'provider' => 'midtrans',
                'status' => 'unpaid', 'amount' => $change->price_delta, 'currency' => 'IDR',
                'metadata' => ['kind' => 'order_modification_additional', 'modification_id' => $change->id,
                    'line_items' => [['id' => 'MOD-'.$change->id, 'name' => 'Tambahan perubahan pesanan '.$change->order_id, 'price' => $change->price_delta, 'quantity' => 1]],
                ],
            ]);
            $link = $change->additionalPayment()->create(['payment_id' => $additional->id, 'amount' => $change->price_delta]);
            $change->update(['status' => 'awaiting_additional_payment', 'financial_status' => 'additional_payment_pending', 'responded_at' => now()]);
            return $link->load('payment');
        }, 3);
    }

    public function createManualRefund(OrderModificationRequest $modification, Payment $original): OrderModificationRefund
    {
        return DB::transaction(function () use ($modification, $original): OrderModificationRefund {
            $change = OrderModificationRequest::query()->whereKey($modification->id)->lockForUpdate()->firstOrFail();
            abort_unless($change->status === 'pending' && $change->price_delta < 0, 409, 'Permintaan tidak memerlukan refund.');
            $existing = $change->refund()->lockForUpdate()->first();
            if ($existing) return $existing;
            $payment = Payment::query()->whereKey($original->id)->lockForUpdate()->firstOrFail();
            abort_unless($payment->payment_method === 'midtrans' && $payment->status === 'paid', 409, 'Refund hanya untuk pembayaran Midtrans paid.');
            $refund = $change->refund()->create(['payment_id' => $payment->id, 'amount' => abs($change->price_delta), 'status' => 'manual_review']);
            $refund->audits()->create(['to_status' => 'manual_review', 'note' => 'Refund parsial menunggu verifikasi admin.']);
            $change->update(['status' => 'awaiting_refund', 'financial_status' => 'refund_manual_review', 'responded_at' => now()]);
            return $refund;
        }, 3);
    }

    public function settleAdditionalPayment(Payment $payment): ?OrderModificationRequest
    {
        return DB::transaction(function () use ($payment): ?OrderModificationRequest {
            $additional = OrderModificationPayment::query()->where('payment_id', $payment->id)->lockForUpdate()->first();
            if (! $additional || $additional->applied_at) return null;
            $lockedPayment = Payment::query()->whereKey($payment->id)->lockForUpdate()->firstOrFail();
            if ($lockedPayment->status !== 'paid') return null;
            $change = OrderModificationRequest::query()->whereKey($additional->order_modification_request_id)->lockForUpdate()->firstOrFail();
            abort_unless($change->status === 'awaiting_additional_payment' && $change->price_delta === $additional->amount, 409, 'Pembayaran tambahan tidak lagi berlaku untuk permintaan ini.');
            $this->applyChange($change);
            $additional->update(['applied_at' => now()]);
            $change->update(['status' => 'approved', 'financial_status' => 'additional_payment_paid', 'responded_at' => now()]);
            return $change->fresh(['order.user', 'creator']);
        }, 3);
    }

    public function markRefundProcessing(OrderModificationRefund $refund, User $admin, string $reference, string $note): OrderModificationRefund
    {
        return $this->transitionRefund($refund, $admin, 'processing', $reference, null, $note);
    }

    public function completeManualRefund(OrderModificationRefund $refund, User $admin, string $reference, string $evidence, string $note): OrderModificationRefund
    {
        return DB::transaction(function () use ($refund, $admin, $reference, $evidence, $note): OrderModificationRefund {
            $locked = OrderModificationRefund::query()->whereKey($refund->id)->lockForUpdate()->firstOrFail();
            abort_unless(in_array($locked->status, ['manual_review', 'processing'], true), 409, 'Refund sudah terminal.');
            $change = OrderModificationRequest::query()->whereKey($locked->order_modification_request_id)->lockForUpdate()->firstOrFail();
            abort_unless($change->status === 'awaiting_refund', 409, 'Permintaan refund tidak lagi aktif.');
            $from = $locked->status;
            $locked->update(['status' => 'succeeded', 'provider_reference' => $reference, 'evidence_reference' => $evidence, 'processed_by' => $admin->id, 'processed_at' => now(), 'succeeded_at' => now()]);
            $locked->audits()->create(['actor_id' => $admin->id, 'from_status' => $from, 'to_status' => 'succeeded', 'note' => $note, 'reference' => $reference]);
            $this->applyChange($change);
            $change->update(['status' => 'approved', 'financial_status' => 'refund_succeeded', 'responded_at' => now()]);
            return $locked->fresh(['modification.order.user', 'modification.creator']);
        }, 3);
    }

    public function failRefund(OrderModificationRefund $refund, User $admin, string $note): OrderModificationRefund
    {
        return $this->transitionRefund($refund, $admin, 'failed', null, null, $note);
    }

    private function transitionRefund(OrderModificationRefund $refund, User $admin, string $to, ?string $reference, ?string $evidence, string $note): OrderModificationRefund
    {
        return DB::transaction(function () use ($refund, $admin, $to, $reference, $evidence, $note): OrderModificationRefund {
            $locked = OrderModificationRefund::query()->whereKey($refund->id)->lockForUpdate()->firstOrFail();
            abort_unless(in_array($locked->status, ['manual_review', 'processing'], true), 409, 'Refund sudah terminal.');
            $from = $locked->status;
            $locked->update(['status' => $to, 'provider_reference' => $reference ?? $locked->provider_reference, 'evidence_reference' => $evidence ?? $locked->evidence_reference, 'processed_by' => $admin->id, 'processed_at' => now(), 'failure_reason' => $to === 'failed' ? $note : null]);
            $locked->audits()->create(['actor_id' => $admin->id, 'from_status' => $from, 'to_status' => $to, 'note' => $note, 'reference' => $reference]);
            return $locked->fresh();
        }, 3);
    }

    private function applyChange(OrderModificationRequest $change): void
    {
        $order = Order::query()->whereKey($change->order_id)->lockForUpdate()->firstOrFail();
        abort_unless(in_array($order->status, ['pending', 'confirmed', 'preparing'], true), 409, 'Status order sudah berubah.');
        foreach ($change->changes as $row) {
            $item = $order->items()->whereKey($row['order_item_id'])->lockForUpdate()->firstOrFail();
            $oldMenu = MenuItem::query()->whereKey($item->menu_item_id)->lockForUpdate()->first();
            if ($oldMenu?->stock !== null) $oldMenu->increment('stock', $item->quantity);
            if (empty($row['menu_item_id']) || (int) $row['quantity'] === 0) { $item->delete(); continue; }
            $menu = MenuItem::query()->whereKey($row['menu_item_id'])->lockForUpdate()->firstOrFail();
            abort_unless($menu->restaurant_id === $order->restaurant_id && $menu->is_available && $menu->hasStock((int) $row['quantity']), 409, 'Menu pengganti berubah atau stok tidak cukup.');
            if ($menu->stock !== null) $menu->decrement('stock', (int) $row['quantity']);
            $priced = app(MenuCustomizationPricing::class)->resolve($menu, array_map('intval', $row['customization_option_ids'] ?? []));
            $item->update(['menu_item_id' => $menu->id, 'menu_name' => $menu->name, 'menu_image_path' => $menu->image_path, 'unit_price' => $priced['unit_price'], 'quantity' => $row['quantity'], 'subtotal' => $priced['unit_price'] * $row['quantity'], 'notes' => $row['notes'] ?? null, 'customization_snapshot' => $priced['snapshot']]);
        }
        $subtotal = (int) $order->items()->sum('subtotal');
        abort_unless($subtotal + $order->delivery_fee + $order->service_fee - $order->discount === $change->price_after, 409, 'Harga katalog berubah; buat permintaan baru.');
        $order->update(['subtotal' => $subtotal, 'total' => $change->price_after]);
    }
}
