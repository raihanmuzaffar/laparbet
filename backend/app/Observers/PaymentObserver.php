<?php

namespace App\Observers;

use App\Models\Payment;
use App\Notifications\DomainUserNotification;

class PaymentObserver
{
    public function updated(Payment $payment): void
    {
        if (! $payment->wasChanged('status')) return;
        $status = $payment->status;
        $title = $status === 'paid' ? 'Pembayaran berhasil' : ($status === 'failed' ? 'Pembayaran gagal' : 'Status pembayaran diperbarui');
        $message = 'Pembayaran '.$payment->payment_number.' berstatus '.$status.'.';
        $payload = ['title' => $title, 'message' => $message, 'type' => 'payment_'.$status, 'resource_type' => 'payment', 'resource_id' => $payment->id];
        $payment->user?->notify(new DomainUserNotification($payload));
        if ($status === 'paid') {
            $payment->orders()->with('restaurant.user')->get()->each(fn ($order) => $order->restaurant?->user?->notify(new DomainUserNotification([...$payload, 'title' => 'Pembayaran terkonfirmasi', 'type' => 'seller_payment_paid', 'resource_type' => 'order', 'resource_id' => $order->id])));
        }
    }
}
