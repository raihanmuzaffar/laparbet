<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['order_modification_request_id', 'payment_id', 'amount', 'applied_at'])]
class OrderModificationPayment extends Model
{
    public function modification(): BelongsTo { return $this->belongsTo(OrderModificationRequest::class, 'order_modification_request_id'); }
    public function payment(): BelongsTo { return $this->belongsTo(Payment::class); }
    protected function casts(): array { return ['amount' => 'integer', 'applied_at' => 'datetime']; }
}
