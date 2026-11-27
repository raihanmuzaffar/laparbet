<?php

namespace Tests\Feature\Api\V1;

use App\Models\Order;
use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminPaymentTest extends TestCase
{
    use RefreshDatabase;

    private function createPayment(User $user, array $attributes = []): Payment
    {
        $payment = $user->payments()->create(array_merge([
            'payment_number' => 'LPAY-'.str()->upper(str()->random(12)),
            'payment_method' => 'midtrans',
            'provider' => 'midtrans',
            'status' => 'unpaid',
            'amount' => 50000,
            'currency' => 'IDR',
        ], $attributes));

        $restaurant = Restaurant::factory()->create();

        $order = Order::create([
            'order_number' => 'LORD-'.str()->upper(str()->random(12)),
            'user_id' => $user->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'pending',
            'delivery_method' => 'pickup',
            'subtotal' => 50000,
            'total' => 50000,
        ]);

        $payment->orders()->attach($order->id);

        return $payment;
    }

    public function test_admin_can_list_all_payments(): void
    {
        $admin = User::factory()->admin()->create();
        $firstCustomer = User::factory()->create();
        $secondCustomer = User::factory()->create();

        $firstPayment = $this->createPayment($firstCustomer);
        $this->createPayment($secondCustomer, [
            'status' => 'paid',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/payments')
            ->assertOk()
            ->assertJsonCount(2, 'data.data')
            ->assertJsonFragment([
                'id' => $firstPayment->id,
                'payment_number' => $firstPayment->payment_number,
            ]);
    }

    public function test_admin_can_filter_payments_by_status(): void
    {
        $admin = User::factory()->admin()->create();

        $paid = $this->createPayment(User::factory()->create(), [
            'status' => 'paid',
        ]);

        $this->createPayment(User::factory()->create(), [
            'status' => 'failed',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/payments?status=paid')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $paid->id);
    }

    public function test_admin_can_search_payments_by_payment_number(): void
    {
        $admin = User::factory()->admin()->create();

        $payment = $this->createPayment(User::factory()->create(), [
            'payment_number' => 'LPAY-SEARCH-001',
        ]);

        $this->createPayment(User::factory()->create(), [
            'payment_number' => 'LPAY-OTHER-002',
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/payments?search=SEARCH-001')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $payment->id);
    }

    public function test_admin_can_filter_duplicate_settlement_payments(): void
    {
        $admin = User::factory()->admin()->create();

        $duplicate = $this->createPayment(User::factory()->create(), [
            'metadata' => [
                'reconciliation' => [
                    'duplicate_settlement_detected' => true,
                ],
            ],
        ]);

        $this->createPayment(User::factory()->create(), [
            'metadata' => [
                'reconciliation' => [
                    'duplicate_settlement_detected' => false,
                ],
            ],
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/payments?duplicate_settlement=1')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $duplicate->id)
            ->assertJsonPath('data.data.0.duplicate_settlement_detected', true);
    }

    public function test_admin_can_filter_payments_without_duplicate_settlement(): void
    {
        $admin = User::factory()->admin()->create();

        $this->createPayment(User::factory()->create(), [
            'metadata' => [
                'reconciliation' => [
                    'duplicate_settlement_detected' => true,
                ],
            ],
        ]);

        $normal = $this->createPayment(User::factory()->create(), [
            'metadata' => [
                'reconciliation' => [
                    'duplicate_settlement_detected' => false,
                ],
            ],
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/payments?duplicate_settlement=0')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $normal->id)
            ->assertJsonPath('data.data.0.duplicate_settlement_detected', false);
    }

    public function test_admin_can_view_payment_detail_and_attempt_information(): void
    {
        $admin = User::factory()->admin()->create();
        $customer = User::factory()->create();

        $payment = $this->createPayment($customer);

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'idempotency_key' => str()->uuid()->toString(),
            'provider_transaction_id' => 'MIDTRANS-TRANSACTION-001',
            'status' => 'pending',
            'gateway_response_code' => '201',
            'expires_at' => now()->addDay(),
        ]);

        $this->actingAs($admin, 'sanctum')
            ->getJson("/api/v1/admin/payments/{$payment->id}")
            ->assertOk()
            ->assertJsonPath('data.id', $payment->id)
            ->assertJsonPath('data.user.id', $customer->id)
            ->assertJsonPath('data.attempts.0.id', $attempt->id)
            ->assertJsonPath('data.attempts.0.provider_order_id', $attempt->provider_order_id)
            ->assertJsonPath('data.attempts.0.provider_transaction_id', 'MIDTRANS-TRANSACTION-001')
            ->assertJsonMissingPath('data.attempts.0.idempotency_key')
            ->assertJsonMissingPath('data.attempts.0.gateway_response')
            ->assertJsonMissingPath('data.attempts.0.snap_token');
    }

    public function test_customer_cannot_access_admin_payment_detail(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment(User::factory()->create());

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/admin/payments/{$payment->id}")
            ->assertForbidden();
    }

    public function test_guest_cannot_access_admin_payment_monitoring(): void
    {
        $this->getJson('/api/v1/admin/payments')
            ->assertUnauthorized();
    }

    public function test_admin_payment_monitoring_rejects_invalid_filters(): void
    {
        $admin = User::factory()->admin()->create();

        $this->actingAs($admin, 'sanctum')
            ->getJson('/api/v1/admin/payments?status=unknown')
            ->assertUnprocessable()
            ->assertJsonValidationErrors('status');
    }
}
