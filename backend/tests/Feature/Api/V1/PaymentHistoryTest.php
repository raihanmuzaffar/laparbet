<?php

namespace Tests\Feature\Api\V1;

use App\Models\Order;
use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PaymentHistoryTest extends TestCase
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

    public function test_customer_can_view_own_payment_history(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer);

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/payments')
            ->assertOk()
            ->assertJsonPath('data.data.0.id', $payment->id)
            ->assertJsonPath('data.data.0.payment_number', $payment->payment_number)
            ->assertJsonPath('data.data.0.orders.0.order_number', $payment->orders()->first()->order_number);
    }

    public function test_customer_can_filter_payment_history_by_status(): void
    {
        $customer = User::factory()->create();

        $paid = $this->createPayment($customer, [
            'status' => 'paid',
        ]);

        $this->createPayment($customer, [
            'status' => 'failed',
        ]);

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/payments?status=paid')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $paid->id);
    }

    public function test_customer_can_filter_payment_history_by_payment_method(): void
    {
        $customer = User::factory()->create();

        $cod = $this->createPayment($customer, [
            'payment_method' => 'cod',
            'provider' => null,
        ]);

        $this->createPayment($customer, [
            'payment_method' => 'midtrans',
        ]);

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/payments?payment_method=cod')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $cod->id);
    }

    public function test_customer_can_view_payment_detail_and_attempt_history(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer);

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'idempotency_key' => str()->uuid()->toString(),
            'status' => 'pending',
            'gateway_response_code' => '201',
            'expires_at' => now()->addDay(),
        ]);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}")
            ->assertOk()
            ->assertJsonPath('data.id', $payment->id)
            ->assertJsonPath('data.attempts.0.id', $attempt->id)
            ->assertJsonPath('data.attempts.0.attempt_number', 1)
            ->assertJsonPath('data.orders.0.total', 50000)
            ->assertJsonMissingPath('data.attempts.0.idempotency_key')
            ->assertJsonMissingPath('data.attempts.0.gateway_response');
    }

    public function test_customer_cannot_view_another_customers_payment(): void
    {
        $owner = User::factory()->create();
        $anotherCustomer = User::factory()->create();

        $payment = $this->createPayment($owner);

        $this->actingAs($anotherCustomer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}")
            ->assertNotFound();
    }

    public function test_customer_cannot_view_admin_payment_monitoring(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/admin/payments')
            ->assertForbidden();
    }

    public function test_guest_cannot_view_payment_history(): void
    {
        $this->getJson('/api/v1/payments')
            ->assertUnauthorized();
    }

    public function test_customer_payment_history_rejects_invalid_filters(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/payments?status=unknown')
            ->assertUnprocessable()
            ->assertJsonValidationErrors('status');
    }
}
