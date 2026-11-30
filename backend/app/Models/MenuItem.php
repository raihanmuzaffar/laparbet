<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

#[Fillable([
    'restaurant_id',
    'menu_category_id',
    'name',
    'description',
    'price',
    'image_path',
    'is_available',
    'stock',
    'preparation_time_minutes',
    'sort_order',
])]
class MenuItem extends Model
{
    use SoftDeletes;

    public function restaurant(): BelongsTo
    {
        return $this->belongsTo(Restaurant::class);
    }

    public function category(): BelongsTo
    {
        return $this->belongsTo(MenuCategory::class, 'menu_category_id');
    }

    public function cartItems(): HasMany
    {
        return $this->hasMany(CartItem::class);
    }

    public function orderItems(): HasMany
    {
        return $this->hasMany(OrderItem::class);
    }

    public function customizationGroups(): HasMany
    {
        return $this->hasMany(MenuCustomizationGroup::class)->orderBy('sort_order')->orderBy('id');
    }

    /**
     * Stok null berarti tidak dibatasi.
     */
    public function hasStock(int $quantity = 1): bool
    {
        return $this->stock === null || $this->stock >= $quantity;
    }

    protected function casts(): array
    {
        return [
            'price' => 'integer',
            'is_available' => 'boolean',
            'stock' => 'integer',
            'preparation_time_minutes' => 'integer',
            'sort_order' => 'integer',
        ];
    }
}
