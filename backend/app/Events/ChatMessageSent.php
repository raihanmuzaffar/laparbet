<?php

namespace App\Events;

use App\Models\ChatMessage;
use Illuminate\Broadcasting\InteractsWithSockets;
use Illuminate\Broadcasting\PrivateChannel;
use Illuminate\Contracts\Broadcasting\ShouldBroadcast;
use Illuminate\Foundation\Events\Dispatchable;
use Illuminate\Queue\SerializesModels;

class ChatMessageSent implements ShouldBroadcast
{
    use Dispatchable, InteractsWithSockets, SerializesModels;

    public function __construct(
        public ChatMessage $message,
    ) {
        $this->message->loadMissing(['sender:id,name', 'room:id,order_id']);
    }

    public function broadcastOn(): array
    {
        return [
            new PrivateChannel('orders.'.$this->message->room->order_id),
        ];
    }

    public function broadcastAs(): string
    {
        return 'chat.message.sent';
    }

    public function broadcastWith(): array
    {
        return [
            'message' => [
                'id' => $this->message->id,
                'chat_room_id' => $this->message->chat_room_id,
                'sender' => $this->message->sender?->only(['id', 'name']),
                'type' => $this->message->type,
                'body' => $this->message->body,
                'created_at' => $this->message->created_at?->toISOString(),
                'client_message_id' => $this->message->client_message_id,
                'delivered_at' => $this->message->delivered_at?->toISOString(),
                'read_at' => $this->message->read_at?->toISOString(),
            ],
        ];
    }
}
