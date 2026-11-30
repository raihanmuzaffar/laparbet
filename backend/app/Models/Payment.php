<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

#[Fillable([
    'payment_number',
    'user_id',
    'payment_method',
    'provider',
    'status',
    'amount',
    'currency',
    'expires_at',
    'paid_at',
    'failed_at',
    'expired_at',
    'cancelled_at',
    'refunded_at',
    'metadata',
])]
class Payment extends Model
{
    public const METHODS = [
        'midtrans',
        'cod',
    ];

    public const STATUSES = [
        'unpaid',
        'pending',
        'paid',
        'failed',
        'expired',
        'cancelled',
        'refunded',
    ];

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function orders(): BelongsToMany
    {
        return $this->belongsToMany(Order::class, 'payment_orders')
            ->withTimestamps();
    }

    public function attempts(): HasMany
    {
        return $this->hasMany(PaymentAttempt::class);
    }

    public function orderModificationPayment(): HasOne
    {
        return $this->hasOne(OrderModificationPayment::class);
    }

    /**
     * Tandai payment untuk rekonsiliasi manual jika beberapa attempt
     * Midtrans berbeda sama-sama menerima konfirmasi paid.
     */
    public function flagDuplicateSettlement(PaymentAttempt $settledAttempt): bool
    {
        $otherPaidAttempts = $this->attempts()
            ->where('id', '!=', $settledAttempt->id)
            ->where('status', 'paid')
            ->get(['id', 'provider_transaction_id']);

        if ($otherPaidAttempts->isEmpty()) {
            return false;
        }

        $metadata = $this->metadata ?? [];
        $reconciliation = is_array($metadata['reconciliation'] ?? null)
            ? $metadata['reconciliation']
            : [];

        $attemptIds = array_values(array_unique(array_map(
            'intval',
            array_merge(
                (array) ($reconciliation['duplicate_settlement_attempt_ids'] ?? []),
                $otherPaidAttempts->pluck('id')->all(),
                [$settledAttempt->id],
            ),
        )));

        $transactionIds = array_values(array_unique(array_filter(
            array_merge(
                (array) ($reconciliation['duplicate_settlement_transaction_ids'] ?? []),
                $otherPaidAttempts->pluck('provider_transaction_id')->all(),
                [$settledAttempt->provider_transaction_id],
            ),
            static fn ($value): bool => is_string($value) && $value !== '',
        )));

        $reconciliation['duplicate_settlement_detected'] = true;
        $reconciliation['duplicate_settlement_detected_at'] ??= now()->toISOString();
        $reconciliation['duplicate_settlement_attempt_ids'] = $attemptIds;
        $reconciliation['duplicate_settlement_transaction_ids'] = $transactionIds;

        $metadata['reconciliation'] = $reconciliation;
        $this->metadata = $metadata;
        $this->save();

        return true;
    }

    /**
     * Catat settlement Midtrans yang diterima setelah payment direfund.
     * Status payment tetap refunded dan penyelesaian dilakukan manual.
     */
    public function flagLateSettlementAfterRefund(PaymentAttempt $settledAttempt): void
    {
        $metadata = $this->metadata ?? [];
        $reconciliation = is_array($metadata['reconciliation'] ?? null)
            ? $metadata['reconciliation']
            : [];

        $attemptIds = array_values(array_unique(array_map(
            'intval',
            array_merge(
                (array) ($reconciliation['late_settlement_after_refund_attempt_ids'] ?? []),
                [$settledAttempt->id],
            ),
        )));

        $transactionIds = array_values(array_unique(array_filter(
            array_merge(
                (array) ($reconciliation['late_settlement_after_refund_transaction_ids'] ?? []),
                [$settledAttempt->provider_transaction_id],
            ),
            static fn ($value): bool => is_string($value) && $value !== '',
        )));

        $reconciliation['late_settlement_after_refund_detected'] = true;
        $reconciliation['late_settlement_after_refund_detected_at'] ??= now()->toISOString();
        $reconciliation['late_settlement_after_refund_attempt_ids'] = $attemptIds;
        $reconciliation['late_settlement_after_refund_transaction_ids'] = $transactionIds;

        $metadata['reconciliation'] = $reconciliation;

        $this->metadata = $metadata;
        $this->save();
    }

    protected function casts(): array
    {
        return [
            'amount' => 'integer',
            'expires_at' => 'datetime',
            'paid_at' => 'datetime',
            'failed_at' => 'datetime',
            'expired_at' => 'datetime',
            'cancelled_at' => 'datetime',
            'refunded_at' => 'datetime',
            'metadata' => 'array',
        ];
    }
}
