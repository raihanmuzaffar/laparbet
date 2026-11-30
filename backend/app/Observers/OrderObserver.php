<?php

namespace App\Observers;

use App\Models\Order;
use App\Notifications\DomainUserNotification;

class OrderObserver
{
    public function created(Order $order): void
    {
        $this->send($order, 'order_created', 'Pesanan dibuat', 'Pesanan '.$order->order_number.' berhasil dibuat.');
        $order->restaurant?->user?->notify(new DomainUserNotification(['title' => 'Pesanan baru', 'message' => 'Pesanan '.$order->order_number.' menunggu diproses.', 'type' => 'seller_new_order', 'resource_type' => 'order', 'resource_id' => $order->id]));
    }

    public function updated(Order $order): void
    {
        if (! $order->wasChanged('status')) return;
        $status = $order->status;
        $this->send($order, 'order_'.$status, 'Status pesanan diperbarui', 'Pesanan '.$order->order_number.' kini berstatus '.$status.'.');
        $order->restaurant?->user?->notify(new DomainUserNotification(['title' => 'Status pesanan diperbarui', 'message' => 'Pesanan '.$order->order_number.' kini berstatus '.$status.'.', 'type' => 'seller_order_'.$status, 'resource_type' => 'order', 'resource_id' => $order->id]));
    }

    private function send(Order $order, string $type, string $title, string $message): void
    {
        $order->user?->notify(new DomainUserNotification(['title' => $title, 'message' => $message, 'type' => $type, 'resource_type' => 'order', 'resource_id' => $order->id]));
    }
}
