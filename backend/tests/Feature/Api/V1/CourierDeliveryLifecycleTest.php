<?php

namespace Tests\Feature\Api\V1;

use App\Models\CourierProfile;
use App\Models\DeliveryAssignment;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class CourierDeliveryLifecycleTest extends TestCase
{
    use RefreshDatabase;

    private function createCourier(): User
    {
        $courier = User::factory()->courier()->create();

        CourierProfile::create([
            'user_id' => $courier->id,
            'vehicle_type' => 'motorcycle',
            'availability_status' => 'busy',
            'is_verified' => true,
            'verified_at' => now(),
        ]);

        return $courier;
    }

    private function createOrder(string $number, string $status = 'ready_for_pickup'): Order
    {
        return Order::create([
            'order_number' => $number,
            'user_id' => User::factory()->create()->id,
            'restaurant_id' => Restaurant::factory()->create()->id,
            'status' => $status,
            'delivery_method' => 'platform_courier',
        ]);
    }

    private function createAssignment(
        Order $order,
        User $courier,
        string $status = 'accepted'
    ): DeliveryAssignment {
        return $order->deliveryAssignments()->create([
            'courier_id' => $courier->id,
            'status' => $status,
            'assigned_at' => now(),
            'accepted_at' => in_array($status, [
                'accepted',
                'picked_up',
                'on_the_way',
            ], true) ? now() : null,
            'picked_up_at' => in_array($status, [
                'picked_up',
                'on_the_way',
            ], true) ? now() : null,
        ]);
    }

    private function addProof(User $courier, DeliveryAssignment $assignment): void
    {
        Storage::fake('local');
        $this->actingAs($courier, 'sanctum')
            ->post("/api/v1/courier/assignments/{$assignment->id}/proof", [
                'proof' => UploadedFile::fake()->image('delivery-proof.jpg'),
            ])
            ->assertSuccessful();
    }

    public function test_courier_can_pickup_accepted_order(): void
    {
        $courier = $this->createCourier();
        $order = $this->createOrder('LIFECYCLE-001');
        $assignment = $this->createAssignment($order, $courier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/pickup")
            ->assertOk()
            ->assertJsonPath('data.assignment.status', 'picked_up')
            ->assertJsonPath('data.assignment.order.status', 'picked_up');

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'picked_up',
        ]);

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'picked_up',
        ]);

        $this->assertNotNull($assignment->fresh()->picked_up_at);
    }

    public function test_courier_cannot_pickup_order_before_accepting_offer(): void
    {
        $courier = $this->createCourier();
        $order = $this->createOrder('LIFECYCLE-002');
        $assignment = $this->createAssignment($order, $courier, 'offered');

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/pickup")
            ->assertStatus(409);

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'offered',
        ]);

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'ready_for_pickup',
        ]);
    }

    public function test_courier_can_start_delivery_after_pickup(): void
    {
        $courier = $this->createCourier();
        $order = $this->createOrder('LIFECYCLE-003', 'picked_up');
        $assignment = $this->createAssignment($order, $courier, 'picked_up');

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/start-delivery")
            ->assertOk()
            ->assertJsonPath('data.assignment.status', 'on_the_way')
            ->assertJsonPath('data.assignment.order.status', 'on_the_way');

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'on_the_way',
        ]);

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'on_the_way',
        ]);
    }

    public function test_courier_cannot_start_delivery_before_pickup(): void
    {
        $courier = $this->createCourier();
        $order = $this->createOrder('LIFECYCLE-004');
        $assignment = $this->createAssignment($order, $courier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/start-delivery")
            ->assertStatus(409);

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'accepted',
        ]);
    }

    public function test_courier_can_complete_delivery_and_become_available(): void
    {
        $courier = $this->createCourier();
        $order = $this->createOrder('LIFECYCLE-005', 'on_the_way');
        $assignment = $this->createAssignment($order, $courier, 'on_the_way');
        $this->addProof($courier, $assignment);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/complete")
            ->assertOk()
            ->assertJsonPath('data.assignment.status', 'delivered')
            ->assertJsonPath('data.assignment.order.status', 'delivered');

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'delivered',
        ]);

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'delivered',
        ]);

        $this->assertNotNull($assignment->fresh()->delivered_at);
        $this->assertNotNull($order->fresh()->completed_at);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'available',
        ]);
    }

    public function test_courier_cannot_complete_delivery_before_starting_delivery(): void
    {
        $courier = $this->createCourier();
        $order = $this->createOrder('LIFECYCLE-006', 'picked_up');
        $assignment = $this->createAssignment($order, $courier, 'picked_up');

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/complete")
            ->assertStatus(409);

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'picked_up',
        ]);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'busy',
        ]);
    }

    public function test_courier_cannot_update_another_couriers_assignment(): void
    {
        $courier = $this->createCourier();
        $otherCourier = $this->createCourier();

        $order = $this->createOrder('LIFECYCLE-007');
        $assignment = $this->createAssignment($order, $otherCourier);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/pickup")
            ->assertNotFound();

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'accepted',
        ]);
    }

    public function test_courier_remains_busy_when_another_active_assignment_exists(): void
    {
        $courier = $this->createCourier();

        $order = $this->createOrder('LIFECYCLE-008', 'on_the_way');
        $assignment = $this->createAssignment($order, $courier, 'on_the_way');

        $otherOrder = $this->createOrder('LIFECYCLE-009', 'picked_up');
        $this->createAssignment($otherOrder, $courier, 'picked_up');
        $this->addProof($courier, $assignment);

        $this->actingAs($courier, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/complete")
            ->assertOk();

        $this->assertDatabaseHas('delivery_assignments', [
            'id' => $assignment->id,
            'status' => 'delivered',
        ]);

        $this->assertDatabaseHas('courier_profiles', [
            'user_id' => $courier->id,
            'availability_status' => 'busy',
        ]);
    }

    public function test_customer_cannot_access_delivery_lifecycle(): void
    {
        $customer = User::factory()->create();
        $courier = $this->createCourier();

        $order = $this->createOrder('LIFECYCLE-010');
        $assignment = $this->createAssignment($order, $courier);

        $this->actingAs($customer, 'sanctum')
            ->patchJson("/api/v1/courier/assignments/{$assignment->id}/pickup")
            ->assertForbidden();
    }

    public function test_guest_cannot_access_delivery_lifecycle(): void
    {
        $courier = $this->createCourier();

        $order = $this->createOrder('LIFECYCLE-011');
        $assignment = $this->createAssignment($order, $courier);

        $this->patchJson("/api/v1/courier/assignments/{$assignment->id}/pickup")
            ->assertUnauthorized();
    }
}
