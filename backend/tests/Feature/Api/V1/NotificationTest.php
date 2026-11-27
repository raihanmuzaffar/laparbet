<?php

namespace Tests\Feature\Api\V1;

use App\Models\User;
use App\Notifications\RestaurantApplicationStatus;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class NotificationTest extends TestCase
{
    use RefreshDatabase;

    private function createRestaurantNotification(User $user): void
    {
        $user->notify(new RestaurantApplicationStatus(
            status: 'approved',
            restaurantId: 123,
            restaurantName: 'Warung Test',
        ));
    }

    public function test_user_can_list_their_notifications_and_unread_count(): void
    {
        $user = User::factory()->create();
        $this->createRestaurantNotification($user);

        $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/notifications')
            ->assertOk()
            ->assertJsonPath('unread_count', 1)
            ->assertJsonPath('data.data.0.data.status', 'approved')
            ->assertJsonPath('data.data.0.data.restaurant_name', 'Warung Test');
    }

    public function test_user_can_mark_a_notification_as_read(): void
    {
        $user = User::factory()->create();
        $this->createRestaurantNotification($user);
        $notification = $user->notifications()->firstOrFail();

        $this->actingAs($user, 'sanctum')
            ->patchJson("/api/v1/notifications/{$notification->id}/read")
            ->assertOk()
            ->assertJsonPath('data.id', $notification->id);

        $this->assertNotNull($notification->fresh()->read_at);
    }

    public function test_user_can_mark_all_notifications_as_read(): void
    {
        $user = User::factory()->create();
        $this->createRestaurantNotification($user);
        $this->createRestaurantNotification($user);

        $this->actingAs($user, 'sanctum')
            ->patchJson('/api/v1/notifications/read-all')
            ->assertOk();

        $this->assertSame(0, $user->unreadNotifications()->count());
    }

    public function test_user_cannot_mark_another_users_notification_as_read(): void
    {
        $owner = User::factory()->create();
        $otherUser = User::factory()->create();
        $this->createRestaurantNotification($owner);
        $notification = $owner->notifications()->firstOrFail();

        $this->actingAs($otherUser, 'sanctum')
            ->patchJson("/api/v1/notifications/{$notification->id}/read")
            ->assertNotFound();

        $this->assertNull($notification->fresh()->read_at);
    }
}
