<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable([
    'order_number',
    'user_id',
    'restaurant_id',
    'status',
    'delivery_method',
    'recipient_name',
    'recipient_phone',
    'delivery_address',
    'delivery_latitude',
    'delivery_longitude',
    'subtotal',
    'delivery_fee',
    'service_fee',
    'discount',
    'total',
    'notes',
    'rejection_reason',
    'confirmed_at',
    'completed_at',
    'cancelled_at',
])]
class Order extends Model
{
    public const STATUSES = [
        'pending',
        'confirmed',
        'preparing',
        'ready_for_pickup',
        'picked_up',
        'on_the_way',
        'delivered',
        'cancelled',
        'rejected',
    ];

    public const DELIVERY_METHODS = [
        'pickup',
        'restaurant_delivery',
        'platform_courier',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function restaurant(): BelongsTo
    {
        return $this->belongsTo(Restaurant::class);
    }

    public function items(): HasMany
    {
        return $this->hasMany(OrderItem::class);
    }

    public function modificationRequests(): HasMany
    {
        return $this->hasMany(OrderModificationRequest::class);
    }

    public function payments(): BelongsToMany
    {
        return $this->belongsToMany(Payment::class, 'payment_orders')
            ->withTimestamps();
    }

    public function deliveryAssignments(): HasMany
    {
        return $this->hasMany(DeliveryAssignment::class);
    }

    public function deliveryProofs(): HasMany
    {
        return $this->hasMany(DeliveryProof::class);
    }

    protected function casts(): array
    {
        return [
            'delivery_latitude' => 'decimal:7',
            'delivery_longitude' => 'decimal:7',
            'subtotal' => 'integer',
            'delivery_fee' => 'integer',
            'service_fee' => 'integer',
            'discount' => 'integer',
            'total' => 'integer',
            'confirmed_at' => 'datetime',
            'completed_at' => 'datetime',
            'cancelled_at' => 'datetime',
        ];
    }
}
