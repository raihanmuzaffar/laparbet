<?php

namespace Tests\Feature;

use App\Models\DevicePushToken;
use App\Models\User;
use App\Jobs\SendFcmNotification;
use App\Services\FcmSender;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Illuminate\Notifications\DatabaseNotification;
use Tests\TestCase;

class DevicePushTokenTest extends TestCase
{
    use RefreshDatabase;

    public function test_authenticated_user_can_register_update_and_remove_own_device_token(): void
    {
        $user = User::factory()->create();
        $installation = (string) Str::uuid();
        $this->actingAs($user, 'sanctum')->putJson('/api/v1/device-tokens/fcm', [
            'token' => 'fcm-token-one', 'installation_id' => $installation, 'platform' => 'android',
        ])->assertOk();
        $this->assertDatabaseCount('device_push_tokens', 1);
        $this->putJson('/api/v1/device-tokens/fcm', [
            'token' => 'fcm-token-two', 'installation_id' => $installation, 'platform' => 'android',
        ])->assertOk();
        $this->assertDatabaseCount('device_push_tokens', 1);
        $this->assertDatabaseHas('device_push_tokens', ['user_id' => $user->id, 'token' => 'fcm-token-two']);
        $this->deleteJson('/api/v1/device-tokens/fcm', ['installation_id' => $installation])->assertOk();
        $this->assertDatabaseCount('device_push_tokens', 0);
    }

    public function test_device_token_cannot_be_claimed_by_another_user_or_deleted_by_them(): void
    {
        $owner = User::factory()->create();
        $other = User::factory()->create();
        $installation = (string) Str::uuid();
        DevicePushToken::query()->create(['user_id' => $owner->id, 'installation_id' => $installation, 'token' => 'private-token', 'platform' => 'android']);
        $this->actingAs($other, 'sanctum')->putJson('/api/v1/device-tokens/fcm', [
            'token' => 'private-token', 'installation_id' => (string) Str::uuid(), 'platform' => 'android',
        ])->assertStatus(409);
        $this->deleteJson('/api/v1/device-tokens/fcm', ['installation_id' => $installation])->assertOk();
        $this->assertDatabaseHas('device_push_tokens', ['user_id' => $owner->id, 'token' => 'private-token']);
    }

    public function test_device_token_endpoints_require_authentication(): void
    {
        $this->putJson('/api/v1/device-tokens/fcm', [])->assertUnauthorized();
        $this->deleteJson('/api/v1/device-tokens/fcm', [])->assertUnauthorized();
    }

    public function test_database_notification_survives_fcm_delivery_failure(): void
    {
        $user = User::factory()->create();
        $notification = DatabaseNotification::query()->create([
            'id' => (string) Str::uuid(), 'type' => 'App\\Notifications\\DomainUserNotification',
            'notifiable_type' => User::class, 'notifiable_id' => $user->id,
            'data' => ['title' => 'Order', 'message' => 'Update', 'type' => 'order_status', 'resource_type' => 'order', 'resource_id' => 1],
        ]);
        $device = DevicePushToken::query()->create([
            'user_id' => $user->id, 'installation_id' => (string) Str::uuid(), 'token' => 'token-to-fail', 'platform' => 'android',
        ]);
        $sender = \Mockery::mock(FcmSender::class);
        $sender->shouldReceive('send')->once()->withArgs(fn ($candidate) => $candidate->is($device))->andThrow(new \RuntimeException('FCM unavailable'));

        (new SendFcmNotification((string) $notification->getKey()))->handle($sender);

        $this->assertDatabaseHas('notifications', ['id' => $notification->getKey(), 'notifiable_id' => $user->id]);
    }
}
