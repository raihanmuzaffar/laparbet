<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable(['group_id', 'name', 'price', 'is_available', 'sort_order'])]
class MenuCustomizationOption extends Model
{
    protected function casts(): array { return ['price' => 'integer', 'is_available' => 'boolean', 'sort_order' => 'integer']; }
    public function group(): BelongsTo { return $this->belongsTo(MenuCustomizationGroup::class, 'group_id'); }
}
