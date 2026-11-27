<?php

namespace Tests\Feature\Api\V1;

use App\Models\CourierProfile;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CourierProfileTest extends TestCase
{
    use RefreshDatabase;

    public function test_courier_can_view_empty_profile(): void
    {
        $courier = User::factory()->courier()->create();

        $this->actingAs($courier, 'sanctum')
            ->getJson('/api/v1/courier/profile')
            ->assertOk()
            ->assertJsonPath('data.courier_profile', null);
    }

    public function test_courier_can_create_profile(): void
    {
        $courier = User::factory()->courier()->create();

        $this->actingAs($courier, 'sanctum')
            ->postJson('/api/v1/courier/profile', [
                'vehicle_type' => 'motorcycle',
                'vehicle_plate' => 'BL 1234 AB',
            ])
            ->assertCreated()
            ->assertJsonPath('data.courier_profile.vehicle_type', 'motorcycle')
            ->assertJsonPath('data.courier_profile.availability_status', 'offline')
            ->assertJsonPath('data.courier_profile.is_verified', false);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'availability_status' => 'offline',
            'is_verified' => false,
        ]);
    }

    public function test_courier_cannot_create_duplicate_profile(): void
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
        ]);

        $this->actingAs($courier, 'sanctum')
            ->postJson('/api/v1/courier/profile', [
                'vehicle_type' => 'car',
            ])
            ->assertStatus(409);
    }

    public function test_profile_creation_validates_vehicle_type(): void
    {
        $courier = User::factory()->courier()->create();

        $this->actingAs($courier, 'sanctum')
            ->postJson('/api/v1/courier/profile', [
                'vehicle_type' => 'airplane',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('vehicle_type');
    }

    public function test_courier_can_update_vehicle_information(): void
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'vehicle_plate' => 'BL 1111 AA',
        ]);

        $this->actingAs($courier, 'sanctum')
            ->patchJson('/api/v1/courier/profile', [
                'vehicle_type' => 'car',
                'vehicle_plate' => 'BL 2222 BB',
            ])
            ->assertOk()
            ->assertJsonPath('data.courier_profile.vehicle_type', 'car')
            ->assertJsonPath('data.courier_profile.vehicle_plate', 'BL 2222 BB');
    }

    public function test_courier_cannot_change_verification_fields(): void
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
        ]);

        $this->actingAs($courier, 'sanctum')
            ->patchJson('/api/v1/courier/profile', [
                'vehicle_type' => 'motorcycle',
                'is_verified' => true,
                'verified_at' => now()->toISOString(),
            ])
            ->assertOk();

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'is_verified' => false,
            'verified_at' => null,
        ]);
    }

    public function test_unverified_courier_cannot_become_available(): void
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
        ]);

        $this->actingAs($courier, 'sanctum')
            ->patchJson('/api/v1/courier/availability', [
                'availability_status' => 'available',
            ])
            ->assertForbidden();

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'offline',
        ]);
    }

    public function test_verified_courier_can_become_available(): void
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'is_verified' => true,
            'verified_at' => now(),
        ]);

        $this->actingAs($courier, 'sanctum')
            ->patchJson('/api/v1/courier/availability', [
                'availability_status' => 'available',
            ])
            ->assertOk()
            ->assertJsonPath('data.courier_profile.availability_status', 'available');
    }

    public function test_courier_cannot_manually_set_busy_status(): void
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'is_verified' => true,
        ]);

        $this->actingAs($courier, 'sanctum')
            ->patchJson('/api/v1/courier/availability', [
                'availability_status' => 'busy',
            ])
            ->assertUnprocessable();
    }

    public function test_courier_with_active_delivery_cannot_go_offline(): void
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'availability_status' => 'available',
            'is_verified' => true,
        ]);

        $customer = User::factory()->create();
        $restaurant = Restaurant::factory()->create();

        $order = Order::create([
            'order_number' => 'TEST-COURIER-001',
            'user_id' => $customer->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'picked_up',
            'delivery_method' => 'platform_courier',
        ]);

        $order->deliveryAssignments()->create([
            'courier_id' => $courier->id,
            'status' => 'picked_up',
            'assigned_at' => now(),
            'accepted_at' => now(),
            'picked_up_at' => now(),
        ]);

        $this->actingAs($courier, 'sanctum')
            ->patchJson('/api/v1/courier/availability', [
                'availability_status' => 'offline',
            ])
            ->assertStatus(409);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'available',
        ]);
    }

    public function test_customer_cannot_access_courier_profile(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/courier/profile')
            ->assertForbidden();
    }

    public function test_guest_cannot_access_courier_profile(): void
    {
        $this->getJson('/api/v1/courier/profile')
            ->assertUnauthorized();
    }
}
