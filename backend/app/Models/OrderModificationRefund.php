<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable(['order_modification_request_id', 'payment_id', 'amount', 'status', 'provider_reference', 'provider_status', 'evidence_reference', 'processed_by', 'processed_at', 'succeeded_at', 'failure_reason', 'metadata'])]
class OrderModificationRefund extends Model
{
    public const STATUSES = ['pending', 'processing', 'succeeded', 'failed', 'manual_review'];
    public function modification(): BelongsTo { return $this->belongsTo(OrderModificationRequest::class, 'order_modification_request_id'); }
    public function payment(): BelongsTo { return $this->belongsTo(Payment::class); }
    public function processor(): BelongsTo { return $this->belongsTo(User::class, 'processed_by'); }
    public function audits(): HasMany { return $this->hasMany(OrderModificationRefundAudit::class)->latest(); }
    protected function casts(): array { return ['amount' => 'integer', 'processed_at' => 'datetime', 'succeeded_at' => 'datetime', 'metadata' => 'array']; }
}
