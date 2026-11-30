<?php

namespace Tests\Feature\Api\V1;

use App\Models\MenuCategory;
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

    public function test_restaurant_owner_can_filter_orders_by_status_and_per_page(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();

        $this->createOrder($customer, $restaurant, 'pending');
        $this->createOrder($customer, $restaurant, 'confirmed');

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/orders?status=pending&per_page=10")
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.status', 'pending')
            ->assertJsonPath('data.per_page', 10);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/orders?status=invalid_status")
            ->assertUnprocessable()
            ->assertJsonValidationErrors('status');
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

    public function test_rejecting_order_restores_limited_menu_stock(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(User::factory()->create(), $restaurant);

        $category = MenuCategory::create([
            'name' => 'Makanan',
            'slug' => 'makanan',
            'is_active' => true,
        ]);

        $menu = $restaurant->menuItems()->create([
            'menu_category_id' => $category->id,
            'name' => 'Nasi Goreng',
            'price' => 25000,
            'is_available' => true,
            'stock' => 3,
        ]);

        $order->items()->create([
            'menu_item_id' => $menu->id,
            'menu_name' => $menu->name,
            'unit_price' => $menu->price,
            'quantity' => 2,
            'subtotal' => 50000,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/reject")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'rejected');

        $this->assertSame(5, $menu->fresh()->stock);

        // Penolakan kedua tidak boleh menambah stok lagi.
        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/reject")
            ->assertStatus(409);

        $this->assertSame(5, $menu->fresh()->stock);
    }

    public function test_restaurant_owner_can_start_and_complete_restaurant_delivery_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'ready_for_pickup'
        );
        $order->update(['delivery_method' => 'restaurant_delivery']);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/start-delivery")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'on_the_way');

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'on_the_way',
        ]);
        $this->assertNull($order->fresh()->completed_at);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/delivery-complete")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'delivered');

        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'delivered',
        ]);
        $this->assertNotNull($order->fresh()->completed_at);
    }

    public function test_restaurant_delivery_rejects_invalid_statuses(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();

        $preparingOrder = $this->createOrder($customer, $restaurant, 'preparing');
        $preparingOrder->update(['delivery_method' => 'restaurant_delivery']);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$preparingOrder->id}/start-delivery")
            ->assertStatus(409);

        $readyOrder = $this->createOrder($customer, $restaurant, 'ready_for_pickup');
        $readyOrder->update(['delivery_method' => 'restaurant_delivery']);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$readyOrder->id}/delivery-complete")
            ->assertStatus(409);

        $this->assertDatabaseHas('orders', [
            'id' => $readyOrder->id,
            'status' => 'ready_for_pickup',
        ]);
    }

    public function test_restaurant_delivery_actions_reject_wrong_delivery_methods(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $customer = User::factory()->create();

        foreach (['pickup', 'platform_courier'] as $method) {
            $readyOrder = $this->createOrder($customer, $restaurant, 'ready_for_pickup');
            $readyOrder->update(['delivery_method' => $method]);

            $this->actingAs($owner, 'sanctum')
                ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$readyOrder->id}/start-delivery")
                ->assertStatus(409);

            $onTheWayOrder = $this->createOrder($customer, $restaurant, 'on_the_way');
            $onTheWayOrder->update(['delivery_method' => $method]);

            $this->actingAs($owner, 'sanctum')
                ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$onTheWayOrder->id}/delivery-complete")
                ->assertStatus(409);
        }
    }

    public function test_non_owner_cannot_manage_restaurant_delivery_order(): void
    {
        $owner = $this->createRestaurantOwner();
        $otherOwner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $otherRestaurant = $this->createRestaurant($otherOwner);

        $order = $this->createOrder(
            User::factory()->create(),
            $otherRestaurant,
            'ready_for_pickup'
        );
        $order->update(['delivery_method' => 'restaurant_delivery']);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/start-delivery")
            ->assertNotFound();

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$otherRestaurant->id}/orders/{$order->id}/start-delivery")
            ->assertNotFound();

        $order->update(['status' => 'on_the_way']);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$otherRestaurant->id}/orders/{$order->id}/delivery-complete")
            ->assertNotFound();
    }

    public function test_repeated_restaurant_delivery_requests_are_rejected_without_double_earnings(): void
    {
        $owner = $this->createRestaurantOwner();
        $restaurant = $this->createRestaurant($owner);
        $order = $this->createOrder(
            User::factory()->create(),
            $restaurant,
            'ready_for_pickup'
        );
        $order->update(['delivery_method' => 'restaurant_delivery']);

        $payment = Payment::create([
            'payment_number' => 'LPAY-'.Str::ulid(),
            'user_id' => $order->user_id,
            'payment_method' => 'midtrans',
            'provider' => 'midtrans',
            'status' => 'paid',
            'amount' => $order->total,
            'currency' => 'IDR',
        ]);
        $payment->orders()->attach($order->id);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/start-delivery")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'on_the_way');

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/start-delivery")
            ->assertStatus(409);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/delivery-complete")
            ->assertOk()
            ->assertJsonPath('data.order.status', 'delivered');

        $completedAt = $order->fresh()->completed_at;

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/delivery-complete")
            ->assertStatus(409);

        $this->assertEquals($completedAt, $order->fresh()->completed_at);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/earnings")
            ->assertOk()
            ->assertJsonPath('data.gross', 25000)
            ->assertJsonPath('data.available_balance', 25000)
            ->assertJsonPath('data.completed_orders', 1);
    }
}
