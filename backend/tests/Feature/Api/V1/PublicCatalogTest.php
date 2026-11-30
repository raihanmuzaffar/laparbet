<?php

namespace Tests\Feature\Api\V1;

use App\Models\MenuCategory;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PublicCatalogTest extends TestCase
{
    use RefreshDatabase;

    private function createRestaurant(array $attributes = []): Restaurant
    {
        return Restaurant::factory()->create([
            'status' => 'active',
            'is_open' => true,
            ...$attributes,
        ]);
    }

    private function createCategory(array $attributes = []): MenuCategory
    {
        $name = fake()->unique()->words(2, true);

        return MenuCategory::create([
            'name' => $name,
            'slug' => str()->slug($name),
            'is_active' => true,
            'sort_order' => 1,
            ...$attributes,
        ]);
    }

    private function createMenu(
        Restaurant $restaurant,
        MenuCategory $category,
        array $attributes = []
    ): void {
        $restaurant->menuItems()->create([
            'menu_category_id' => $category->id,
            'name' => 'Nasi Goreng',
            'description' => 'Menu spesial',
            'price' => 25000,
            'is_available' => true,
            ...$attributes,
        ]);
    }

    public function test_guest_can_list_active_restaurants_only(): void
    {
        $active = $this->createRestaurant([
            'name' => 'Warung Aktif',
        ]);

        $this->createRestaurant([
            'name' => 'Warung Pending',
            'status' => 'pending',
        ]);

        $this->getJson('/api/v1/public/restaurants')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $active->id)
            ->assertJsonMissingPath('data.data.0.user_id')
            ->assertJsonMissingPath('data.data.0.status');
    }

    public function test_guest_can_search_restaurants_case_insensitively(): void
    {
        $restaurant = $this->createRestaurant([
            'name' => 'Warung Nasi Aceh',
        ]);

        $this->createRestaurant([
            'name' => 'Kedai Kopi',
        ]);

        $this->getJson('/api/v1/public/restaurants?q=NASI')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $restaurant->id);
    }

    public function test_guest_can_filter_restaurants_by_city(): void
    {
        $restaurant = $this->createRestaurant([
            'city' => 'Banda Aceh',
        ]);

        $this->createRestaurant([
            'city' => 'Lhokseumawe',
        ]);

        $this->getJson('/api/v1/public/restaurants?city=banda aceh')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $restaurant->id);
    }

    public function test_guest_can_view_active_restaurant_detail(): void
    {
        $restaurant = $this->createRestaurant([
            'name' => 'Rumah Makan Aceh',
        ]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}")
            ->assertOk()
            ->assertJsonPath('data.restaurant.id', $restaurant->id)
            ->assertJsonPath('data.restaurant.name', 'Rumah Makan Aceh')
            ->assertJsonMissingPath('data.restaurant.user_id')
            ->assertJsonMissingPath('data.restaurant.status');
    }

    public function test_guest_cannot_view_inactive_restaurant_detail(): void
    {
        $restaurant = $this->createRestaurant([
            'status' => 'pending',
        ]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}")
            ->assertNotFound();
    }

    public function test_guest_can_list_active_categories_only(): void
    {
        $active = $this->createCategory([
            'name' => 'Makanan Berat',
            'slug' => 'makanan-berat',
        ]);

        $this->createCategory([
            'name' => 'Kategori Nonaktif',
            'slug' => 'kategori-nonaktif',
            'is_active' => false,
        ]);

        $this->getJson('/api/v1/public/menu-categories')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $active->id)
            ->assertJsonPath('data.0.name', 'Makanan Berat');
    }

    public function test_guest_can_only_see_available_menus_with_active_categories(): void
    {
        $restaurant = $this->createRestaurant();
        $activeCategory = $this->createCategory();
        $inactiveCategory = $this->createCategory([
            'is_active' => false,
        ]);

        $this->createMenu($restaurant, $activeCategory, [
            'name' => 'Nasi Goreng',
        ]);

        $this->createMenu($restaurant, $activeCategory, [
            'name' => 'Mie Aceh',
            'is_available' => false,
        ]);

        $this->createMenu($restaurant, $inactiveCategory, [
            'name' => 'Ayam Goreng',
        ]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/menu-items")
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.name', 'Nasi Goreng')
            ->assertJsonPath('data.data.0.category.id', $activeCategory->id);
    }

    public function test_guest_can_search_menus_case_insensitively(): void
    {
        $restaurant = $this->createRestaurant();
        $category = $this->createCategory();

        $this->createMenu($restaurant, $category, [
            'name' => 'Nasi Goreng Spesial',
        ]);

        $this->createMenu($restaurant, $category, [
            'name' => 'Mie Aceh',
        ]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/menu-items?q=NASI")
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.name', 'Nasi Goreng Spesial');
    }

    public function test_guest_can_filter_menus_by_category(): void
    {
        $restaurant = $this->createRestaurant();
        $firstCategory = $this->createCategory();
        $secondCategory = $this->createCategory();

        $this->createMenu($restaurant, $firstCategory, [
            'name' => 'Nasi Goreng',
        ]);

        $this->createMenu($restaurant, $secondCategory, [
            'name' => 'Es Teh',
        ]);

        $this->getJson(
            "/api/v1/public/restaurants/{$restaurant->id}/menu-items?category_id={$firstCategory->id}"
        )
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.name', 'Nasi Goreng');
    }

    public function test_guest_cannot_view_menus_of_inactive_restaurant(): void
    {
        $restaurant = $this->createRestaurant([
            'status' => 'suspended',
        ]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/menu-items")
            ->assertNotFound();
    }

    public function test_authenticated_customer_can_access_public_catalog(): void
    {
        $customer = User::factory()->create();

        $restaurant = $this->createRestaurant([
            'name' => 'Warung Publik',
        ]);

        $this->actingAs($customer, 'sanctum')
            ->getJson('/api/v1/public/restaurants')
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.id', $restaurant->id);
    }

    public function test_out_of_stock_menus_are_hidden_from_public_catalog(): void
    {
        $restaurant = $this->createRestaurant();
        $category = $this->createCategory();

        $this->createMenu($restaurant, $category, [
            'name' => 'Nasi Goreng',
            'stock' => 4,
        ]);

        $this->createMenu($restaurant, $category, [
            'name' => 'Mie Habis',
            'stock' => 0,
        ]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/menu-items")
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.name', 'Nasi Goreng');

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}")
            ->assertOk()
            ->assertJsonPath('data.restaurant.available_menu_items_count', 1);
    }
}
