<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

#[Fillable([
    'delivery_assignment_id', 'order_id', 'courier_id', 'storage_path',
    'mime_type', 'file_size', 'uploaded_at', 'confirmed_at',
])]
class DeliveryProof extends Model
{
    protected $hidden = ['storage_path'];

    public function assignment(): BelongsTo { return $this->belongsTo(DeliveryAssignment::class, 'delivery_assignment_id'); }
    public function order(): BelongsTo { return $this->belongsTo(Order::class); }
    public function courier(): BelongsTo { return $this->belongsTo(User::class, 'courier_id'); }

    protected function casts(): array
    {
        return ['file_size' => 'integer', 'uploaded_at' => 'datetime', 'confirmed_at' => 'datetime'];
    }
}
