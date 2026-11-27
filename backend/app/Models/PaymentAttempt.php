<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'payment_id',
    'attempt_number',
    'provider',
    'provider_order_id',
    'idempotency_key',
    'provider_transaction_id',
    'status',
    'snap_token',
    'redirect_url',
    'gateway_response_code',
    'expires_at',
    'paid_at',
    'failed_at',
    'expired_at',
    'gateway_response',
])]
class PaymentAttempt extends Model
{
    public const STATUSES = [
        'pending',
        'paid',
        'failed',
        'expired',
        'cancelled',
    ];

    public function payment(): BelongsTo
    {
        return $this->belongsTo(Payment::class);
    }

    protected function casts(): array
    {
        return [
            'attempt_number' => 'integer',
            'expires_at' => 'datetime',
            'paid_at' => 'datetime',
            'failed_at' => 'datetime',
            'expired_at' => 'datetime',
            'gateway_response' => 'array',
        ];
    }
}
