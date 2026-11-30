<?php

namespace App\Events;

use App\Models\ChatRoom;
use App\Models\User;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcast;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;

class ChatTyping implements ShouldBroadcast
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public function __construct(public ChatRoom $room, public User $user, public bool $typing) {}

    public function broadcastOn(): array { return [new PrivateChannel('orders.'.$this->room->order_id)]; }
    public function broadcastAs(): string { return 'chat.typing'; }
    public function broadcastWith(): array { return ['user_id' => $this->user->id, 'name' => $this->user->name, 'typing' => $this->typing]; }
}
