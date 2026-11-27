<?php

namespace Tests\Feature\Api\V1;

use App\Models\CourierProfile;
use App\Models\DeliveryAssignment;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminCourierTest extends TestCase
{
    use RefreshDatabase;

    public function test_admin_can_list_pending_couriers(): void
    {
        $admin = User::factory()->admin()->create();

        $pending = User::factory()->courier()->create();
        CourierProfile::create([
            'user_id' => $pending->id,
            'vehicle_type' => 'motorcycle',
        ]);

        $verified = User::factory()->courier()->create();
        CourierProfile::create([
            'user_id' => $verified->id,
            'vehicle_type' => 'car',
            'is_verified' => true,
            'verified_at' => now(),
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/couriers?verification_status=pending')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $pending->id)
            ->assertJsonPath('data.data.0.courier_profile.is_verified', false);
    }

    public function test_admin_can_view_courier_detail(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'vehicle_plate' => 'BL 1234 AB',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson("/api/v1/admin/couriers/{$courier->id}")
            ->assertOk()
            ->assertJsonPath('data.courier.id', $courier->id)
            ->assertJsonPath('data.courier.courier_profile.vehicle_plate', 'BL 1234 AB')
            ->assertJsonPath('data.courier.active_delivery_count', 0);
    }

    public function test_admin_can_verify_courier(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/admin/couriers/{$courier->id}/verify")
            ->assertOk()
            ->assertJsonPath('data.courier_profile.is_verified', true);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'is_verified' => true,
        ]);

        $this->assertNotNull($courier->courierProfile()->first()->verified_at);
    }

    public function test_admin_can_revoke_verification_and_set_courier_offline(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'availability_status' => 'available',
            'is_verified' => true,
            'verified_at' => now(),
        ]);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/admin/couriers/{$courier->id}/revoke")
            ->assertOk()
            ->assertJsonPath('data.courier_profile.is_verified', false)
            ->assertJsonPath('data.courier_profile.availability_status', 'offline');

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'is_verified' => false,
            'availability_status' => 'offline',
            'verified_at' => null,
        ]);
    }

    public function test_admin_cannot_revoke_courier_with_active_delivery(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'availability_status' => 'busy',
            'is_verified' => true,
        ]);

        $customer = User::factory()->create();
        $restaurant = Restaurant::factory()->create();

        $order = Order::create([
            'order_number' => 'ADMIN-COURIER-ACTIVE-001',
            'user_id' => $customer->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'on_the_way',
            'delivery_method' => 'platform_courier',
        ]);

        DeliveryAssignment::create([
            'order_id' => $order->id,
            'courier_id' => $courier->id,
            'status' => 'on_the_way',
            'assigned_at' => now(),
            'accepted_at' => now(),
            'picked_up_at' => now(),
        ]);

        $this->actingAs($admin, 'sanctum')
            ->patchJson("/api/v1/admin/couriers/{$courier->id}/revoke")
            ->assertStatus(409);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'is_verified' => true,
            'availability_status' => 'busy',
        ]);
    }

    public function test_admin_can_list_orders_waiting_for_platform_courier(): void
    {
        $admin = User::factory()->admin()->create();
        $customer = User::factory()->create();
        $restaurant = Restaurant::factory()->create();

        $waitingOrder = Order::create([
            'order_number' => 'ADMIN-QUEUE-001',
            'user_id' => $customer->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'ready_for_pickup',
            'delivery_method' => 'platform_courier',
        ]);

        Order::create([
            'order_number' => 'ADMIN-QUEUE-002',
            'user_id' => $customer->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'ready_for_pickup',
            'delivery_method' => 'pickup',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/delivery-orders')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $waitingOrder->id);
    }

    public function test_order_with_active_assignment_is_not_in_delivery_queue(): void
    {
        $admin = User::factory()->admin()->create();
        $customer = User::factory()->create();
        $courier = User::factory()->courier()->create();
        $restaurant = Restaurant::factory()->create();

        $order = Order::create([
            'order_number' => 'ADMIN-QUEUE-003',
            'user_id' => $customer->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'ready_for_pickup',
            'delivery_method' => 'platform_courier',
        ]);

        DeliveryAssignment::create([
            'order_id' => $order->id,
            'courier_id' => $courier->id,
            'status' => 'offered',
            'assigned_at' => now(),
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/delivery-orders')
            ->assertOk()
            ->assertJsonCount(0, 'data.data');
    }

    public function test_customer_cannot_access_admin_courier_endpoints(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/admin/couriers')
            ->assertForbidden();
    }

    public function test_guest_cannot_access_admin_courier_endpoints(): void
    {
        $this->getJson('/api/v1/admin/couriers')
            ->assertUnauthorized();
    }
}
