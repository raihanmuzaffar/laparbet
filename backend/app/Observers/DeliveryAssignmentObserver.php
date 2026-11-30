<?php

namespace App\Observers;

use App\Models\DeliveryAssignment;
use App\Notifications\DomainUserNotification;

class DeliveryAssignmentObserver
{
    public function created(DeliveryAssignment $assignment): void
    {
        $assignment->courier?->notify(new DomainUserNotification(['title' => 'Tugas pengantaran baru', 'message' => 'Ada tugas pengantaran untuk pesanan '.$assignment->order?->order_number.'.', 'type' => 'courier_assignment_new', 'resource_type' => 'order', 'resource_id' => $assignment->order_id]));
        $assignment->order?->user?->notify(new DomainUserNotification(['title' => 'Kurir ditugaskan', 'message' => 'Kurir telah ditugaskan untuk pesanan '.$assignment->order?->order_number.'.', 'type' => 'courier_assigned', 'resource_type' => 'order', 'resource_id' => $assignment->order_id]));
    }

    public function updated(DeliveryAssignment $assignment): void
    {
        if (! $assignment->wasChanged('status')) return;
        $payload = ['title' => 'Status pengantaran diperbarui', 'message' => 'Pengantaran pesanan '.$assignment->order?->order_number.' kini '.$assignment->status.'.', 'type' => 'courier_'.$assignment->status, 'resource_type' => 'order', 'resource_id' => $assignment->order_id];
        $assignment->courier?->notify(new DomainUserNotification($payload));
    }
}
