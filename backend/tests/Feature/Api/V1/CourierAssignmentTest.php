<?php

namespace Tests\Feature\Api\V1;

use App\Models\CourierProfile;
use App\Models\CourierApplication;
use App\Models\DeliveryAssignment;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CourierAssignmentTest extends TestCase
{
    use RefreshDatabase;

    private function createOrder(
        string $number,
        string $method = 'platform_courier',
        string $status = 'ready_for_pickup'
    ): Order {
        return Order::create([
            'order_number' => $number,
            'user_id' => User::factory()->create()->id,
            'restaurant_id' => Restaurant::factory()->create(['status' => 'active'])->id,
            'status' => $status,
            'delivery_method' => $method,
        ]);
    }

    private function createCourier(
        string $availability = 'available',
        bool $verified = true
    ): User {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'availability_status' => $availability,
            'is_verified' => $verified,
            'verified_at' => $verified ? now() : null,
        ]);

        return $courier;
    }

    private function createOfferedAssignment(
        Order $order,
        User $courier
    ): DeliveryAssignment {
        return $order->deliveryAssignments()->create([
            'courier_id' => $courier->id,
            'status' => 'offered',
            'assigned_at' => now(),
        ]);
    }

    public function test_admin_can_assign_available_verified_courier(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier();
        $order = $this->createOrder('ASSIGN-001');
        CourierApplication::create([
            'restaurant_id' => $order->restaurant_id,
            'applicant_user_id' => $courier->id,
            'candidate_name' => $courier->name,
            'phone' => '081234567890',
            'address' => 'Jalan Merdeka 1',
            'vehicle_type' => 'motorcycle',
            'status' => 'approved',
            'candidate_confirmed_at' => now(),
            'approved_at' => now(),
        ]);

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", [
                'courier_id' => $courier->id,
                'notes' => 'Antar dengan hati-hati.',
            ])
            ->assertCreated()
            ->assertJsonPath('data.assignment.courier_id', $courier->id)
            ->assertJsonPath('data.assignment.order_id', $order->id)
            ->assertJsonPath('data.assignment.assigned_by', $admin->id)
            ->assertJsonPath('data.assignment.status', 'offered')
            ->assertJsonPath('data.assignment.notes', 'Antar dengan hati-hati.');

        $this->assertDatabaseHas('delivery_assignments', [
            'order_id' => $order->id,
            'courier_id' => $courier->id,
            'assigned_by' => $admin->id,
            'status' => 'offered',
        ]);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'busy',
        ]);
    }

    public function test_admin_cannot_assign_unverified_courier(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier(verified: false);
        $order = $this->createOrder('ASSIGN-002');

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", [
                'courier_id' => $courier->id,
            ])
            ->assertStatus(422);

        $this->assertDatabaseMissing('delivery_assignments', [
            'order_id' => $order->id,
        ]);
    }

    public function test_admin_cannot_assign_courier_without_approved_restaurant_relationship(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier();
        $order = $this->createOrder('ASSIGN-RELATION-001');

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", ['courier_id' => $courier->id])
            ->assertStatus(403);
    }

    public function test_admin_cannot_assign_from_suspended_or_deleted_restaurant(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier();
        $order = $this->createOrder('ASSIGN-RESTAURANT-001');
        $restaurant = $order->restaurant;
        $restaurant->update(['status' => 'suspended']);
        CourierApplication::create([
            'restaurant_id' => $restaurant->id,
            'applicant_user_id' => $courier->id,
            'candidate_name' => $courier->name,
            'phone' => '081234567892',
            'address' => 'Jalan Merdeka 2',
            'vehicle_type' => 'motorcycle',
            'status' => 'approved',
            'candidate_confirmed_at' => now(),
            'approved_at' => now(),
        ]);

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", ['courier_id' => $courier->id])
            ->assertStatus(409);

        $restaurant->update(['status' => 'active']);
        $restaurant->delete();
        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", ['courier_id' => $courier->id])
            ->assertStatus(409);
    }

    public function test_admin_cannot_assign_offline_courier(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier(availability: 'offline');
        $order = $this->createOrder('ASSIGN-003');

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", [
                'courier_id' => $courier->id,
            ])
            ->assertStatus(409);
    }

    public function test_admin_cannot_assign_non_platform_delivery_order(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier();
        $order = $this->createOrder('ASSIGN-004', 'restaurant_delivery');

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", [
                'courier_id' => $courier->id,
            ])
            ->assertStatus(422);
    }

    public function test_admin_cannot_assign_order_that_is_not_ready(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier();
        $order = $this->createOrder('ASSIGN-005', status: 'preparing');

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$order->id}/assign-courier", [
                'courier_id' => $courier->id,
            ])
            ->assertStatus(409);
    }

    public function test_admin_cannot_assign_courier_with_active_assignment(): void
    {
        $admin = User::factory()->admin()->create();
        $courier = $this->createCourier(availability: 'busy');

        $firstOrder = $this->createOrder('ASSIGN-006');
        $this->createOfferedAssignment($firstOrder, $courier);

        $secondOrder = $this->createOrder('ASSIGN-007');

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/orders/{$secondOrder->id}/assign-courier", [
                'courier_id' => $courier->id,
            ])
            ->assertStatus(409);

        $this->assertDatabaseMissing('delivery_assignments', [
            'order_id' => $secondOrder->id,
        ]);
    }

    public function test_courier_can_list_only_own_active_assignments(): void
    {
        $courier = $this->createCourier(availability: 'busy');
        $otherCourier = $this->createCourier(availability: 'busy');

        $offeredOrder = $this->createOrder('ASSIGN-008');
        $acceptedOrder = $this->createOrder('ASSIGN-008B');
        $otherOrder = $this->createOrder('ASSIGN-009');

        $offered = $this->createOfferedAssignment($offeredOrder, $courier);
        $accepted = $this->createOfferedAssignment($acceptedOrder, $courier);
        $accepted->update(['status' => 'accepted']);

        $this->createOfferedAssignment($otherOrder, $otherCourier);

        $this->actingAs($courier, 'sanctum')
            ->getJson('/api/v1/courier/assignments')
            ->assertOk()
            ->assertJsonCount(2, 'data.data')
            ->assertJsonFragment(['id' => $offered->id, 'status' => 'offered'])
            ->assertJsonFragment(['id' => $accepted->id, 'status' => 'accepted']);
    }

    public function test_courier_can_accept_own_offer(): void
    {
        $courier = $this->createCourier(availability: 'busy');
        $order = $this->createOrder('ASSIGN-010');
        $assignment = $this->createOfferedAssignment($order, $courier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/accept")
            ->assertOk()
            ->assertJsonPath('data.assignment.status', 'accepted');

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'accepted',
        ]);

        $this->assertNotNull($assignment->fresh()->accepted_at);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'busy',
        ]);
    }

    public function test_courier_can_reject_offer_and_become_available(): void
    {
        $courier = $this->createCourier(availability: 'busy');
        $order = $this->createOrder('ASSIGN-011');
        $assignment = $this->createOfferedAssignment($order, $courier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/reject")
            ->assertOk()
            ->assertJsonPath('data.assignment.status', 'rejected');

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'rejected',
        ]);

        $this->assertNotNull($assignment->fresh()->rejected_at);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'available',
        ]);
    }

    public function test_courier_cannot_accept_another_couriers_offer(): void
    {
        $courier = $this->createCourier(availability: 'busy');
        $otherCourier = $this->createCourier(availability: 'busy');

        $order = $this->createOrder('ASSIGN-012');
        $assignment = $this->createOfferedAssignment($order, $otherCourier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/accept")
            ->assertNotFound();

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'offered',
        ]);
    }

    public function test_courier_cannot_reject_another_couriers_offer(): void
    {
        $courier = $this->createCourier(availability: 'busy');
        $otherCourier = $this->createCourier(availability: 'busy');

        $order = $this->createOrder('ASSIGN-013');
        $assignment = $this->createOfferedAssignment($order, $otherCourier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/reject")
            ->assertNotFound();

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'offered',
        ]);
    }

    public function test_courier_cannot_accept_already_processed_offer(): void
    {
        $courier = $this->createCourier(availability: 'busy');
        $order = $this->createOrder('ASSIGN-014');
        $assignment = $this->createOfferedAssignment($order, $courier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/accept")
            ->assertOk();

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/accept")
            ->assertStatus(409);
    }

    public function test_customer_cannot_access_courier_assignments(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/courier/assignments')
            ->assertForbidden();
    }

    public function test_guest_cannot_access_courier_assignments(): void
    {
        $this->getJson('/api/v1/courier/assignments')
            ->assertUnauthorized();
    }

    public function test_courier_summary_and_history_are_limited_to_the_authenticated_courier(): void
    {
        $courier = $this->createCourier(availability: 'busy');
        $otherCourier = $this->createCourier(availability: 'busy');
        $completed = $this->createOrder('SUMMARY-001', status: 'delivered');
        $offered = $this->createOrder('SUMMARY-002');
        $foreign = $this->createOrder('SUMMARY-003');

        $completed->deliveryAssignments()->create([
            'courier_id' => $courier->id,
            'status' => 'delivered',
            'assigned_at' => now()->subHour(),
            'delivered_at' => now(),
        ]);
        $this->createOfferedAssignment($offered, $courier);
        $this->createOfferedAssignment($foreign, $otherCourier);

        $this->actingAs($courier, 'sanctum')
            ->getJson('/api/v1/courier/assignments/summary')
            ->assertOk()
            ->assertJsonPath('data.active_count', 1)
            ->assertJsonPath('data.offered_count', 1)
            ->assertJsonPath('data.completed_today', 1)
            ->assertJsonPath('data.courier_profile.availability_status', 'busy');

        $this->actingAs($courier, 'sanctum')
            ->getJson('/api/v1/courier/assignments?scope=history')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $completed->deliveryAssignments()->first()->id);
    }

    public function test_courier_assignment_list_rejects_invalid_scope_and_status(): void
    {
        $courier = $this->createCourier();

        $this->actingAs($courier, 'sanctum')
            ->getJson('/api/v1/courier/assignments?scope=unknown&status=unknown')
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['scope', 'status']);
    }
}
