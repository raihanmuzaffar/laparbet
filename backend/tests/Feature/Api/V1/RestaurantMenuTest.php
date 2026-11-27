<?php

namespace Tests\Feature\Api\V1;

use App\Models\MenuCategory;
use App\Models\MenuItem;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class RestaurantMenuTest extends TestCase
{
    use RefreshDatabase;

    private function createOwner(): User
    {
        return User::factory()->restaurant()->create();
    }

    private function createActiveRestaurant(User $owner): Restaurant
    {
        return Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => 'active',
        ]);
    }

    private function createCategory(): MenuCategory
    {
        return MenuCategory::create([
            'name' => 'Makanan Berat',
            'slug' => 'makanan-berat',
            'is_active' => true,
            'sort_order' => 1,
        ]);
    }

    private function createMenu(
        Restaurant $restaurant,
        MenuCategory $category,
        array $attributes = []
    ): MenuItem {
        return $restaurant->menuItems()->create([
            'menu_category_id' => $category->id,
            'name' => 'Nasi Goreng',
            'description' => 'Nasi goreng spesial',
            'price' => 25000,
            'is_available' => true,
            ...$attributes,
        ]);
    }

    public function test_restaurant_owner_can_list_own_menus(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $this->createMenu($restaurant, $category);
        $this->createMenu($restaurant, $category, [
            'name' => 'Mie Goreng',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/menu-items")
            ->assertOk()
            ->assertJsonCount(2, 'data.data');
    }

    public function test_restaurant_owner_can_search_menus_case_insensitively(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $this->createMenu($restaurant, $category, [
            'name' => 'Nasi Goreng Spesial',
        ]);

        $this->createMenu($restaurant, $category, [
            'name' => 'Mie Aceh',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/menu-items?q=NASI")
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.name', 'Nasi Goreng Spesial');
    }

    public function test_restaurant_owner_can_create_menu(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Ayam Bakar',
                'description' => 'Ayam bakar dengan sambal',
                'price' => 30000,
                'is_available' => true,
                'preparation_time_minutes' => 20,
            ])
            ->assertCreated()
            ->assertJsonPath('data.menu.name', 'Ayam Bakar')
            ->assertJsonPath('data.menu.price', 30000)
            ->assertJsonPath('data.menu.category.id', $category->id);

        $this->assertDatabaseHas('menu_items', [
            'restaurant_id' => $restaurant->id,
            'menu_category_id' => $category->id,
            'name' => 'Ayam Bakar',
            'price' => 30000,
        ]);
    }

    public function test_menu_creation_requires_valid_category_and_price(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => 999999,
                'name' => 'Menu Invalid',
                'price' => 0,
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors([
                'menu_category_id',
                'price',
            ]);
    }

    public function test_menu_creation_rejects_inactive_category(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);

        $category = MenuCategory::create([
            'name' => 'Kategori Nonaktif',
            'slug' => 'kategori-nonaktif',
            'is_active' => false,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu Percobaan',
                'price' => 15000,
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('menu_category_id');
    }

    public function test_restaurant_owner_can_view_own_menu_detail(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}")
            ->assertOk()
            ->assertJsonPath('data.menu.id', $menu->id)
            ->assertJsonPath('data.menu.name', 'Nasi Goreng');
    }

    public function test_restaurant_owner_can_update_own_menu(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                'name' => 'Nasi Goreng Spesial',
                'price' => 35000,
                'is_available' => false,
            ])
            ->assertOk()
            ->assertJsonPath('data.menu.name', 'Nasi Goreng Spesial')
            ->assertJsonPath('data.menu.price', 35000)
            ->assertJsonPath('data.menu.is_available', false);

        $this->assertDatabaseHas('menu_items', [
            'id' => $menu->id,
            'name' => 'Nasi Goreng Spesial',
            'price' => 35000,
            'is_available' => false,
        ]);
    }

    public function test_restaurant_owner_can_delete_own_menu(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category);

        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}")
            ->assertOk();

        $this->assertSoftDeleted('menu_items', [
            'id' => $menu->id,
        ]);
    }

    public function test_owner_cannot_access_another_owners_menu(): void
    {
        $owner = $this->createOwner();
        $otherOwner = $this->createOwner();

        $restaurant = $this->createActiveRestaurant($otherOwner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}")
            ->assertNotFound();
    }

    public function test_owner_cannot_create_menu_for_another_restaurant(): void
    {
        $owner = $this->createOwner();
        $otherOwner = $this->createOwner();

        $otherRestaurant = $this->createActiveRestaurant($otherOwner);
        $category = $this->createCategory();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$otherRestaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu Tidak Sah',
                'price' => 20000,
            ])
            ->assertNotFound();

        $this->assertDatabaseMissing('menu_items', [
            'restaurant_id' => $otherRestaurant->id,
            'name' => 'Menu Tidak Sah',
        ]);
    }

    public function test_pending_restaurant_cannot_manage_menus(): void
    {
        $owner = $this->createOwner();

        $restaurant = Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => 'pending',
        ]);

        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/menu-items")
            ->assertStatus(409);
    }

    public function test_customer_cannot_manage_restaurant_menus(): void
    {
        $customer = User::factory()->create();
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);

        $this->actingAs($customer, 'sanctum')
            ->getJson("/api/v1/restaurants/{$restaurant->id}/menu-items")
            ->assertForbidden();
    }

    public function test_guest_cannot_access_restaurant_menus(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);

        $this->getJson("/api/v1/restaurants/{$restaurant->id}/menu-items")
            ->assertUnauthorized();
    }
}
