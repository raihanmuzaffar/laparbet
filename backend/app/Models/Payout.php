<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'restaurant_id',
    'idempotency_key',
    'amount',
    'status',
    'requested_at',
    'processed_at',
    'processed_by',
    'rejection_reason',
    'rejected_at',
    'transfer_reference',
    'admin_note',
])]
class Payout extends Model
{
    public const STATUSES = [
        'pending',
        'processing',
        'paid',
        'rejected',
    ];

    public function restaurant(): BelongsTo
    {
        return $this->belongsTo(Restaurant::class);
    }

    public function auditLogs()
    {
        return $this->hasMany(PayoutAuditLog::class)->latest();
    }

    protected function casts(): array
    {
        return [
            'amount' => 'integer',
            'idempotency_key' => 'string',
            'requested_at' => 'datetime',
            'processed_at' => 'datetime',
            'rejected_at' => 'datetime',
        ];
    }
}
