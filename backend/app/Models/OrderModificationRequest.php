<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

#[Fillable(['order_id', 'restaurant_id', 'created_by', 'status', 'reason', 'changes', 'snapshot_before', 'snapshot_after', 'price_before', 'price_after', 'price_delta', 'financial_status', 'customer_note', 'responded_at', 'expires_at'])]
class OrderModificationRequest extends Model
{
    protected function casts(): array
    {
        return ['changes' => 'array', 'snapshot_before' => 'array', 'snapshot_after' => 'array', 'price_before' => 'integer', 'price_after' => 'integer', 'price_delta' => 'integer', 'responded_at' => 'datetime', 'expires_at' => 'datetime'];
    }

    public function order(): BelongsTo { return $this->belongsTo(Order::class); }
    public function restaurant(): BelongsTo { return $this->belongsTo(Restaurant::class); }
    public function creator(): BelongsTo { return $this->belongsTo(User::class, 'created_by'); }
    public function additionalPayment(): HasOne { return $this->hasOne(OrderModificationPayment::class); }
    public function refund(): HasOne { return $this->hasOne(OrderModificationRefund::class); }
}
