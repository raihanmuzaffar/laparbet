<?php

namespace Tests\Feature\Api\V1;

use App\Models\Cart;
use App\Models\MenuCategory;
use App\Models\MenuItem;
use App\Models\MenuCustomizationGroup;
use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CheckoutTest extends TestCase
{
    use RefreshDatabase;

    private function createCustomer(): User
    {
        return User::factory()->create();
    }

    private function createRestaurant(array $attributes = []): Restaurant
    {
        return Restaurant::factory()->create([
            'status' => 'active',
            'is_open' => true,
            ...$attributes,
        ]);
    }

    private function createMenu(
        Restaurant $restaurant,
        array $attributes = []
    ): MenuItem {
        $category = MenuCategory::create([
            'name' => fake()->unique()->words(2, true),
            'slug' => fake()->unique()->slug(),
            'is_active' => true,
            'sort_order' => 1,
        ]);

        return $restaurant->menuItems()->create([
            'menu_category_id' => $category->id,
            'name' => 'Nasi Goreng',
            'description' => 'Menu spesial',
            'price' => 25000,
            'is_available' => true,
            ...$attributes,
        ]);
    }

    private function addMenuToCart(
        User $customer,
        MenuItem $menu,
        int $quantity = 1
    ): Cart {
        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
                'quantity' => $quantity,
            ])
            ->assertCreated();

        return $customer->carts()
            ->where('restaurant_id', $menu->restaurant_id)
            ->firstOrFail();
    }

    private function checkoutPayload(
        Cart $cart,
        string $deliveryMethod = 'pickup'
    ): array {
        $data = [
            'cart_id' => $cart->id,
            'delivery_method' => $deliveryMethod,
        ];

        if ($deliveryMethod !== 'pickup') {
            $data += [
                'recipient_name' => 'Raihan',
                'recipient_phone' => '081234567890',
                'delivery_address' => 'Banda Aceh, Aceh',
                'delivery_latitude' => 5.5483,
                'delivery_longitude' => 95.3238,
            ];
        }

        return $data;
    }

    public function test_customer_can_checkout_one_restaurant(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($customer, $menu, 2);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('data.orders.0.status', 'pending')
            ->assertJsonPath('data.orders.0.delivery_method', 'pickup')
            ->assertJsonPath('data.orders.0.subtotal', 50000)
            ->assertJsonPath('data.orders.0.total', 50000)
            ->assertJsonPath('data.orders.0.items.0.menu_name', 'Nasi Goreng')
            ->assertJsonPath('data.orders.0.items.0.quantity', 2);

        $this->assertDatabaseCount('orders', 1);
        $this->assertDatabaseCount('order_items', 1);
        $this->assertDatabaseCount('carts', 0);
        $this->assertDatabaseCount('cart_items', 0);
    }

    public function test_checkout_reprices_customization_and_keeps_order_snapshot(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['price' => 18000]);
        $group = MenuCustomizationGroup::create(['menu_item_id' => $menu->id, 'name' => 'Ukuran', 'is_required' => true, 'min_selections' => 1, 'max_selections' => 1]);
        $large = $group->options()->create(['name' => 'Large', 'price' => 5000, 'is_available' => true]);

        $this->actingAs($customer, 'sanctum')->postJson('/api/v1/cart/items', [
            'menu_item_id' => $menu->id, 'customization_option_ids' => [$large->id],
        ])->assertCreated();
        $cart = $customer->carts()->firstOrFail();
        $response = $this->actingAs($customer, 'sanctum')->postJson('/api/v1/checkout', [
            'payment_method' => 'cod', 'carts' => [$this->checkoutPayload($cart)],
        ])->assertCreated()->assertJsonPath('data.orders.0.subtotal', 23000)
            ->assertJsonPath('data.orders.0.items.0.unit_price', 23000)
            ->assertJsonPath('data.orders.0.items.0.customization_snapshot.0.options.0.name', 'Large');

        $menu->update(['price' => 25000]);
        $this->assertDatabaseHas('order_items', ['order_id' => $response->json('data.orders.0.id'), 'unit_price' => 23000]);
    }

    public function test_checkout_splits_multiple_restaurants_into_separate_orders(): void
    {
        $customer = $this->createCustomer();

        $firstRestaurant = $this->createRestaurant();
        $secondRestaurant = $this->createRestaurant();

        $firstMenu = $this->createMenu($firstRestaurant, [
            'price' => 20000,
        ]);

        $secondMenu = $this->createMenu($secondRestaurant, [
            'price' => 30000,
        ]);

        $firstCart = $this->addMenuToCart($customer, $firstMenu);
        $secondCart = $this->addMenuToCart($customer, $secondMenu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($firstCart),
                    $this->checkoutPayload($secondCart, 'platform_courier'),
                ],
            ])
            ->assertCreated()
            ->assertJsonCount(2, 'data.orders');

        $this->assertDatabaseCount('orders', 2);
        $this->assertDatabaseCount('order_items', 2);
        $this->assertDatabaseCount('carts', 0);
    }

    public function test_checkout_uses_latest_database_menu_price(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();

        $menu = $this->createMenu($restaurant, [
            'price' => 25000,
        ]);

        $cart = $this->addMenuToCart($customer, $menu, 2);

        // Harga berubah setelah menu masuk keranjang.
        $menu->update(['price' => 30000]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('data.orders.0.subtotal', 60000)
            ->assertJsonPath('data.orders.0.items.0.unit_price', 30000)
            ->assertJsonPath('data.orders.0.items.0.subtotal', 60000);
    }

    public function test_checkout_rejects_unavailable_menu(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($customer, $menu);

        $menu->update(['is_available' => false]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_rejects_inactive_category(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($customer, $menu);

        $menu->category()->update(['is_active' => false]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_rejects_closed_restaurant(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($customer, $menu);

        $restaurant->update(['is_open' => false]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_requires_delivery_recipient_and_address(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($customer, $menu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    [
                        'cart_id' => $cart->id,
                        'delivery_method' => 'platform_courier',
                    ],
                ],
            ])
            ->assertStatus(422);

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_pickup_does_not_require_delivery_address(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($customer, $menu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('data.orders.0.delivery_address', null)
            ->assertJsonPath('data.orders.0.recipient_name', null);
    }

    public function test_checkout_rolls_back_all_orders_when_one_cart_is_invalid(): void
    {
        $customer = $this->createCustomer();

        $firstRestaurant = $this->createRestaurant();
        $secondRestaurant = $this->createRestaurant();

        $firstMenu = $this->createMenu($firstRestaurant, ['stock' => 5]);
        $secondMenu = $this->createMenu($secondRestaurant);

        $firstCart = $this->addMenuToCart($customer, $firstMenu);
        $secondCart = $this->addMenuToCart($customer, $secondMenu);

        // Keranjang kedua menjadi tidak valid setelah masuk keranjang.
        $secondMenu->update(['is_available' => false]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($firstCart),
                    $this->checkoutPayload($secondCart),
                ],
            ])
            ->assertStatus(409);

        // Order pertama juga harus di-rollback, termasuk pengurangan stok.
        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('order_items', 0);
        $this->assertSame(5, $firstMenu->fresh()->stock);

        // Kedua keranjang tetap tersedia.
        $this->assertDatabaseCount('carts', 2);
        $this->assertDatabaseCount('cart_items', 2);
    }

    public function test_customer_cannot_checkout_another_customers_cart(): void
    {
        $owner = $this->createCustomer();
        $otherCustomer = $this->createCustomer();

        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($owner, $menu);

        $this->actingAs($otherCustomer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertNotFound();

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_rejects_duplicate_cart_ids(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $cart = $this->addMenuToCart($customer, $menu);
        $payload = $this->checkoutPayload($cart);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [
                    $payload,
                    $payload,
                ],
            ])
            ->assertStatus(422);

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_guest_cannot_checkout(): void
    {
        $this->postJson('/api/v1/checkout', [
            'carts' => [],
        ])->assertUnauthorized();
    }

    public function test_non_customer_role_cannot_checkout(): void
    {
        $restaurantUser = User::factory()->restaurant()->create();
        $restaurantUser->removeRole('customer');

        $this->actingAs($restaurantUser, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [],
            ])
            ->assertForbidden();
    }

    public function test_checkout_creates_unpaid_midtrans_payment(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['price' => 25000]);
        $cart = $this->addMenuToCart($customer, $menu, 2);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'payment_method' => 'midtrans',
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('data.payment.payment_method', 'midtrans')
            ->assertJsonPath('data.payment.provider', 'midtrans')
            ->assertJsonPath('data.payment.status', 'unpaid')
            ->assertJsonPath('data.payment.amount', 50000)
            ->assertJsonPath('data.payment.currency', 'IDR');

        $this->assertDatabaseHas('payments', [
            'user_id' => $customer->id,
            'payment_method' => 'midtrans',
            'provider' => 'midtrans',
            'status' => 'unpaid',
            'amount' => 50000,
            'currency' => 'IDR',
        ]);

        $this->assertDatabaseCount('payment_orders', 1);
        $this->assertDatabaseCount('payment_attempts', 0);
    }

    public function test_checkout_creates_cod_payment_without_midtrans_provider(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['price' => 35000]);
        $cart = $this->addMenuToCart($customer, $menu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'payment_method' => 'cod',
                'carts' => [
                    $this->checkoutPayload($cart, 'platform_courier'),
                ],
            ])
            ->assertCreated()
            ->assertJsonPath('data.payment.payment_method', 'cod')
            ->assertJsonPath('data.payment.provider', null)
            ->assertJsonPath('data.payment.status', 'unpaid')
            ->assertJsonPath('data.payment.amount', 35000);

        $this->assertDatabaseHas('payments', [
            'user_id' => $customer->id,
            'payment_method' => 'cod',
            'provider' => null,
            'status' => 'unpaid',
            'amount' => 35000,
        ]);

        $this->assertDatabaseCount('payment_orders', 1);
        $this->assertDatabaseCount('payment_attempts', 0);
    }

    public function test_multiple_restaurant_orders_share_one_payment(): void
    {
        $customer = $this->createCustomer();

        $firstRestaurant = $this->createRestaurant();
        $secondRestaurant = $this->createRestaurant();

        $firstMenu = $this->createMenu($firstRestaurant, ['price' => 20000]);
        $secondMenu = $this->createMenu($secondRestaurant, ['price' => 30000]);

        $firstCart = $this->addMenuToCart($customer, $firstMenu);
        $secondCart = $this->addMenuToCart($customer, $secondMenu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'payment_method' => 'midtrans',
                'carts' => [
                    $this->checkoutPayload($firstCart),
                    $this->checkoutPayload($secondCart),
                ],
            ])
            ->assertCreated()
            ->assertJsonCount(2, 'data.orders')
            ->assertJsonPath('data.payment.amount', 50000);

        $payment = Payment::query()
            ->where('user_id', $customer->id)
            ->sole();

        $this->assertSame(50000, $payment->amount);
        $this->assertSame(2, $payment->orders()->count());
        $this->assertDatabaseCount('payments', 1);
        $this->assertDatabaseCount('orders', 2);
        $this->assertDatabaseCount('payment_orders', 2);
    }

    public function test_checkout_rejects_unsupported_payment_method(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);
        $cart = $this->addMenuToCart($customer, $menu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'payment_method' => 'unsupported',
                'carts' => [
                    $this->checkoutPayload($cart),
                ],
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('payment_method');

        $this->assertDatabaseCount('payments', 0);
        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_decrements_limited_stock(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['stock' => 10]);
        $cart = $this->addMenuToCart($customer, $menu, 3);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [$this->checkoutPayload($cart)],
            ])
            ->assertCreated();

        $this->assertSame(7, $menu->fresh()->stock);
    }

    public function test_checkout_does_not_touch_unlimited_stock(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['stock' => null]);
        $cart = $this->addMenuToCart($customer, $menu, 3);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [$this->checkoutPayload($cart)],
            ])
            ->assertCreated();

        $this->assertNull($menu->fresh()->stock);
    }

    public function test_checkout_rejects_insufficient_stock_without_creating_order(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['stock' => 5]);
        $cart = $this->addMenuToCart($customer, $menu, 2);

        $menu->update(['stock' => 1]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [$this->checkoutPayload($cart)],
            ])
            ->assertStatus(409);

        $this->assertSame(1, $menu->fresh()->stock);
        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_rejects_out_of_stock_menu(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['stock' => 2]);
        $cart = $this->addMenuToCart($customer, $menu);

        $menu->update(['stock' => 0]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [$this->checkoutPayload($cart)],
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_concurrent_checkouts_cannot_take_stock_below_zero(): void
    {
        $firstCustomer = $this->createCustomer();
        $secondCustomer = $this->createCustomer();

        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, ['stock' => 1]);

        $firstCart = $this->addMenuToCart($firstCustomer, $menu);
        $secondCart = $this->addMenuToCart($secondCustomer, $menu);

        $this->actingAs($firstCustomer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [$this->checkoutPayload($firstCart)],
            ])
            ->assertCreated();

        $this->actingAs($secondCustomer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [$this->checkoutPayload($secondCart)],
            ])
            ->assertStatus(409);

        $this->assertSame(0, $menu->fresh()->stock);
        $this->assertDatabaseCount('orders', 1);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_checkout_rejects_pickup_when_restaurant_disables_it(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant(['accept_pickup' => false]);
        $menu = $this->createMenu($restaurant);
        $cart = $this->addMenuToCart($customer, $menu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'carts' => [$this->checkoutPayload($cart)],
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('orders', 0);
        $this->assertDatabaseCount('carts', 1);
    }

    public function test_cod_checkout_is_confirmed_immediately_when_auto_accept_is_on(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant(['auto_accept_orders' => true]);
        $menu = $this->createMenu($restaurant);
        $cart = $this->addMenuToCart($customer, $menu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'payment_method' => 'cod',
                'carts' => [$this->checkoutPayload($cart)],
            ])
            ->assertCreated()
            ->assertJsonPath('data.orders.0.status', 'confirmed');

        $this->assertNotNull($restaurant->orders()->first()->confirmed_at);
    }

    public function test_midtrans_checkout_stays_pending_when_auto_accept_is_on(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant(['auto_accept_orders' => true]);
        $menu = $this->createMenu($restaurant);
        $cart = $this->addMenuToCart($customer, $menu);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/checkout', [
                'payment_method' => 'midtrans',
                'carts' => [$this->checkoutPayload($cart)],
            ])
            ->assertCreated()
            ->assertJsonPath('data.orders.0.status', 'pending');
    }
}
