<?php

namespace Tests\Feature\Api\V1;

use App\Models\Order;
use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class RestaurantOrderTest extends TestCase
{
    use RefreshDatabase;

    private function createRestaurantOwner(): User
    {
        return User::factory()->restaurant()->create();
    }

    private function createRestaurant(User $owner): Restaurant
    {
        return Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => 'active',
            'is_open' => true,
        ]);
    }

    private function createOrder(
        User $customer,
        Restaurant $restaurant,
        string $status = 'pending'
    ): Order {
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

    public function test_restaurant_owner_can_list_own_orders(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();

        $this->createOrder($customer, $restaurant);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/orders")
            ->assertOk()
            ->assertJsonCount(1, 'data.data');
    }

    public function test_restaurant_owner_can_view_order_detail(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();
        $order = $this->createOrder($customer, $restaurant);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}")
            ->assertOk()
            ->assertJsonPath('data.order.id', $order->id);
    }

    public function test_restaurant_owner_cannot_access_another_restaurants_orders(): void
    {
        $owner = $this->createRestaurantOwner();
        $otherOwner = $this->createRestaurantOwner();

        $restaurant = $this->createRestaurant($owner);
        $otherRestaurant = $this->createRestaurant($otherOwner);

        $customer = User::factory()->create();
        $order = $this->createOrder($customer, $otherRestaurant);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}")
            ->assertNotFound();
    }

    public function test_restaurant_owner_can_confirm_pending_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(User::factory()->create(), $restaurant);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/confirm")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'confirmed');

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'confirmed',
        ]);

        $this->assertNotNull($order->fresh()->confirmed_at);
    }

    public function test_restaurant_cannot_confirm_non_pending_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'confirmed'
        );

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/confirm")
            ->assertStatus(409);
    }

    public function test_restaurant_owner_can_reject_pending_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(User::factory()->create(), $restaurant);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/reject")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'rejected');
    }

    public function test_restaurant_cannot_reject_non_pending_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'preparing'
        );

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/reject")
            ->assertStatus(409);
    }

    public function test_restaurant_owner_can_start_preparing_confirmed_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'confirmed'
        );

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/preparing")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'preparing');
    }

    public function test_restaurant_cannot_start_preparing_pending_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(User::factory()->create(), $restaurant);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/preparing")
            ->assertStatus(409);
    }

    public function test_restaurant_owner_can_mark_preparing_order_as_ready(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'preparing'
        );

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/ready")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'ready_for_pickup');
    }

    public function test_restaurant_cannot_mark_unprepared_order_as_ready(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'confirmed'
        );

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/ready")
            ->assertStatus(409);
    }

    public function test_restaurant_owner_can_complete_ready_pickup_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'ready_for_pickup'
        );

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/pickup-complete")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'delivered');

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'delivered',
        ]);

        $this->assertNotNull($order->fresh()->completed_at);
    }

    public function test_restaurant_cannot_complete_non_pickup_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'ready_for_pickup'
        );

        $order->update([
            'delivery_method' => 'restaurant_delivery',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/pickup-complete")
            ->assertStatus(409);

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'ready_for_pickup',
        ]);
    }

    public function test_restaurant_cannot_complete_pickup_before_ready(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'preparing'
        );

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/pickup-complete")
            ->assertStatus(409);

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'preparing',
        ]);
    }

    public function test_customer_cannot_manage_restaurant_orders(): void
    {
        $customer = User::factory()->create();
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/orders")
            ->assertForbidden();
    }

    public function test_guest_cannot_manage_restaurant_orders(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);

        $this->getJson("/api/v1/restaurants/{$restaurant->id}/orders")
            ->assertUnauthorized();
    }

    public function test_inactive_restaurant_cannot_manage_orders(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $restaurant->update(['status' => 'suspended']);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/orders")
            ->assertStatus(409);
    }

    public function test_restaurant_cannot_confirm_unpaid_midtrans_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();
        $order = $this->createOrder($customer, $restaurant);

        $payment = Payment::create([
            'payment_number' => 'LPAY-'.Str::ulid(),
            'user_id' => $customer->id,
            'payment_method' => 'midtrans',
            'provider' => 'midtrans',
            'status' => 'unpaid',
            'amount' => 25000,
            'currency' => 'IDR',
        ]);

        $payment->orders()->attach($order->id);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/confirm")
            ->assertStatus(409)
            ->assertJsonPath(
                'message',
                'Pesanan hanya dapat diterima setelah pembayaran online terverifikasi.'
            );

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'pending',
        ]);
    }

    public function test_restaurant_can_confirm_paid_midtrans_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();
        $order = $this->createOrder($customer, $restaurant);

        $payment = Payment::create([
            'payment_number' => 'LPAY-'.Str::ulid(),
            'user_id' => $customer->id,
            'payment_method' => 'midtrans',
            'provider' => 'midtrans',
            'status' => 'paid',
            'amount' => 25000,
            'currency' => 'IDR',
        ]);

        $payment->orders()->attach($order->id);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/confirm")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'confirmed');

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'confirmed',
        ]);
    }

    public function test_restaurant_can_confirm_unpaid_cod_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();
        $order = $this->createOrder($customer, $restaurant);

        $payment = Payment::create([
            'payment_number' => 'LPAY-'.Str::ulid(),
            'user_id' => $customer->id,
            'payment_method' => 'cod',
            'provider' => null,
            'status' => 'unpaid',
            'amount' => 25000,
            'currency' => 'IDR',
        ]);

        $payment->orders()->attach($order->id);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/confirm")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'confirmed');
    }
}
