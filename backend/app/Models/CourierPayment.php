<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable(['courier_id', 'amount', 'status', 'idempotency_key', 'transfer_reference', 'rejection_reason', 'admin_note', 'processed_by', 'processed_at'])]
class CourierPayment extends Model
{
    public const STATUSES = ['pending', 'processing', 'paid', 'rejected'];

    public function courier(): BelongsTo { return $this->belongsTo(User::class, 'courier_id'); }
    public function processor(): BelongsTo { return $this->belongsTo(User::class, 'processed_by'); }
    public function earnings(): HasMany { return $this->hasMany(CourierEarning::class, 'payment_id'); }

    protected function casts(): array
    {
        return ['amount' => 'integer', 'processed_at' => 'datetime'];
    }
}
