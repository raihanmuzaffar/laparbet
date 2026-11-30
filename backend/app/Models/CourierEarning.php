<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['courier_id', 'delivery_assignment_id', 'order_id', 'courier_earning_rate_id', 'payment_id', 'kind', 'status', 'amount', 'base_amount', 'distance_km', 'rate_snapshot', 'reason', 'created_by', 'paid_at'])]
class CourierEarning extends Model
{
    public const STATUSES = ['available', 'paid'];
    public const KINDS = ['delivery', 'adjustment_credit', 'adjustment_debit'];

    public function courier(): BelongsTo { return $this->belongsTo(User::class, 'courier_id'); }
    public function assignment(): BelongsTo { return $this->belongsTo(DeliveryAssignment::class, 'delivery_assignment_id'); }
    public function order(): BelongsTo { return $this->belongsTo(Order::class); }
    public function rate(): BelongsTo { return $this->belongsTo(CourierEarningRate::class, 'courier_earning_rate_id'); }
    public function payment(): BelongsTo { return $this->belongsTo(CourierPayment::class, 'payment_id'); }
    public function creator(): BelongsTo { return $this->belongsTo(User::class, 'created_by'); }

    protected function casts(): array
    {
        return ['amount' => 'integer', 'base_amount' => 'integer', 'distance_km' => 'decimal:2', 'rate_snapshot' => 'array', 'paid_at' => 'datetime'];
    }
}
