<?php

namespace Tests\Feature\Api\V1;

use App\Models\Order;
use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Database\Events\QueryExecuted;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Tests\TestCase;

class SellerEarningsTest extends TestCase
{
    use RefreshDatabase;

    private function restaurant(User $owner, string $status = 'active'): Restaurant
    {
        return Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => $status,
        ]);
    }

    private function order(
        Restaurant $restaurant,
        int $subtotal,
        string $status = 'delivered',
        int $deliveryFee = 0,
    ): Order {
        return $restaurant->orders()->create([
            'order_number' => 'LB-'.Str::ulid(),
            'user_id' => User::factory()->create()->id,
            'status' => $status,
            'delivery_method' => 'pickup',
            'subtotal' => $subtotal,
            'delivery_fee' => $deliveryFee,
            'service_fee' => 0,
            'discount' => 0,
            'total' => $subtotal + $deliveryFee,
            'completed_at' => $status === 'delivered' ? now() : null,
        ]);
    }

    private function payment(
        Order $order,
        string $method = 'midtrans',
        string $status = 'paid',
        ?int $amount = null,
    ): Payment {
        $payment = Payment::create([
            'payment_number' => 'LPAY-'.Str::ulid(),
            'user_id' => $order->user_id,
            'payment_method' => $method,
            'provider' => $method === 'midtrans' ? 'midtrans' : null,
            'status' => $status,
            'amount' => $amount ?? $order->total,
            'currency' => 'IDR',
        ]);

        $payment->orders()->attach($order->id);

        return $payment;
    }

    private function deliveredOrder(
        Restaurant $restaurant,
        int $subtotal,
        string $method = 'midtrans',
        string $paymentStatus = 'paid',
        int $deliveryFee = 0,
    ): Order {
        $order = $this->order($restaurant, $subtotal, 'delivered', $deliveryFee);
        $this->payment($order, $method, $paymentStatus);

        return $order;
    }

    public function test_eligible_balance_only_counts_midtrans_paid_delivered_orders(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);

        $this->deliveredOrder($restaurant, 100000, 'midtrans', 'paid', 10000);
        $this->deliveredOrder($restaurant, 50000, 'cod', 'unpaid');
        $this->deliveredOrder($restaurant, 30000, 'midtrans', 'unpaid');
        $this->deliveredOrder($restaurant, 20000, 'midtrans', 'pending');

        $notDelivered = $this->order($restaurant, 20000, 'on_the_way');
        $this->payment($notDelivered, 'midtrans', 'paid');

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.eligible_midtrans_gross', 100000)
            ->assertJsonPath('data.cod_gross', 50000)
            ->assertJsonPath('data.gross', 200000)
            ->assertJsonPath('data.available_balance', 100000)
            ->assertJsonPath('data.minimum_payout', 50000)
            ->assertJsonPath('data.balance_review_required', false)
            ->assertJsonPath('data.balance_deficit', 0);
    }

    public function test_cod_revenue_is_separate_and_not_withdrawable(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);

        $this->deliveredOrder($restaurant, 50000, 'cod', 'unpaid');

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.eligible_midtrans_gross', 0)
            ->assertJsonPath('data.cod_gross', 50000)
            ->assertJsonPath('data.available_balance', 0);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'cod-withdrawal-001',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('amount');

        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_payout_statuses_reduce_available_balance_except_rejected(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 200000);

        foreach ([
            'pending' => 20000,
            'processing' => 10000,
            'paid' => 15000,
            'rejected' => 5000,
        ] as $status => $amount) {
            $restaurant->payouts()->create([
                'amount' => $amount,
                'status' => $status,
                'requested_at' => now(),
            ]);
        }

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.eligible_midtrans_gross', 200000)
            ->assertJsonPath('data.pending_withdrawn', 20000)
            ->assertJsonPath('data.processing_withdrawn', 10000)
            ->assertJsonPath('data.paid_withdrawn', 15000)
            ->assertJsonPath('data.rejected_withdrawn', 5000)
            ->assertJsonPath('data.withdrawn', 45000)
            ->assertJsonPath('data.available_balance', 155000);
    }

    public function test_rejected_payout_restores_available_capacity(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $restaurant->payouts()->create([
            'amount' => 30000,
            'status' => 'rejected',
            'requested_at' => now(),
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.available_balance', 100000)
            ->assertJsonPath('data.rejected_withdrawn', 30000);
    }

    public function test_multi_order_payment_does_not_double_count_and_is_attributed_per_restaurant(): void
    {
        $owner = User::factory()->restaurant()->create();
        $first = $this->restaurant($owner);
        $second = $this->restaurant($owner);

        $firstOrder = $this->order($first, 60000);
        $secondOrder = $this->order($second, 40000);

        $payment = Payment::create([
            'payment_number' => 'LPAY-'.Str::ulid(),
            'user_id' => $firstOrder->user_id,
            'payment_method' => 'midtrans',
            'provider' => 'midtrans',
            'status' => 'paid',
            'amount' => 100000,
            'currency' => 'IDR',
        ]);

        $payment->orders()->attach([$firstOrder->id, $secondOrder->id]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$first->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.eligible_midtrans_gross', 60000)
            ->assertJsonPath('data.available_balance', 60000);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$second->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.eligible_midtrans_gross', 40000)
            ->assertJsonPath('data.available_balance', 40000);
    }

    public function test_summary_and_withdraw_use_the_same_available_balance(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $restaurant->payouts()->create([
            'amount' => 20000,
            'status' => 'pending',
            'requested_at' => now(),
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.available_balance', 80000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 80000,
                'idempotency_key' => 'summary-withdraw-001',
            ])
            ->assertCreated();

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.available_balance', 0);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'summary-withdraw-002',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('amount');
    }

    public function test_legacy_payout_over_eligible_marks_balance_review_required(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 50000);

        $restaurant->payouts()->create([
            'amount' => 80000,
            'status' => 'pending',
            'requested_at' => now(),
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.available_balance', 0)
            ->assertJsonPath('data.balance_review_required', true)
            ->assertJsonPath('data.balance_deficit', 30000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'suspended-withdraw-001',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('amount');

        $this->assertDatabaseCount('payouts', 1);
    }

    public function test_minimum_payout_is_50000(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 49999,
                'idempotency_key' => 'minimum-check-001',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('amount');

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'minimum-check-002',
            ])
            ->assertCreated()
            ->assertJsonPath('data.payout.status', 'pending');
    }

    public function test_withdrawal_cannot_exceed_available_balance(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 50000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 60000,
                'idempotency_key' => 'balance-exceed-001',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('amount');

        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_non_active_restaurant_cannot_withdraw(): void
    {
        foreach (['suspended', 'pending', 'rejected'] as $status) {
            $owner = User::factory()->restaurant()->create();
            $restaurant = $this->restaurant($owner, $status);
            $this->deliveredOrder($restaurant, 100000);

            $this->actingAs($owner, 'sanctum')
                ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                    'amount' => 50000,
                    'idempotency_key' => 'inactive-'.str_replace('_', '-', $status).'-001',
                ])
                ->assertStatus(409);
        }

        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_non_owner_cannot_withdraw(): void
    {
        $otherOwner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant(User::factory()->restaurant()->create());
        $this->deliveredOrder($restaurant, 100000);

        $this->actingAs($otherOwner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'other-owner-001',
            ])
            ->assertNotFound();

        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_invalid_amounts_are_rejected(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        foreach ([-1, 0, 50000.5, 'abc', 200000] as $amount) {
            $this->actingAs($owner, 'sanctum')
                ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                    'amount' => $amount,
                    'idempotency_key' => 'invalid-amount-'.substr(sha1((string) $amount), 0, 12),
                ])
                ->assertUnprocessable()
                ->assertJsonValidationErrors('amount');
        }

        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_owner_cannot_access_another_restaurants_earnings(): void
    {
        $owner = User::factory()->restaurant()->create();
        $otherRestaurant = $this->restaurant(User::factory()->restaurant()->create());

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$otherRestaurant->id}/earnings")
            ->assertNotFound();
    }

    public function test_customer_cannot_access_seller_earnings(): void
    {
        $customer = User::factory()->create();
        $restaurant = $this->restaurant(User::factory()->restaurant()->create());

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertForbidden();
    }

    // ===== IDEMPOTENCY TESTS =====

    public function test_first_withdrawal_request_returns_201(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-001',
            ]);

        $response->assertCreated();
        $response->assertJsonPath('data.idempotent_replay', false);
        $this->assertDatabaseCount('payouts', 1);
    }

    public function test_payout_stores_idempotency_key(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-store-001',
            ]);

        $response->assertCreated();
        $payout = $restaurant->payouts()->first();
        $this->assertEquals('test-key-store-001', $payout->idempotency_key);
    }

    public function test_retry_same_key_and_amount_returns_200(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $firstResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-retry-001',
            ]);

        $firstResponse->assertCreated();
        $firstPayoutId = $firstResponse->json('data.payout.id');

        $secondResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-retry-001',
            ]);

        $secondResponse->assertOk();
        $secondResponse->assertJsonPath('data.idempotent_replay', true);
        $this->assertEquals($firstPayoutId, $secondResponse->json('data.payout.id'));
    }

    public function test_retry_does_not_create_duplicate_payout(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-dup-001',
            ]);

        $this->assertDatabaseCount('payouts', 1);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-dup-001',
            ]);

        $this->assertDatabaseCount('payouts', 1);
    }

    public function test_same_key_different_amount_returns_409(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 200000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-conflict-001',
            ])->assertCreated();

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 80000,
                'idempotency_key' => 'test-key-conflict-001',
            ]);

        $response->assertStatus(409);
        $this->assertDatabaseCount('payouts', 1);
    }

    public function test_same_key_with_invalid_different_amount_returns_409_before_amount_validation(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'same-key-invalid-amount-001',
            ])
            ->assertCreated();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 49999,
                'idempotency_key' => 'same-key-invalid-amount-001',
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('payouts', 1);
    }

    public function test_new_key_with_invalid_amount_returns_422(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 49999,
                'idempotency_key' => 'new-key-invalid-amount-001',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('amount');

        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_matching_postgres_unique_violation_replays_after_transaction_rollback(): void
    {
        if (DB::connection()->getDriverName() !== 'pgsql') {
            $this->markTestSkipped('Requires PostgreSQL transaction semantics.');
        }

        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);
        $key = 'test-key-unique-race-001';

        config(['database.connections.payout_race' => config('database.connections.'.config('database.default'))]);
        DB::purge('payout_race');
        $competitor = DB::connection('payout_race');
        $competitorId = null;
        $competitorInserted = false;

        DB::listen(function (QueryExecuted $query) use (
            $competitor,
            $restaurant,
            $key,
            &$competitorId,
            &$competitorInserted,
        ): void {
            if ($competitorInserted || ! str_contains($query->sql, 'idempotency_key')) {
                return;
            }

            $competitorInserted = true;
            $competitor->unprepared('SET session_replication_role = replica');

            try {
                $competitorId = $competitor->table('payouts')->insertGetId([
                    'restaurant_id' => $restaurant->id,
                    'idempotency_key' => $key,
                    'amount' => 50000,
                    'status' => 'pending',
                    'requested_at' => now(),
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            } finally {
                $competitor->unprepared('SET session_replication_role = origin');
            }
        });

        try {
            $response = $this->actingAs($owner, 'sanctum')
                ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                    'amount' => 50000,
                    'idempotency_key' => $key,
                ]);

            $response->assertOk()
                ->assertJsonPath('data.idempotent_replay', true);
            $this->assertTrue($competitorInserted, 'The competing insert did not run after the idempotency lookup.');
            $this->assertSame($competitorId, $response->json('data.payout.id'));
            $this->assertDatabaseCount('payouts', 1);
        } finally {
            $competitor->table('payouts')->where('restaurant_id', $restaurant->id)->where('idempotency_key', $key)->delete();
            DB::purge('payout_race');
}
}

    public function test_different_keys_create_new_operations(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 200000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-new-001',
            ])->assertCreated();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-new-002',
            ])->assertCreated();

        $this->assertDatabaseCount('payouts', 2);
    }

    public function test_missing_idempotency_key_returns_422(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
            ]);

        $response->assertUnprocessable();
        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_key_too_short_returns_422(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'short', // 5 chars, needs 8+
            ]);

        $response->assertUnprocessable();
        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_key_too_long_returns_422(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $longKey = str_repeat('a', 129);
        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => $longKey,
            ]);

        $response->assertUnprocessable();
        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_key_with_invalid_characters_returns_422(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        foreach (['test@key#001', 'test key 001', 'test!key-001'] as $invalidKey) {
            $response = $this->actingAs($owner, 'sanctum')
                ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                    'amount' => 50000,
                    'idempotency_key' => $invalidKey,
                ]);

            $response->assertUnprocessable();
        }

        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_header_and_body_different_returns_422(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson(
                "/api/v1/restaurants/{$restaurant->id}/payouts",
                ['amount' => 50000, 'idempotency_key' => 'body-key-001'],
                ['Idempotency-Key' => 'header-key-001']
            );

        $response->assertUnprocessable();
        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_same_key_on_different_restaurants_do_not_conflict(): void
    {
        $owner1 = User::factory()->restaurant()->create();
        $owner2 = User::factory()->restaurant()->create();
        $restaurant1 = $this->restaurant($owner1);
        $restaurant2 = $this->restaurant($owner2);

        $this->deliveredOrder($restaurant1, 100000);
        $this->deliveredOrder($restaurant2, 100000);

        $response1 = $this->actingAs($owner1, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant1->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'shared-key-001',
            ]);

        $response2 = $this->actingAs($owner2, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant2->id}/payouts", [
                'amount' => 60000,
                'idempotency_key' => 'shared-key-001',
            ]);

        $response1->assertCreated();
        $response2->assertCreated();
        $this->assertDatabaseCount('payouts', 2);
        $this->assertNotEquals(
            $response1->json('data.payout.id'),
            $response2->json('data.payout.id')
        );
    }

    public function test_old_payout_with_null_key_still_valid(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);

        // Simulasi payout lama dengan key NULL
        $oldPayout = $restaurant->payouts()->create([
            'amount' => 25000,
            'status' => 'pending',
            'requested_at' => now(),
            'idempotency_key' => null,
        ]);

        $this->assertDatabaseCount('payouts', 1);
        $this->assertNull($oldPayout->idempotency_key);

        // Payout baru dengan key harus bisa dibuat
        $this->deliveredOrder($restaurant, 100000);

        $newResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'new-key-after-old-001',
            ]);

        $newResponse->assertCreated();
        $this->assertDatabaseCount('payouts', 2);
    }

    public function test_retry_after_restaurant_suspended_still_returns_old_payout(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $firstResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-suspend-001',
            ]);

        $firstResponse->assertCreated();
        $payoutId = $firstResponse->json('data.payout.id');

        // Suspend restoran
        $restaurant->update(['status' => 'suspended']);

        // Retry dengan key yang sama tetap harus mengembalikan payout lama
        $retryResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-suspend-001',
            ]);

        $retryResponse->assertOk();
        $retryResponse->assertJsonPath('data.idempotent_replay', true);
        $this->assertEquals($payoutId, $retryResponse->json('data.payout.id'));
    }

    public function test_new_request_on_suspended_restaurant_still_rejected(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner, 'suspended');
        $this->deliveredOrder($restaurant, 100000);

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-new-suspended-001',
            ]);

        $response->assertStatus(409);
        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_insufficient_balance_returns_422(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 50000);

        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 60000,
                'idempotency_key' => 'test-key-insufficient-001',
            ]);

        $response->assertUnprocessable();
        $this->assertDatabaseCount('payouts', 0);
    }

    public function test_pending_payout_reduces_available_balance(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-balance-001',
            ])->assertCreated();

        // Second withdrawal should only have 50000 available
        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-balance-002',
            ]);

        $response->assertCreated();
        $this->assertDatabaseCount('payouts', 2);

        // Third withdrawal should fail (no balance left)
        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 1000,
                'idempotency_key' => 'test-key-balance-003',
            ]);

        $response->assertUnprocessable();
        $this->assertDatabaseCount('payouts', 2);
    }

    public function test_rejected_payout_does_not_reduce_balance(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        // Create a payout and immediately mark it as rejected
        $payout = $restaurant->payouts()->create([
            'amount' => 50000,
            'status' => 'rejected',
            'requested_at' => now(),
        ]);

        // Available balance should still be 100000 (rejected doesn't reduce)
        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 100000,
                'idempotency_key' => 'test-key-rejected-001',
            ]);

        $response->assertCreated();
        $this->assertDatabaseCount('payouts', 2);
    }

    public function test_header_idempotency_key_takes_precedence(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        // Send with header only - should work
        $response = $this->actingAs($owner, 'sanctum')
            ->postJson(
                "/api/v1/restaurants/{$restaurant->id}/payouts",
                ['amount' => 50000],
                ['Idempotency-Key' => 'header-key-only-001']
            );

        $response->assertCreated();
        $payout = $restaurant->payouts()->first();
        $this->assertEquals('header-key-only-001', $payout->idempotency_key);
    }

    public function test_body_idempotency_key_used_when_header_missing(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        // Send with body only - should work
        $response = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'body-key-only-001',
            ]);

        $response->assertCreated();
        $payout = $restaurant->payouts()->first();
        $this->assertEquals('body-key-only-001', $payout->idempotency_key);
    }

    public function test_authorization_still_checked(): void
    {
        $owner = User::factory()->restaurant()->create();
        $otherOwner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $this->deliveredOrder($restaurant, 100000);

        $response = $this->actingAs($otherOwner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/payouts", [
                'amount' => 50000,
                'idempotency_key' => 'test-key-auth-001',
            ]);

        $response->assertNotFound();
        $this->assertDatabaseCount('payouts', 0);
    }
}
