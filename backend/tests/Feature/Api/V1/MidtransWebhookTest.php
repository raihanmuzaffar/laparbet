<?php

namespace Tests\Feature\Api\V1;

use App\Models\PaymentAttempt;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MidtransWebhookTest extends TestCase
{
    use RefreshDatabase;

    private const SERVER_KEY = 'webhook-test-server-key';

    protected function setUp(): void
    {
        parent::setUp();

        config([
            'services.midtrans.server_key' => self::SERVER_KEY,
        ]);
    }

    private function createPayment(): array
    {
        $customer = User::factory()->create();

        $payment = $customer->payments()->create([
            'payment_number' => 'LPAY-'.fake()->unique()->numerify('########'),
            'payment_method' => 'midtrans',
            'provider' => 'midtrans',
            'status' => 'pending',
            'amount' => 25000,
            'currency' => 'IDR',
        ]);

        $attempt = $payment->attempts()->create([
            'attempt_number' => 1,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A1',
            'status' => 'pending',
        ]);

        return [$payment, $attempt];
    }

    private function notification(
        PaymentAttempt $attempt,
        string $status = 'settlement',
        string $amount = '25000.00',
        array $extra = []
    ): array {
        $payload = array_merge([
            'order_id' => $attempt->provider_order_id,
            'status_code' => '200',
            'gross_amount' => $amount,
            'transaction_status' => $status,
            'transaction_id' => 'MIDTRANS-'.fake()->unique()->numerify('########'),
        ], $extra);

        $payload['signature_key'] = hash(
            'sha512',
            $payload['order_id']
                .$payload['status_code']
                .$payload['gross_amount']
                .self::SERVER_KEY
        );

        return $payload;
    }

    public function test_valid_settlement_webhook_marks_payment_and_attempt_as_paid(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt)
        )
            ->assertOk()
            ->assertJsonPath('message', 'Notifikasi pembayaran berhasil diproses.');

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'paid',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'paid',
            'provider_transaction_id' => 'MIDTRANS-'.substr(
                (string) $attempt->fresh()->gateway_response['transaction_id'],
                9
            ),
        ]);

        $this->assertNotNull($payment->fresh()->paid_at);
        $this->assertNotNull($attempt->fresh()->paid_at);
    }

    public function test_webhook_does_not_require_customer_authentication(): void
    {
        [, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt)
        )->assertOk();
    }

    public function test_invalid_signature_is_rejected_without_changing_payment(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $payload = $this->notification($attempt);
        $payload['signature_key'] = str_repeat('a', 128);

        $this->postJson('/api/v1/webhooks/midtrans', $payload)
            ->assertUnauthorized();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'pending',
        ]);
    }

    public function test_amount_mismatch_is_rejected(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'settlement', '25001.00')
        )->assertStatus(422);

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);
    }

    public function test_pending_notification_keeps_payment_pending(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'pending')
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'pending',
        ]);
    }

    public function test_capture_with_accept_fraud_status_marks_payment_as_paid(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'capture', '25000.00', [
                'fraud_status' => 'accept',
            ])
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'paid',
        ]);
    }

    public function test_capture_with_challenge_does_not_mark_payment_as_paid(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'capture', '25000.00', [
                'fraud_status' => 'challenge',
            ])
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);
    }

    public function test_cancelled_attempt_keeps_payment_retryable(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'cancel')
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'cancelled',
        ]);
    }

    public function test_deny_marks_latest_attempt_and_payment_as_failed(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'deny')
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'failed',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'failed',
        ]);
    }

    public function test_expire_marks_latest_attempt_and_payment_as_expired(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'expire')
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'expired',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'expired',
        ]);
    }

    public function test_late_failure_from_old_attempt_does_not_change_payment_status(): void
    {
        [$payment, $oldAttempt] = $this->createPayment();

        $newAttempt = $payment->attempts()->create([
            'attempt_number' => 2,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A2',
            'status' => 'pending',
        ]);

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($oldAttempt, 'expire')
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'pending',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $oldAttempt->id,
            'status' => 'expired',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $newAttempt->id,
            'status' => 'pending',
        ]);
    }

    public function test_late_settlement_from_old_attempt_still_marks_payment_as_paid(): void
    {
        [$payment, $oldAttempt] = $this->createPayment();

        $newAttempt = $payment->attempts()->create([
            'attempt_number' => 2,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A2',
            'status' => 'pending',
        ]);

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($oldAttempt, 'settlement')
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'paid',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $oldAttempt->id,
            'status' => 'paid',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $newAttempt->id,
            'status' => 'pending',
        ]);
    }

    public function test_stale_pending_notification_cannot_downgrade_paid_payment(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'settlement')
        )->assertOk();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'pending')
        )->assertOk();

        $this->assertDatabaseHas('payments', [
            'id' => $payment->id,
            'status' => 'paid',
        ]);

        $this->assertDatabaseHas('payment_attempts', [
            'id' => $attempt->id,
            'status' => 'paid',
        ]);
    }

    public function test_two_successful_attempts_are_flagged_for_manual_reconciliation(): void
    {
        [$payment, $firstAttempt] = $this->createPayment();

        $payment->update([
            'metadata' => ['checkout_source' => 'mobile'],
        ]);

        $secondAttempt = $payment->attempts()->create([
            'attempt_number' => 2,
            'provider' => 'midtrans',
            'provider_order_id' => $payment->payment_number.'-A2',
            'status' => 'pending',
        ]);

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($firstAttempt, 'settlement', '25000.00', [
                'transaction_id' => 'MIDTRANS-FIRST-SETTLEMENT',
            ])
        )->assertOk();

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($secondAttempt, 'settlement', '25000.00', [
                'transaction_id' => 'MIDTRANS-SECOND-SETTLEMENT',
            ])
        )->assertOk();

        $freshPayment = $payment->fresh();

        $this->assertSame('paid', $freshPayment->status);
        $this->assertSame('mobile', $freshPayment->metadata['checkout_source']);
        $this->assertTrue($freshPayment->metadata['reconciliation']['duplicate_settlement_detected']);

        $this->assertEqualsCanonicalizing(
            [$firstAttempt->id, $secondAttempt->id],
            $freshPayment->metadata['reconciliation']['duplicate_settlement_attempt_ids'],
        );

        $this->assertEqualsCanonicalizing(
            ['MIDTRANS-FIRST-SETTLEMENT', 'MIDTRANS-SECOND-SETTLEMENT'],
            $freshPayment->metadata['reconciliation']['duplicate_settlement_transaction_ids'],
        );

        $this->assertSame('paid', $firstAttempt->fresh()->status);
        $this->assertSame('paid', $secondAttempt->fresh()->status);
    }

    public function test_late_settlement_after_refund_preserves_refund_and_flags_reconciliation(): void
    {
        [$payment, $attempt] = $this->createPayment();

        $refundedAt = now()->subMinute();

        $payment->update([
            'status' => 'refunded',
            'refunded_at' => $refundedAt,
            'metadata' => [
                'checkout_source' => 'mobile',
            ],
        ]);

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt, 'settlement', '25000.00', [
                'transaction_id' => 'MIDTRANS-LATE-AFTER-REFUND',
            ])
        )->assertOk();

        $freshPayment = $payment->fresh();
        $freshAttempt = $attempt->fresh();

        $this->assertSame('refunded', $freshPayment->status);
        $this->assertNotNull($freshPayment->refunded_at);
        $this->assertTrue(
            $refundedAt->getTimestamp() === $freshPayment->refunded_at->getTimestamp()
        );

        $this->assertSame('mobile', $freshPayment->metadata['checkout_source']);

        $reconciliation = $freshPayment->metadata['reconciliation'];

        $this->assertTrue($reconciliation['late_settlement_after_refund_detected']);
        $this->assertNotEmpty($reconciliation['late_settlement_after_refund_detected_at']);

        $this->assertContains(
            $attempt->id,
            $reconciliation['late_settlement_after_refund_attempt_ids']
        );

        $this->assertContains(
            'MIDTRANS-LATE-AFTER-REFUND',
            $reconciliation['late_settlement_after_refund_transaction_ids']
        );

        $this->assertSame('paid', $freshAttempt->status);
        $this->assertSame(
            'MIDTRANS-LATE-AFTER-REFUND',
            $freshAttempt->provider_transaction_id
        );
    }

    public function test_unknown_attempt_is_not_processed(): void
    {
        $payload = [
            'order_id' => 'UNKNOWN-ORDER',
            'status_code' => '200',
            'gross_amount' => '25000.00',
            'transaction_status' => 'settlement',
        ];

        $payload['signature_key'] = hash(
            'sha512',
            $payload['order_id']
                .$payload['status_code']
                .$payload['gross_amount']
                .self::SERVER_KEY
        );

        $this->postJson('/api/v1/webhooks/midtrans', $payload)
            ->assertNotFound();
    }

    public function test_webhook_requires_all_signature_fields(): void
    {
        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => 'LPAY-TEST-A1',
        ])->assertStatus(422);
    }

    public function test_webhook_rejects_unconfigured_server_key(): void
    {
        [, $attempt] = $this->createPayment();

        config(['services.midtrans.server_key' => null]);

        $this->postJson(
            '/api/v1/webhooks/midtrans',
            $this->notification($attempt)
        )->assertStatus(503);
    }
}
