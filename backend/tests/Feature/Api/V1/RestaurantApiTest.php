<?php

namespace Tests\Feature\Api\V1;

use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class RestaurantApiTest extends TestCase
{
    use RefreshDatabase;

    public function test_customer_can_submit_restaurant_application(): void
    {
        $user = User::factory()->create();

        $this->actingAs($user, 'sanctum')
            ->postJson('/api/v1/restaurants/applications', [
                'name' => 'Warung Aceh',
                'phone' => '081234567890',
                'address' => 'Jl. Merdeka No. 10',
                'province' => 'Aceh',
                'city' => 'Banda Aceh',
            ])
            ->assertCreated()
            ->assertJsonPath('data.restaurant.name', 'Warung Aceh')
            ->assertJsonPath('data.restaurant.status', 'pending')
            ->assertJsonPath('data.restaurant.is_open', false);

        $this->assertDatabaseHas('restaurants', [
            'user_id' => $user->id,
            'name' => 'Warung Aceh',
            'status' => 'pending',
        ]);
    }

    public function test_customer_cannot_assign_owner_or_verification_fields(): void
    {
        $customer = User::factory()->create();
        $otherUser = User::factory()->restaurant()->create();

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/restaurants/applications', [
                'name' => 'Restoran Percobaan',
                'phone' => '081234567890',
                'address' => 'Jl. Merdeka No. 10',
                'province' => 'Aceh',
                'city' => 'Banda Aceh',
                'user_id' => $otherUser->id,
                'status' => 'active',
                'is_open' => true,
                'verified_at' => now()->toISOString(),
            ])
            ->assertCreated();

        $this->assertDatabaseHas('restaurants', [
            'name' => 'Restoran Percobaan',
            'user_id' => $customer->id,
            'status' => 'pending',
            'is_open' => false,
            'verified_at' => null,
        ]);
    }

    public function test_restaurant_owner_can_submit_another_application(): void
    {
        $owner = User::factory()->restaurant()->create();

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/restaurants/applications', [
                'name' => 'Cabang Kedua',
                'phone' => '081234567890',
                'address' => 'Jl. Merdeka No. 20',
                'province' => 'Aceh',
                'city' => 'Banda Aceh',
            ])
            ->assertCreated();

        $this->assertDatabaseHas('restaurants', [
            'user_id' => $owner->id,
            'name' => 'Cabang Kedua',
            'status' => 'pending',
        ]);
    }

    public function test_restaurant_owner_can_list_own_restaurants(): void
    {
        $owner = User::factory()->restaurant()->create();

        Restaurant::factory()->count(2)->create([
            'user_id' => $owner->id,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/restaurants')
            ->assertOk()
            ->assertJsonCount(2, 'data.data');
    }

    public function test_restaurant_owner_cannot_access_another_owners_restaurant(): void
    {
        $owner = User::factory()->restaurant()->create();
        $otherOwner = User::factory()->restaurant()->create();

        $restaurant = Restaurant::factory()->create([
            'user_id' => $otherOwner->id,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}")
            ->assertNotFound();
    }

    public function test_customer_cannot_access_restaurant_management(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/restaurants')
            ->assertForbidden();
    }

    public function test_guest_cannot_submit_restaurant_application(): void
    {
        $this->postJson('/api/v1/restaurants/applications', [
            'name' => 'Warung Aceh',
        ])->assertUnauthorized();
    }

    public function test_restaurant_owner_can_update_own_profile(): void
    {
        $owner = User::factory()->restaurant()->create();

        $restaurant = Restaurant::factory()->create([
            'user_id' => $owner->id,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'name' => 'Warung Baru',
                'city' => 'Lhokseumawe',
            ])
            ->assertOk()
            ->assertJsonPath('data.restaurant.name', 'Warung Baru')
            ->assertJsonPath('data.restaurant.city', 'Lhokseumawe');
    }

    public function test_owner_cannot_change_restaurant_verification_status(): void
    {
        $owner = User::factory()->restaurant()->create();

        $restaurant = Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => 'active',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'status' => 'suspended',
                'verified_at' => null,
            ])
            ->assertOk();

        $this->assertDatabaseHas('restaurants', [
            'id' => $restaurant->id,
            'status' => 'active',
        ]);
    }
}
