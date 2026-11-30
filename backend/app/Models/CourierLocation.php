<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['delivery_assignment_id', 'courier_id', 'latitude', 'longitude', 'reported_at'])]
class CourierLocation extends Model
{
    protected function casts(): array { return ['latitude' => 'float', 'longitude' => 'float', 'reported_at' => 'datetime']; }
    public function assignment(): BelongsTo { return $this->belongsTo(DeliveryAssignment::class, 'delivery_assignment_id'); }
    public function courier(): BelongsTo { return $this->belongsTo(User::class, 'courier_id'); }
}
