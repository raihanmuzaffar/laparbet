<?php

use App\Models\ChatParticipant;
use Illuminate\Support\Facades\Broadcast;

Broadcast::channel('App.Models.User.{id}', function ($user, $id) {
    return (string) $user->id === (string) $id;
});

Broadcast::channel('orders.{orderId}', function ($user, $orderId) {
    return ChatParticipant::query()
        ->where('user_id', $user->id)
        ->whereNull('left_at')
        ->whereHas('room', function ($query) use ($orderId) {
            $query->where('order_id', $orderId)
                ->where('status', 'active');
        })
        ->exists();
});
