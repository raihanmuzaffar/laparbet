<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Attributes\Hidden;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'restaurant_id', 'applicant_user_id', 'candidate_name', 'phone', 'email', 'address',
    'vehicle_type', 'vehicle_plate', 'notes', 'status', 'rejection_reason',
    'invitation_token_hash', 'activation_token_hash', 'activation_expires_at', 'activated_at', 'expires_at', 'revoked_at', 'claimed_at', 'candidate_confirmed_at', 'approved_at',
    'recovery_token_hash', 'recovery_expires_at',
    'rejected_at', 'cancelled_at', 'acted_by',
])]
#[Hidden(['invitation_token_hash', 'activation_token_hash', 'recovery_token_hash'])]
class CourierApplication extends Model
{
    public const STATUSES = ['pending', 'approved', 'rejected', 'cancelled'];

    public function restaurant(): BelongsTo { return $this->belongsTo(Restaurant::class); }
    public function applicant(): BelongsTo { return $this->belongsTo(User::class, 'applicant_user_id'); }
    public function actor(): BelongsTo { return $this->belongsTo(User::class, 'acted_by'); }

    protected function casts(): array
    {
        return [
            'claimed_at' => 'datetime',
            'expires_at' => 'datetime',
            'activation_expires_at' => 'datetime',
            'recovery_expires_at' => 'datetime',
            'activated_at' => 'datetime',
            'revoked_at' => 'datetime',
            'candidate_confirmed_at' => 'datetime',
            'approved_at' => 'datetime',
            'rejected_at' => 'datetime',
            'cancelled_at' => 'datetime',
        ];
    }
}
