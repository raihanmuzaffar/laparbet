<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable(['menu_item_id', 'name', 'is_required', 'min_selections', 'max_selections', 'sort_order'])]
class MenuCustomizationGroup extends Model
{
    protected function casts(): array { return ['is_required' => 'boolean', 'min_selections' => 'integer', 'max_selections' => 'integer', 'sort_order' => 'integer']; }
    public function menuItem(): BelongsTo { return $this->belongsTo(MenuItem::class); }
    public function options(): HasMany { return $this->hasMany(MenuCustomizationOption::class, 'group_id'); }
}
