<?php

namespace Tests\Feature\Api\V1;

use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class CustomerOrderTest extends TestCase
{
    use RefreshDatabase;

    private function createOrder(
        User $customer,
        ?Restaurant $restaurant = null,
        string $status = 'pending'
    ): Order {
        $restaurant ??= Restaurant::factory()->create();

        return $customer->orders()->create([
            'order_number' => 'LB-'.Str::ulid(),
            'restaurant_id' => $restaurant->id,
            'status' => $status,
            'delivery_method' => 'pickup',
            'subtotal' => 25000,
            'delivery_fee' => 0,
            'service_fee' => 0,
            'discount' => 0,
            'total' => 25000,
        ]);
    }

    public function test_customer_can_list_own_orders(): void
    {
        $customer = User::factory()->create();
        $this->createOrder($customer);
        $this->createOrder(User::factory()->create());

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/orders')
            ->assertOk()
            ->assertJsonCount(1, 'data.data');
    }

    public function test_customer_can_view_own_order_detail(): void
    {
        $customer = User::factory()->create();
        $order = $this->createOrder($customer);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/orders/{$order->id}")
            ->assertOk()
            ->assertJsonPath('data.order.id', $order->id)
            ->assertJsonPath('data.order.status', 'pending')
            ->assertJsonStructure([
                'data' => [
                    'order' => [
                        'restaurant',
                        'items',
                    ],
                ],
            ]);
    }

    public function test_customer_cannot_view_another_customers_order(): void
    {
        $customer = User::factory()->create();
        $otherCustomer = User::factory()->create();
        $order = $this->createOrder($otherCustomer);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/orders/{$order->id}")
            ->assertNotFound();
    }

    public function test_customer_order_list_only_contains_own_orders(): void
    {
        $customer = User::factory()->create();
        $otherCustomer = User::factory()->create();

        $ownOrder = $this->createOrder($customer);
        $this->createOrder($otherCustomer);

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/orders')
            ->assertOk()
            ->assertJsonFragment([
                'id' => $ownOrder->id,
            ])
            ->assertJsonMissing([
                'order_number' => $otherCustomer->orders()->first()->order_number,
            ]);
    }

    public function test_guest_cannot_access_customer_orders(): void
    {
        $this->getJson('/api/v1/orders')
            ->assertUnauthorized();
    }

    public function test_non_customer_cannot_access_customer_orders(): void
    {
        $user = User::factory()->courier()->create();
        $user->removeRole('customer');

        $this->actingAs($user, 'sanctum')
            ->getJson('/api/v1/orders')
            ->assertForbidden();
    }
}
