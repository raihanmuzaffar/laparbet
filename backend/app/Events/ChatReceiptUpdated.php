<?php

namespace App\Events;

use App\Models\ChatRoom;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcast;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;

class ChatReceiptUpdated implements ShouldBroadcast
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public function __construct(public ChatRoom $room, public int $userId, public int $messageId, public string $status) {}
    public function broadcastOn(): array { return [new PrivateChannel('orders.'.$this->room->order_id)]; }
    public function broadcastAs(): string { return 'chat.receipt.updated'; }
    public function broadcastWith(): array { return ['user_id' => $this->userId, 'message_id' => $this->messageId, 'status' => $this->status]; }
}
