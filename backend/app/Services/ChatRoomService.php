<?php

namespace App\Services;

use App\Models\ChatParticipant;
use App\Models\ChatRoom;
use App\Models\Order;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class ChatRoomService
{
    public function ensureForOrder(Order $order): ChatRoom
    {
        return DB::transaction(function () use ($order): ChatRoom {
            $order->loadMissing(['user', 'restaurant.user']);

            $room = ChatRoom::query()->firstOrCreate(
                ['order_id' => $order->id],
                ['status' => 'active'],
            );

            if ($order->user) {
                $this->addParticipant($room, $order->user, 'customer');
            }

            $restaurantOwner = $order->restaurant?->user;

            if ($restaurantOwner) {
                $this->addParticipant($room, $restaurantOwner, 'restaurant');
            }

            return $room;
        }, 3);
    }

    public function addParticipant(
        ChatRoom $room,
        User $user,
        string $role,
    ): ChatParticipant {
        return ChatParticipant::query()->updateOrCreate(
            [
                'chat_room_id' => $room->id,
                'user_id' => $user->id,
            ],
            [
                'role' => $role,
                'joined_at' => now(),
                'left_at' => null,
            ],
        );
    }
}
