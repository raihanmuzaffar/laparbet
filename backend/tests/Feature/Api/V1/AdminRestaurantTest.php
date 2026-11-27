<?php

namespace Tests\Feature\Api\V1;

use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminRestaurantTest extends TestCase
{
    use RefreshDatabase;

    public function test_admin_can_list_pending_restaurant_applications(): void
    {
        $admin = User::factory()->admin()->create();
        $pending = Restaurant::factory()->create(['status' => 'pending']);
        Restaurant::factory()->create(['status' => 'active']);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/restaurants/applications')
            ->assertOk()
            ->assertJsonPath('data.data.0.id', $pending->id)
            ->assertJsonPath('data.data.0.status', 'pending')
            ->assertJsonPath('data.data.0.user.id', $pending->user_id)
            ->assertJsonCount(1, 'data.data');
    }

    public function test_customer_cannot_access_admin_applications(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/admin/restaurants/applications')
            ->assertForbidden();
    }

    public function test_guest_cannot_access_admin_applications(): void
    {
        $this->getJson('/api/v1/admin/restaurants/applications')
            ->assertUnauthorized();
    }

    public function test_admin_can_approve_restaurant_and_assign_owner_role(): void
    {
        $admin = User::factory()->admin()->create();
        $restaurant = Restaurant::factory()->create([
            'status' => 'pending',
            'verified_at' => null,
        ]);

        $owner = $restaurant->user;

        $this->assertTrue($owner->hasRole('customer'));
        $this->assertFalse($owner->hasRole('restaurant'));

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/admin/restaurants/{$restaurant->id}/approve")
            ->assertOk()
            ->assertJsonPath('data.restaurant.status', 'active')
            ->assertJsonPath('data.restaurant.is_open', false);

        $this->assertDatabaseHas('restaurants', [
            'id' => $restaurant->id,
            'status' => 'active',
        ]);

        $restaurant->refresh();

        $this->assertNotNull($restaurant->verified_at);
        $this->assertTrue($owner->fresh()->hasRole('customer'));
        $this->assertTrue($owner->fresh()->hasRole('restaurant'));
    }

    public function test_admin_can_reject_application_with_reason(): void
    {
        $admin = User::factory()->admin()->create();
        $restaurant = Restaurant::factory()->create([
            'status' => 'pending',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/admin/restaurants/{$restaurant->id}/reject", [
                'reason' => 'Dokumen legalitas belum lengkap.',
            ])
            ->assertOk()
            ->assertJsonPath('data.restaurant.status', 'rejected')
            ->assertJsonPath(
                'data.restaurant.rejection_reason',
                'Dokumen legalitas belum lengkap.'
            );

        $this->assertDatabaseHas('restaurants', [
            'id' => $restaurant->id,
            'status' => 'rejected',
            'rejection_reason' => 'Dokumen legalitas belum lengkap.',
            'is_open' => false,
        ]);

        $this->assertFalse($restaurant->user->fresh()->hasRole('restaurant'));
    }

    public function test_rejection_requires_a_reason(): void
    {
        $admin = User::factory()->admin()->create();
        $restaurant = Restaurant::factory()->create([
            'status' => 'pending',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/admin/restaurants/{$restaurant->id}/reject", [])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('reason');

        $this->assertDatabaseHas('restaurants', [
            'id' => $restaurant->id,
            'status' => 'pending',
        ]);
    }

    public function test_admin_cannot_approve_an_already_processed_application(): void
    {
        $admin = User::factory()->admin()->create();
        $restaurant = Restaurant::factory()->create([
            'status' => 'active',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/admin/restaurants/{$restaurant->id}/approve")
            ->assertStatus(409);
    }
}
