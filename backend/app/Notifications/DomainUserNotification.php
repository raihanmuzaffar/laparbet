<?php

namespace App\Notifications;

use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Messages\DatabaseMessage;
use Illuminate\Notifications\Notification;

class DomainUserNotification extends Notification
{
    use Queueable;

    public function __construct(private readonly array $payload) {}

    public function via(object $notifiable): array { return ['database']; }

    public function toDatabase(object $notifiable): array
    {
        return ['title' => $this->payload['title'], 'message' => $this->payload['message'], 'type' => $this->payload['type'], 'resource_type' => $this->payload['resource_type'] ?? null, 'resource_id' => $this->payload['resource_id'] ?? null, 'action_url' => $this->payload['action_url'] ?? null];
    }
}
