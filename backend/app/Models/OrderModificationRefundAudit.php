<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['order_modification_refund_id', 'actor_id', 'from_status', 'to_status', 'note', 'reference'])]
class OrderModificationRefundAudit extends Model
{
    public function refund(): BelongsTo { return $this->belongsTo(OrderModificationRefund::class, 'order_modification_refund_id'); }
    public function actor(): BelongsTo { return $this->belongsTo(User::class, 'actor_id'); }
}
