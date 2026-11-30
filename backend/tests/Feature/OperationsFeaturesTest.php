<?php

namespace Tests\Feature;

use App\Models\DeliveryAssignment;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\Payment;
use App\Models\Payout;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class OperationsFeaturesTest extends TestCase
{
    use RefreshDatabase;

    private function restaurant(User $owner): Restaurant
    {
        return Restaurant::factory()->create(['user_id' => $owner->id, 'status' => 'active']);
    }

    private function payout(Restaurant $restaurant, string $status = 'pending'): Payout
    {
        return $restaurant->payouts()->create(['amount' => 50000, 'status' => $status, 'requested_at' => now(), 'idempotency_key' => (string) Str::uuid()]);
    }

    public function test_admin_can_review_and_transition_payout_with_audit_and_seller_notification(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $payout = $this->payout($restaurant);
        $admin = User::factory()->admin()->create();

        $this->actingAs($owner, 'sanctum')->getJson('/api/v1/admin/payouts')->assertForbidden();
        $this->actingAs($admin, 'sanctum')->getJson('/api/v1/admin/payouts/overview')->assertOk()->assertJsonPath('data.pending.count', 1);
        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/payouts/{$payout->id}/approve")->assertOk()->assertJsonPath('data.status', 'processing');
        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/payouts/{$payout->id}/paid", ['reference' => 'TRF-12345'])->assertOk()->assertJsonPath('data.status', 'paid');

        $this->assertDatabaseCount('payout_audit_logs', 3);
        $this->assertSame(3, $owner->notifications()->count());
        $this->assertSame('TRF-12345', $payout->fresh()->transfer_reference);
    }

    public function test_filament_payout_and_reconciliation_screens_render_for_admin(): void
    {
        $admin = User::factory()->admin()->create();
        $this->actingAs($admin)->get('/admin/payouts')->assertOk();
        $this->get('/admin/payment-reconciliation')->assertOk();
    }

    public function test_reject_requires_a_reason_and_invalid_payout_transitions_are_blocked(): void
    {
        $owner = User::factory()->restaurant()->create();
        $payout = $this->payout($this->restaurant($owner));
        $admin = User::factory()->admin()->create();

        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/payouts/{$payout->id}/reject")->assertUnprocessable();
        $this->postJson("/api/v1/admin/payouts/{$payout->id}/reject", ['reason' => 'Rekening perlu diverifikasi'])->assertOk()->assertJsonPath('data.status', 'rejected');
        $this->postJson("/api/v1/admin/payouts/{$payout->id}/paid", ['reference' => 'TRF-12345'])->assertUnprocessable();
        $this->assertSame('Rekening perlu diverifikasi', $payout->fresh()->rejection_reason);
    }

    public function test_courier_location_is_assignment_scoped_and_customer_can_only_track_owned_order(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $customer = User::factory()->create();
        $otherCustomer = User::factory()->create();
        $courier = User::factory()->courier()->create();
        $order = $restaurant->orders()->create(['order_number' => 'LB-'.Str::ulid(), 'user_id' => $customer->id, 'status' => 'on_the_way', 'delivery_method' => 'platform_courier', 'subtotal' => 50000, 'delivery_fee' => 0, 'service_fee' => 0, 'discount' => 0, 'total' => 50000, 'delivery_latitude' => 5.55, 'delivery_longitude' => 95.32]);
        $assignment = DeliveryAssignment::create(['order_id' => $order->id, 'courier_id' => $courier->id, 'status' => 'on_the_way', 'assigned_at' => now()]);

        $this->actingAs($courier, 'sanctum')->postJson("/api/v1/courier/assignments/{$assignment->id}/location", ['latitude' => 5.54, 'longitude' => 95.31, 'reported_at' => now()->toISOString()])->assertOk();
        $this->postJson("/api/v1/courier/assignments/{$assignment->id}/location", ['latitude' => 5.50, 'longitude' => 95.30, 'reported_at' => now()->subSeconds(2)->toISOString()])->assertStatus(409);
        $this->postJson("/api/v1/courier/assignments/{$assignment->id}/location", ['latitude' => 91, 'longitude' => 95.31, 'reported_at' => now()->toISOString()])->assertUnprocessable();
        $otherCourier = User::factory()->courier()->create();
        $this->actingAs($otherCourier, 'sanctum')->postJson("/api/v1/courier/assignments/{$assignment->id}/location", ['latitude' => 5.54, 'longitude' => 95.31, 'reported_at' => now()->toISOString()])->assertNotFound();
        $this->actingAs($otherCustomer, 'sanctum')->getJson("/api/v1/orders/{$order->id}/tracking")->assertNotFound();
        $this->actingAs($customer, 'sanctum')->getJson("/api/v1/orders/{$order->id}/tracking")->assertOk()->assertJsonPath('data.location.latitude', 5.54);
        $assignment->update(['status' => 'delivered']);
        $this->actingAs($courier, 'sanctum')->postJson("/api/v1/courier/assignments/{$assignment->id}/location", ['latitude' => 5.54, 'longitude' => 95.31, 'reported_at' => now()->toISOString()])->assertStatus(409);
    }

    public function test_seller_analytics_is_limited_to_owned_restaurant(): void
    {
        $owner = User::factory()->restaurant()->create();
        $otherOwner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $otherRestaurant = $this->restaurant($otherOwner);

        $this->actingAs($owner, 'sanctum')->getJson("/api/v1/restaurants/{$restaurant->id}/analytics")->assertOk()->assertJsonPath('data.total_orders', 0)->assertJsonPath('data.withdrawable_balance', 0);
        $this->getJson("/api/v1/restaurants/{$otherRestaurant->id}/analytics")->assertNotFound();
    }

    public function test_reconciliation_endpoint_is_admin_only_and_read_only(): void
    {
        $user = User::factory()->create();
        $admin = User::factory()->admin()->create();
        $this->actingAs($user, 'sanctum')->getJson('/api/v1/admin/reconciliation')->assertForbidden();
        $this->actingAs($admin, 'sanctum')->getJson('/api/v1/admin/reconciliation')->assertOk()->assertJsonStructure(['data' => ['summary', 'findings']]);
        $this->assertSame(0, Payout::count());
    }

    public function test_seller_analytics_splits_cod_from_midtrans_and_excludes_cancelled_product_sales(): void
    {
        $owner = User::factory()->restaurant()->create();
        $customer = User::factory()->create();
        $restaurant = $this->restaurant($owner);
        $deliveredMidtrans = $restaurant->orders()->create(['order_number' => 'LB-'.Str::ulid(), 'user_id' => $customer->id, 'status' => 'delivered', 'delivery_method' => 'pickup', 'subtotal' => 30000, 'total' => 30000, 'completed_at' => now()]);
        $deliveredCod = $restaurant->orders()->create(['order_number' => 'LB-'.Str::ulid(), 'user_id' => $customer->id, 'status' => 'delivered', 'delivery_method' => 'pickup', 'subtotal' => 20000, 'total' => 20000, 'completed_at' => now()]);
        $cancelled = $restaurant->orders()->create(['order_number' => 'LB-'.Str::ulid(), 'user_id' => $customer->id, 'status' => 'cancelled', 'delivery_method' => 'pickup', 'subtotal' => 90000, 'total' => 90000]);
        foreach ([[$deliveredMidtrans, 'midtrans', 'paid'], [$deliveredCod, 'cod', 'unpaid'], [$cancelled, 'midtrans', 'paid']] as [$order, $method, $status]) {
            $payment = Payment::create(['payment_number' => 'LPAY-'.Str::ulid(), 'user_id' => $customer->id, 'payment_method' => $method, 'provider' => $method === 'midtrans' ? 'midtrans' : null, 'status' => $status, 'amount' => $order->total, 'currency' => 'IDR']);
            $payment->orders()->attach($order->id);
            OrderItem::create(['order_id' => $order->id, 'menu_name' => $order === $cancelled ? 'Batal' : 'Menu Laris', 'unit_price' => $order->subtotal, 'quantity' => 1, 'subtotal' => $order->subtotal]);
        }

        $this->actingAs($owner, 'sanctum')->getJson("/api/v1/restaurants/{$restaurant->id}/analytics?from=".now()->toDateString().'&to='.now()->toDateString())
            ->assertOk()->assertJsonPath('data.completed_orders', 2)->assertJsonPath('data.sales_subtotal', 50000)->assertJsonPath('data.eligible_midtrans', 30000)->assertJsonPath('data.cod_revenue', 20000)->assertJsonPath('data.top_products.0.name', 'Menu Laris');
    }

    public function test_order_state_notifications_are_persisted_once_per_state_change(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $customer = User::factory()->create();
        $order = $restaurant->orders()->create(['order_number' => 'LB-'.Str::ulid(), 'user_id' => $customer->id, 'status' => 'pending', 'delivery_method' => 'pickup', 'subtotal' => 1000, 'total' => 1000]);
        $order->update(['status' => 'confirmed']);
        $order->update(['status' => 'confirmed']);
        $this->assertSame(2, $customer->notifications()->count());
        $this->assertSame(2, $owner->notifications()->count());
    }
}
