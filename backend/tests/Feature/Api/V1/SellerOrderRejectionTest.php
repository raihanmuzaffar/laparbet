<?php

namespace Tests\Feature\Api\V1;

use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class SellerOrderRejectionTest extends TestCase
{
    use RefreshDatabase;

    private function restaurant(User $owner): Restaurant
    {
        return Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => 'active',
        ]);
    }

    private function pendingOrder(Restaurant $restaurant): \App\Models\Order
    {
        return $restaurant->orders()->create([
            'order_number' => 'LB-'.Str::ulid(),
            'user_id' => User::factory()->create()->id,
            'status' => 'pending',
            'delivery_method' => 'pickup',
            'subtotal' => 25000,
            'delivery_fee' => 0,
            'service_fee' => 0,
            'discount' => 0,
            'total' => 25000,
        ]);
    }

    public function test_owner_can_reject_order_with_reason(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $order = $this->pendingOrder($restaurant);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/reject", [
                'reason' => 'Bahan habis',
            ])
            ->assertOk()
            ->assertJsonPath('data.order.status', 'rejected')
            ->assertJsonPath('data.order.rejection_reason', 'Bahan habis');

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'rejected',
            'rejection_reason' => 'Bahan habis',
        ]);
    }

    public function test_rejection_reason_is_optional_but_limited(): void
    {
        $owner = User::factory()->restaurant()->create();
        $restaurant = $this->restaurant($owner);
        $order = $this->pendingOrder($restaurant);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/reject", [
                'reason' => str_repeat('a', 501),
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('reason');

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/reject")
            ->assertOk()
            ->assertJsonPath('data.order.rejection_reason', null);
    }
}
