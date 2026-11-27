<?php

namespace Tests\Feature\Api\V1;

use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use App\Services\Payments\MidtransService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Mockery;
use RuntimeException;
use Tests\TestCase;

class PaymentInitializationTest extends TestCase
{
    use RefreshDatabase;

    private function createPayment(
        User $customer,
        string $method = 'midtrans',
        string $status = 'unpaid'
    ): Payment {
        $restaurant = Restaurant::factory()->create([
            'status' => 'active',
            'is_open' => true,
        ]);

        $order = $customer->orders()->create([
            'order_number' => 'LORD-'.fake()->unique()->numerify('########'),
            'restaurant_id' => $restaurant->id,
            'status' => 'pending',
            'delivery_method' => 'pickup',
            'subtotal' => 25000,
            'delivery_fee' => 0,
            'service_fee' => 0,
            'discount' => 0,
            'total' => 25000,
        ]);

        $payment = $customer->payments()->create([
            'payment_number' => 'LPAY-'.fake()->unique()->numerify('########'),
            'payment_method' => $method,
            'provider' => $method === 'midtrans' ? 'midtrans' : null,
            'status' => $status,
            'amount' => 25000,
            'currency' => 'IDR',
        ]);

        $payment->orders()->attach($order->id);

        return $payment;
    }

    private function mockSuccessfulMidtrans(): MidtransService
    {
        $midtrans = Mockery::mock(MidtransService::class);

        $midtrans->shouldReceive('createSnapTransaction')
            ->once()
            ->andReturn([
                'token' => 'sandbox-snap-token',
                'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v2/vtweb/sandbox-token',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        return $midtrans;
    }

    public function test_customer_can_initialize_midtrans_payment(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer);

        $midtrans = Mockery::mock(MidtransService::class);

        $midtrans->shouldReceive('createSnapTransaction')
            ->once()
            ->andReturn([
                'token' => 'sandbox-snap-token',
                'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v2/vtweb/sandbox-token',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertOk()
            ->assertJsonPath('data.payment_id', $payment->id)
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.attempt.attempt_number', 1)
            ->assertJsonPath('data.attempt.status', 'pending')
            ->assertJsonPath('data.attempt.snap_token', 'sandbox-snap-token')
            ->assertJsonPath('data.reused', false);

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'payment_id' => $payment->id,
            'attempt_number' => 1,
            'status' => 'pending',
            'snap_token' => 'sandbox-snap-token',
        ]);

        $this->assertDatabaseCount('payment_attempts', 1);
    }

    public function test_initialization_reuses_existing_pending_attempt(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer);

        $this->mockSuccessfulMidtrans();

        $firstResponse = $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize");

        $firstResponse->assertOk();

        $secondResponse = $this->postJson(
            "/api/v1/payments/{$payment->id}/initialize"
        );

        $secondResponse
            ->assertOk()
            ->assertJsonPath('data.attempt.attempt_number', 1)
            ->assertJsonPath('data.attempt.snap_token', 'sandbox-snap-token')
            ->assertJsonPath('data.reused', true);

        $this->assertDatabaseCount('payment_attempts', 1);
    }

    public function test_customer_cannot_initialize_another_users_payment(): void
    {
        $owner = User::factory()->create();
        $anotherCustomer = User::factory()->create();

        $payment = $this->createPayment($owner);

        $this->actingAs($anotherCustomer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertNotFound();

        $this->assertDatabaseCount('payment_attempts', 0);
    }

    public function test_cod_payment_cannot_be_initialized_with_midtrans(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'cod');

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertUnprocessable()
            ->assertJsonPath('message', 'Pembayaran ini tidak menggunakan Midtrans.');

        $this->assertDatabaseCount('payment_attempts', 0);
    }

    public function test_paid_payment_cannot_be_initialized_again(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'paid');

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertStatus(409)
            ->assertJsonPath('message', 'Pembayaran ini tidak dapat diinisialisasi kembali.');

        $this->assertDatabaseCount('payment_attempts', 0);
    }

    public function test_expired_attempt_can_be_retried_with_new_attempt_number(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $firstAttempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
            'expires_at' => now()->subMinute(),
        ]);

        $midtrans = Mockery::mock(MidtransService::class);

        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($firstAttempt->provider_order_id)
            ->andReturn((object) [
                'transaction_status' => 'expire',
                'status_code' => '200',
            ]);

        $midtrans->shouldReceive('createSnapTransaction')
            ->once()
            ->andReturn([
                'token' => 'sandbox-snap-token',
                'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v2/vtweb/sandbox-token',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertOk()
            ->assertJsonPath('data.attempt.attempt_number', 2)
            ->assertJsonPath('data.attempt.status', 'pending')
            ->assertJsonPath('data.reused', false);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $firstAttempt->id,
            'status' => 'expired',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'payment_id' => $payment->id,
            'attempt_number' => 2,
            'status' => 'pending',
            'snap_token' => 'sandbox-snap-token',
        ]);

        $this->assertDatabaseCount('payment_attempts', 2);
    }

    public function test_gateway_error_keeps_attempt_and_payment_pending_for_reconciliation(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer);

        $midtrans = Mockery::mock(MidtransService::class);

        $midtrans->shouldReceive('createSnapTransaction')
            ->once()
            ->andThrow(new RuntimeException('Simulated Midtrans failure'));

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertStatus(502)
            ->assertJsonPath(
                'message',
                'Status inisialisasi pembayaran belum dapat dipastikan. Silakan periksa kembali beberapa saat lagi.'
            );

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'payment_id' => $payment->id,
            'attempt_number' => 1,
            'status' => 'pending',
        ]);
    }

    public function test_settlement_status_marks_payment_and_attempt_as_paid(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
            'expires_at' => now()->addHours(24),
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($attempt->provider_order_id)
            ->andReturn((object) [
                'transaction_status' => 'settlement',
                'transaction_id' => 'MIDTRANS-TRANSACTION-001',
                'status_code' => '200',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'paid')
            ->assertJsonPath('data.attempt_status', 'paid')
            ->assertJsonPath('data.gateway_status', 'settlement');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'paid',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'paid',
            'provider_transaction_id' => 'MIDTRANS-TRANSACTION-001',
        ]);
    }

    public function test_pending_gateway_status_keeps_payment_pending(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->andReturn((object) [
                'transaction_status' => 'pending',
                'transaction_id' => 'MIDTRANS-PENDING-001',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.attempt_status', 'pending');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);
    }

    public function test_cancelled_attempt_can_be_retried_without_cancelling_payment(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $firstAttempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($firstAttempt->provider_order_id)
            ->andReturn((object) [
                'transaction_status' => 'cancel',
                'transaction_id' => 'MIDTRANS-CANCELLED-001',
                'status_code' => '200',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.attempt_status', 'cancelled')
            ->assertJsonPath('data.gateway_status', 'cancel');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $firstAttempt->id,
            'status' => 'cancelled',
        ]);

        $retryGateway = Mockery::mock(MidtransService::class);
        $retryGateway->shouldReceive('createSnapTransaction')
            ->once()
            ->andReturn([
                'token' => 'sandbox-retry-token',
                'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v2/vtweb/sandbox-retry-token',
            ]);

        $this->instance(MidtransService::class, $retryGateway);

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.attempt.attempt_number', 2)
            ->assertJsonPath('data.attempt.status', 'pending')
            ->assertJsonPath('data.reused', false);

        $this->assertDatabaseCount('payment_attempts', 2);

        $this->assertDatabaseHas('payment_attempts', [
            'payment_id' => $payment->id,
            'attempt_number' => 2,
            'status' => 'pending',
            'snap_token' => 'sandbox-retry-token',
        ]);
    }

    public function test_pending_gateway_response_cannot_downgrade_cancelled_attempt(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'cancelled',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($attempt->provider_order_id)
            ->andReturn((object) [
                'transaction_status' => 'pending',
                'status_code' => '200',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.attempt_status', 'cancelled');

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'cancelled',
        ]);
    }

    public function test_capture_challenge_keeps_payment_pending(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($attempt->provider_order_id)
            ->andReturn((object) [
                'transaction_status' => 'capture',
                'fraud_status' => 'challenge',
                'status_code' => '200',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.attempt_status', 'pending')
            ->assertJsonPath('data.gateway_status', 'capture');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);
    }

    public function test_settlement_during_initialize_preserves_concurrent_refund(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
            'expires_at' => now()->subMinute(),
        ]);

        $refundedAt = now()->subMinute();

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($attempt->provider_order_id)
            ->andReturnUsing(function () use ($payment, $refundedAt) {
                Payment::query()
                    ->findOrFail($payment->id)
                    ->update([
                        'status' => 'refunded',
                        'refunded_at' => $refundedAt,
                        'metadata' => [
                            'checkout_source' => 'mobile',
                        ],
                    ]);

                return (object) [
                    'transaction_status' => 'settlement',
                    'transaction_id' => 'MIDTRANS-INITIALIZE-AFTER-REFUND',
                    'status_code' => '200',
                ];
            });

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertStatus(409)
            ->assertJsonPath('data.payment_status', 'refunded')
            ->assertJsonPath('data.attempt_status', 'paid')
            ->assertJsonPath('data.gateway_status', 'settlement')
            ->assertJsonPath('data.reconciliation_required', true);

        $freshPayment = $payment->fresh();

        $this->assertSame('refunded', $freshPayment->status);
        $this->assertTrue($refundedAt->getTimestamp() === $freshPayment->refunded_at->getTimestamp());
        $this->assertSame('mobile', $freshPayment->metadata['checkout_source']);
        $this->assertTrue(
            $freshPayment->metadata['reconciliation']['late_settlement_after_refund_detected']
        );

        $this->assertContains(
            'MIDTRANS-INITIALIZE-AFTER-REFUND',
            $freshPayment->metadata['reconciliation']['late_settlement_after_refund_transaction_ids']
        );

        $this->assertSame('paid', $attempt->fresh()->status);
        $this->assertDatabaseCount('payment_attempts', 1);
    }

    public function test_settlement_during_status_check_preserves_concurrent_refund(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $refundedAt = now()->subMinute();

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($attempt->provider_order_id)
            ->andReturnUsing(function () use ($payment, $refundedAt) {
                Payment::query()
                    ->findOrFail($payment->id)
                    ->update([
                        'status' => 'refunded',
                        'refunded_at' => $refundedAt,
                        'metadata' => [
                            'checkout_source' => 'mobile',
                        ],
                    ]);

                return (object) [
                    'transaction_status' => 'settlement',
                    'transaction_id' => 'MIDTRANS-STATUS-AFTER-REFUND',
                    'status_code' => '200',
                ];
            });

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'refunded')
            ->assertJsonPath('data.attempt_status', 'paid')
            ->assertJsonPath('data.gateway_status', 'settlement');

        $freshPayment = $payment->fresh();

        $this->assertSame('refunded', $freshPayment->status);
        $this->assertTrue($refundedAt->getTimestamp() === $freshPayment->refunded_at->getTimestamp());
        $this->assertSame('mobile', $freshPayment->metadata['checkout_source']);
        $this->assertTrue(
            $freshPayment->metadata['reconciliation']['late_settlement_after_refund_detected']
        );

        $this->assertContains(
            'MIDTRANS-STATUS-AFTER-REFUND',
            $freshPayment->metadata['reconciliation']['late_settlement_after_refund_transaction_ids']
        );

        $this->assertSame('paid', $attempt->fresh()->status);
    }

    public function test_late_expire_response_cannot_downgrade_paid_payment_during_initialize(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
            'expires_at' => now()->subMinute(),
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($attempt->provider_order_id)
            ->andReturnUsing(function () use ($payment) {
                Payment::query()
                    ->whereKey($payment->id)
                    ->update([
                        'status' => 'paid',
                        'paid_at' => now(),
                    ]);

                return (object) [
                    'transaction_status' => 'expire',
                    'status_code' => '200',
                ];
            });

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->postJson("/api/v1/payments/{$payment->id}/initialize")
            ->assertStatus(409);

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'paid',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseCount('payment_attempts', 1);
    }

    public function test_late_expire_from_old_attempt_does_not_change_new_attempt_payment(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $oldAttempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($oldAttempt->provider_order_id)
            ->andReturnUsing(function () use ($payment) {
                $payment->attempts()->create([
                    'attempt_number' => 2,
                    'provider' => 'midtrans',
                    'provider_order_id' => $payment->payment_number.'-A2',
                    'status' => 'pending',
                ]);

                return (object) [
                    'transaction_status' => 'expire',
                    'status_code' => '200',
                ];
            });

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.attempt_status', 'expired');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $oldAttempt->id,
            'status' => 'expired',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'payment_id' => $payment->id,
            'attempt_number' => 2,
            'status' => 'pending',
        ]);
    }

    public function test_late_settlement_from_old_attempt_still_marks_payment_as_paid(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $oldAttempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($oldAttempt->provider_order_id)
            ->andReturnUsing(function () use ($payment) {
                $payment->attempts()->create([
                    'attempt_number' => 2,
                    'provider' => 'midtrans',
                    'provider_order_id' => $payment->payment_number.'-A2',
                    'status' => 'pending',
                ]);

                return (object) [
                    'transaction_status' => 'settlement',
                    'transaction_id' => 'MIDTRANS-LATE-SETTLEMENT',
                    'status_code' => '200',
                ];
            });

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'paid')
            ->assertJsonPath('data.attempt_status', 'paid')
            ->assertJsonPath('data.gateway_status', 'settlement');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'paid',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $oldAttempt->id,
            'status' => 'paid',
            'provider_transaction_id' => 'MIDTRANS-LATE-SETTLEMENT',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'payment_id' => $payment->id,
            'attempt_number' => 2,
            'status' => 'pending',
        ]);
    }

    public function test_gateway_404_does_not_mark_payment_as_failed(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'pending');

        $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->andThrow(new RuntimeException('Transaction not found', 404));

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'pending')
            ->assertJsonPath('data.gateway_status', 'not_found');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);
    }

    public function test_non_paid_status_response_does_not_downgrade_cancelled_payment(): void
    {
        $customer = User::factory()->create();
        $payment = $this->createPayment($customer, 'midtrans', 'cancelled');

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        $midtrans = Mockery::mock(MidtransService::class);
        $midtrans->shouldReceive('getTransactionStatus')
            ->once()
            ->with($attempt->provider_order_id)
            ->andReturn((object) [
                'transaction_status' => 'pending',
                'status_code' => '201',
                'transaction_id' => 'MIDTRANS-CANCELLED-PAYMENT',
            ]);

        $this->instance(MidtransService::class, $midtrans);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/payments/{$payment->id}/status")
            ->assertOk()
            ->assertJsonPath('data.payment_status', 'cancelled')
            ->assertJsonPath('data.attempt_status', 'pending');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'cancelled',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'pending',
        ]);
    }
}
