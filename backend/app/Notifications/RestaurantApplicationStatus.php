<?php

namespace App\Notifications;

use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Notifications\Notification;

class RestaurantApplicationStatus extends Notification
{
    use Queueable;

    public function __construct(
        public string $status,
        public int|string $restaurantId,
        public string $restaurantName,
        public ?string $rejectionReason = null,
    ) {
    }

    public function via(object $notifiable): array
    {
        return ['database'];
    }

    public function toDatabase(object $notifiable): array
    {
        $approved = $this->status === 'approved';

        return [
            'type' => 'restaurant_application',
            'status' => $this->status,
            'title' => $approved
                ? 'Pengajuan restoran disetujui'
                : 'Pengajuan restoran ditolak',
            'message' => $approved
                ? "Pengajuan {$this->restaurantName} telah disetujui. Anda sekarang dapat mengelola restoran."
                : "Pengajuan {$this->restaurantName} belum dapat disetujui.",
            'restaurant_id' => $this->restaurantId,
            'restaurant_name' => $this->restaurantName,
            'rejection_reason' => $this->rejectionReason,
        ];
    }
}
