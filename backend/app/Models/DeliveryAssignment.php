<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'order_id',
    'courier_id',
    'assigned_by',
    'status',
    'assigned_at',
    'accepted_at',
    'rejected_at',
    'picked_up_at',
    'delivered_at',
    'cancelled_at',
    'notes',
])]
class DeliveryAssignment extends Model
{
    public const STATUSES = [
        'offered',
        'accepted',
        'rejected',
        'picked_up',
        'on_the_way',
        'delivered',
        'cancelled',
    ];

    public function order(): BelongsTo
    {
        return $this->belongsTo(Order::class);
    }

    public function courier(): BelongsTo
    {
        return $this->belongsTo(User::class, 'courier_id');
    }

    public function assignedByUser(): BelongsTo
    {
        return $this->belongsTo(User::class, 'assigned_by');
    }

    protected function casts(): array
    {
        return [
            'assigned_at' => 'datetime',
            'accepted_at' => 'datetime',
            'rejected_at' => 'datetime',
            'picked_up_at' => 'datetime',
            'delivered_at' => 'datetime',
            'cancelled_at' => 'datetime',
        ];
    }
}
