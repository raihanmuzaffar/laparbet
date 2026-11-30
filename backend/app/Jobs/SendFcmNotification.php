<?php

namespace App\Jobs;

use App\Models\DevicePushToken;
use App\Services\FcmSender;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;
use Illuminate\Support\Facades\Log;
use Illuminate\Notifications\DatabaseNotification;

class SendFcmNotification implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    public function __construct(public readonly string $notificationId) {}

    public function handle(FcmSender $sender): void
    {
        $notification = DatabaseNotification::query()->find($this->notificationId);
        if (! $notification || $notification->notifiable_type !== \App\Models\User::class) return;
        $payload = $notification->data;
        $payload['notification_id'] = (string) $notification->getKey();
        $userId = $notification->notifiable_id;
        foreach (DevicePushToken::query()->where('user_id', $userId)->get() as $device) {
            try {
                $sender->send($device, $payload);
            } catch (\Throwable $exception) {
                Log::warning('FCM delivery failed; database notification remains available.', [
                    'notification_id' => $notification->getKey(), 'device_token_id' => $device->id,
                    'error' => $exception->getMessage(),
                ]);
            }
        }
    }
}
