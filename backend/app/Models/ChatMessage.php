<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'chat_room_id',
    'sender_id',
    'type',
    'body',
    'attachment_path',
    'metadata',
    'client_message_id',
    'delivered_at',
    'read_at',
])]
class ChatMessage extends Model
{
    public const TYPES = [
        'text',
        'image',
        'system',
    ];

    public function room(): BelongsTo
    {
        return $this->belongsTo(ChatRoom::class, 'chat_room_id');
    }

    public function sender(): BelongsTo
    {
        return $this->belongsTo(User::class, 'sender_id');
    }

    protected function casts(): array
    {
        return [
            'metadata' => 'array',
            'delivered_at' => 'datetime',
            'read_at' => 'datetime',
        ];
    }
}
