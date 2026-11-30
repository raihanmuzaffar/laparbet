<?php

namespace App\Models;

use Database\Factories\RestaurantFactory;
use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

#[Fillable([
    'user_id',
    'name',
    'slug',
    'description',
    'phone',
    'email',
    'address',
    'province',
    'city',
    'district',
    'postal_code',
    'latitude',
    'longitude',
    'logo_path',
    'cover_image_path',
    'status',
    'is_open',
    'auto_accept_orders',
    'accept_pickup',
    'prep_time_minutes',
    'opening_hours',
    'verified_at',
    'rejection_reason',
])]
class Restaurant extends Model
{
    /** @use HasFactory<RestaurantFactory> */
    use HasFactory, SoftDeletes;

    public const STATUSES = [
        'pending',
        'active',
        'rejected',
        'suspended',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function menuItems(): HasMany
    {
        return $this->hasMany(MenuItem::class);
    }

    public function carts(): HasMany
    {
        return $this->hasMany(Cart::class);
    }

    public function orders(): HasMany
    {
        return $this->hasMany(Order::class);
    }

    public function reviews(): HasMany
    {
        return $this->hasMany(Review::class);
    }

    public function payouts(): HasMany
    {
        return $this->hasMany(Payout::class);
    }

    public function courierApplications(): HasMany
    {
        return $this->hasMany(CourierApplication::class);
    }

    public function modificationRefunds()
    {
        return $this->hasManyThrough(OrderModificationRefund::class, OrderModificationRequest::class, 'restaurant_id', 'order_modification_request_id');
    }

    protected function casts(): array
    {
        return [
            'is_open' => 'boolean',
            'auto_accept_orders' => 'boolean',
            'accept_pickup' => 'boolean',
            'prep_time_minutes' => 'integer',
            'opening_hours' => 'array',
            'latitude' => 'decimal:7',
            'longitude' => 'decimal:7',
            'verified_at' => 'datetime',
        ];
    }
}
