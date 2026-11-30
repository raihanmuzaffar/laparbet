<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['name', 'base_amount', 'per_km_amount', 'minimum_amount', 'maximum_amount', 'active', 'effective_from', 'created_by'])]
class CourierEarningRate extends Model
{
    protected function casts(): array
    {
        return ['base_amount' => 'integer', 'per_km_amount' => 'integer', 'minimum_amount' => 'integer', 'maximum_amount' => 'integer', 'active' => 'boolean', 'effective_from' => 'datetime'];
    }

    public function creator(): BelongsTo { return $this->belongsTo(User::class, 'created_by'); }
}
