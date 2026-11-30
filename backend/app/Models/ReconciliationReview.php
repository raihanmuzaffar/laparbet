<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\Fillable;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

#[Fillable(['finding_key', 'finding_type', 'subject_type', 'subject_id', 'reviewed_by', 'note', 'reviewed_at'])]
class ReconciliationReview extends Model
{
    public function events(): HasMany { return $this->hasMany(ReconciliationReviewEvent::class)->latest(); }
    protected function casts(): array { return ['reviewed_at' => 'datetime']; }
}
