<?php

namespace Tests\Feature\Api\V1;

use App\Models\CourierEarningRate;
use App\Models\CourierProfile;
use App\Models\DeliveryAssignment;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class CourierFinancialTest extends TestCase
{
    use RefreshDatabase;

    private function courier(): User
    {
        $courier = User::factory()->courier()->create();
        CourierProfile::create(['user_id' => $courier->id, 'vehicle_type' => 'motorcycle', 'availability_status' => 'busy', 'is_verified' => true, 'verified_at' => now()]);
        return $courier;
    }

    private function assignment(User $courier, string $status = 'on_the_way'): DeliveryAssignment
    {
        $customer = User::factory()->create();
        $order = Order::create(['order_number' => 'POD-'.uniqid(), 'user_id' => $customer->id, 'restaurant_id' => Restaurant::factory()->create()->id, 'status' => $status === 'on_the_way' ? 'on_the_way' : 'ready_for_pickup', 'delivery_method' => 'platform_courier']);
        return $order->deliveryAssignments()->create(['courier_id' => $courier->id, 'status' => $status, 'assigned_at' => now()]);
    }

    public function test_valid_proof_is_required_before_completion_and_creates_one_earning(): void
    {
        Storage::fake('local');
        $courier = $this->courier();
        $assignment = $this->assignment($courier);
        CourierEarningRate::create(['name' => 'Tarif uji', 'base_amount' => 12000, 'per_km_amount' => 0, 'active' => true, 'effective_from' => now()->subMinute()]);

        $this->actingAs($courier, 'sanctum')->patchJson("/api/v1/courier/assignments/{$assignment->id}/complete")->assertStatus(422);
        $this->actingAs($courier, 'sanctum')->post("/api/v1/courier/assignments/{$assignment->id}/proof", ['proof' => UploadedFile::fake()->image('proof.jpg', 100, 100)])->assertCreated();
        $this->actingAs($courier, 'sanctum')->patchJson("/api/v1/courier/assignments/{$assignment->id}/complete")->assertOk()->assertJsonPath('data.assignment.status', 'delivered');
        $this->assertDatabaseHas('courier_earnings', ['delivery_assignment_id' => $assignment->id, 'amount' => 12000, 'status' => 'available']);
        $this->assertDatabaseCount('courier_earnings', 1);
    }

    public function test_invalid_and_foreign_proof_uploads_are_rejected(): void
    {
        Storage::fake('local');
        $courier = $this->courier();
        $other = $this->courier();
        $assignment = $this->assignment($other);

        $this->actingAs($courier, 'sanctum')->post("/api/v1/courier/assignments/{$assignment->id}/proof", ['proof' => UploadedFile::fake()->image('proof.jpg')])->assertNotFound();
        $own = $this->assignment($courier);
        $this->actingAs($courier, 'sanctum')->post("/api/v1/courier/assignments/{$own->id}/proof", ['proof' => UploadedFile::fake()->create('proof.txt', 10, 'text/plain')])->assertUnprocessable();
    }

    public function test_customer_can_only_download_own_proof(): void
    {
        Storage::fake('local');
        $courier = $this->courier();
        $assignment = $this->assignment($courier);
        $this->actingAs($courier, 'sanctum')->post("/api/v1/courier/assignments/{$assignment->id}/proof", ['proof' => UploadedFile::fake()->image('proof.png')])->assertCreated();
        $customer = $assignment->order()->firstOrFail()->user;
        $otherCustomer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')->get("/api/v1/delivery-assignments/{$assignment->id}/proof/file")->assertOk();
        $this->actingAs($otherCustomer, 'sanctum')->get("/api/v1/delivery-assignments/{$assignment->id}/proof/file")->assertNotFound();
    }

    public function test_admin_adjustment_and_manual_payment_are_idempotent_and_cannot_overdraw(): void
    {
        $courier = $this->courier();
        $admin = User::factory()->admin()->create();
        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/courier-earnings/{$courier->id}/adjustment", ['kind' => 'adjustment_debit', 'amount' => 1, 'reason' => 'Tidak boleh debit tanpa saldo'])
            ->assertUnprocessable();

        $this->actingAs($admin, 'sanctum')
            ->postJson("/api/v1/admin/courier-earnings/{$courier->id}/adjustment", ['kind' => 'adjustment_credit', 'amount' => 5000, 'reason' => 'Kompensasi operasional'])
            ->assertCreated();
        $payload = ['idempotency_key' => 'courier-payment-test-1', 'transfer_reference' => 'TRF-001'];
        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/courier-earnings/{$courier->id}/pay", $payload)->assertCreated();
        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/courier-earnings/{$courier->id}/pay", $payload)->assertOk();
        $this->assertDatabaseCount('courier_payments', 1);
        $this->assertDatabaseHas('courier_earnings', ['courier_id' => $courier->id, 'status' => 'paid', 'amount' => 5000]);
    }
}
