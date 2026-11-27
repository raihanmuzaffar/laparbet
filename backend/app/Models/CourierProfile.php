<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'user_id',
    'vehicle_type',
    'vehicle_plate',
    'availability_status',
    'is_verified',
    'verified_at',
])]
class CourierProfile extends Model
{
    public const AVAILABILITY_STATUSES = [
        'offline',
        'available',
        'busy',
    ];

    public const VEHICLE_TYPES = [
        'motorcycle',
        'car',
        'bicycle',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    protected function casts(): array
    {
        return [
            'is_verified' => 'boolean',
            'verified_at' => 'datetime',
        ];
    }
}
