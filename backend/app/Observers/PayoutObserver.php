<?php

namespace App\Observers;

use App\Models\Payout;
use App\Models\PayoutAuditLog;
use App\Notifications\DomainUserNotification;

class PayoutObserver
{
    public function created(Payout $payout): void
    {
        PayoutAuditLog::query()->create(['payout_id' => $payout->id, 'actor_id' => $payout->restaurant?->user_id, 'action' => 'created', 'status_before' => null, 'status_after' => $payout->status, 'note' => 'Permintaan payout diajukan seller.']);
        $payout->restaurant?->user?->notify(new DomainUserNotification(['title' => 'Permintaan pencairan diterima', 'message' => 'Permintaan pencairan #'.$payout->id.' sedang menunggu pemeriksaan admin.', 'type' => 'payout_created', 'resource_type' => 'payout', 'resource_id' => $payout->id]));
    }
}
