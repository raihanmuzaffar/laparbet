<?php

namespace Tests\Feature\Api\V1;

use App\Models\MenuCategory;
use App\Models\MenuItem;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CartTest extends TestCase
{
    use RefreshDatabase;

    private function createCustomer(): User
    {
        return User::factory()->create();
    }

    private function createRestaurant(): Restaurant
    {
        return Restaurant::factory()->create([
            'status' => 'active',
            'is_open' => true,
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

    public function test_customer_can_view_empty_cart(): void
    {
        $customer = $this->createCustomer();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/cart')
            ->assertOk()
            ->assertJsonPath('data.carts', []);
    }

    public function test_customer_can_add_menu_to_cart(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
                'quantity' => 2,
                'notes' => 'Tidak pedas',
            ])
            ->assertCreated()
            ->assertJsonPath('data.cart.restaurant.id', $restaurant->id)
            ->assertJsonPath('data.cart.total_items', 2)
            ->assertJsonPath('data.cart.subtotal', 50000)
            ->assertJsonPath('data.cart.items.0.unit_price', 25000)
            ->assertJsonPath('data.cart.items.0.notes', 'Tidak pedas');

        $this->assertDatabaseHas('cart_items', [
            'menu_item_id' => $menu->id,
            'quantity' => 2,
            'notes' => 'Tidak pedas',
        ]);
    }

    public function test_backend_uses_database_price_instead_of_client_price(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, [
            'price' => 30000,
        ]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
                'quantity' => 2,
                'price' => 100,
            ])
            ->assertCreated()
            ->assertJsonPath('data.cart.subtotal', 60000)
            ->assertJsonPath('data.cart.items.0.unit_price', 30000);
    }

    public function test_adding_same_menu_increases_existing_quantity(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
                'quantity' => 2,
            ])
            ->assertCreated();

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
                'quantity' => 3,
            ])
            ->assertCreated()
            ->assertJsonPath('data.cart.total_items', 5)
            ->assertJsonPath('data.cart.subtotal', 125000);

        $this->assertDatabaseCount('cart_items', 1);
    }

    public function test_customer_gets_separate_carts_for_different_restaurants(): void
    {
        $customer = $this->createCustomer();
        $firstRestaurant = $this->createRestaurant();
        $secondRestaurant = $this->createRestaurant();

        $firstMenu = $this->createMenu($firstRestaurant);
        $secondMenu = $this->createMenu($secondRestaurant);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $firstMenu->id,
            ])
            ->assertCreated();

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $secondMenu->id,
            ])
            ->assertCreated();

        $this->assertDatabaseCount('carts', 2);
        $this->assertDatabaseCount('cart_items', 2);

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/cart')
            ->assertOk()
            ->assertJsonCount(2, 'data.carts');
    }

    public function test_customer_cannot_add_unavailable_menu(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant, [
            'is_available' => false,
        ]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('carts', 0);
    }

    public function test_customer_cannot_add_menu_from_inactive_restaurant(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $restaurant->update(['status' => 'suspended']);

        $menu = $this->createMenu($restaurant);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('carts', 0);
    }

    public function test_customer_cannot_add_menu_with_inactive_category(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $menu->category()->update(['is_active' => false]);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
            ])
            ->assertStatus(409);
    }

    public function test_customer_can_update_own_cart_item(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
            ])
            ->assertCreated();

        $cartItem = $customer->carts()->first()->items()->first();

        $this->actingAs($customer, 'sanctum')
            ->patchJson("/api/v1/cart/items/{$cartItem->id}", [
                'quantity' => 4,
                'notes' => 'Sambal dipisah',
            ])
            ->assertOk()
            ->assertJsonPath('data.cart.total_items', 4)
            ->assertJsonPath('data.cart.subtotal', 100000);
    }

    public function test_customer_cannot_update_another_customers_cart_item(): void
    {
        $owner = $this->createCustomer();
        $otherCustomer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
            ])
            ->assertCreated();

        $cartItem = $owner->carts()->first()->items()->first();

        $this->actingAs($otherCustomer, 'sanctum')
            ->patchJson("/api/v1/cart/items/{$cartItem->id}", [
                'quantity' => 5,
            ])
            ->assertNotFound();
    }

    public function test_customer_can_delete_item_and_empty_cart(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
            ])
            ->assertCreated();

        $cartItem = $customer->carts()->first()->items()->first();

        $this->actingAs($customer, 'sanctum')
            ->deleteJson("/api/v1/cart/items/{$cartItem->id}")
            ->assertOk();

        $this->assertDatabaseCount('carts', 0);
        $this->assertDatabaseCount('cart_items', 0);
    }

    public function test_customer_can_clear_all_carts(): void
    {
        $customer = $this->createCustomer();

        foreach (range(1, 2) as $index) {
            $restaurant = $this->createRestaurant();
            $menu = $this->createMenu($restaurant);

            $this->actingAs($customer, 'sanctum')
                ->postJson('/api/v1/cart/items', [
                    'menu_item_id' => $menu->id,
                ])
                ->assertCreated();
        }

        $this->actingAs($customer, 'sanctum')
            ->deleteJson('/api/v1/cart')
            ->assertOk();

        $this->assertDatabaseCount('carts', 0);
        $this->assertDatabaseCount('cart_items', 0);
    }

    public function test_guest_cannot_access_cart(): void
    {
        $this->getJson('/api/v1/cart')->assertUnauthorized();

        $this->postJson('/api/v1/cart/items', [
            'menu_item_id' => 1,
        ])->assertUnauthorized();
    }

    public function test_non_customer_role_cannot_access_cart(): void
    {
        $restaurantUser = User::factory()->restaurant()->create();
        $restaurantUser->removeRole('customer');

        $this->actingAs($restaurantUser, 'sanctum')
            ->getJson('/api/v1/cart')
            ->assertForbidden();
    }

    public function test_soft_deleted_menu_does_not_break_cart_response(): void
    {
        $customer = $this->createCustomer();
        $restaurant = $this->createRestaurant();
        $menu = $this->createMenu($restaurant);

        $this->actingAs($customer, 'sanctum')
            ->postJson('/api/v1/cart/items', [
                'menu_item_id' => $menu->id,
            ])
            ->assertCreated();

        $menu->delete();

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/cart')
            ->assertOk()
            ->assertJsonPath('data.carts.0.total_items', 0)
            ->assertJsonPath('data.carts.0.items', []);
    }
}
