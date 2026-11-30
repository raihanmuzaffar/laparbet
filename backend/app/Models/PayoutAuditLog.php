<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['payout_id', 'actor_id', 'action', 'status_before', 'status_after', 'note'])]
class PayoutAuditLog extends Model
{
    public function payout(): BelongsTo { return $this->belongsTo(Payout::class); }
    public function actor(): BelongsTo { return $this->belongsTo(User::class, 'actor_id'); }
}
