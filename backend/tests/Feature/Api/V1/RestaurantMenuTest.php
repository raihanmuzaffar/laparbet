<?php

namespace Tests\Feature\Api\V1;

use App\Models\MenuCategory;
use App\Models\MenuItem;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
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

    public function test_restaurant_owner_can_configure_menu_customization_and_other_owner_cannot(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $menu = $this->createMenu($restaurant, $this->createCategory());
        $payload = ['groups' => [[
            'name' => 'Topping', 'is_required' => false, 'min_selections' => 0, 'max_selections' => 2,
            'options' => [
                ['name' => 'Keju', 'price' => 5000, 'is_available' => true],
                ['name' => 'Sosis', 'price' => 4000, 'is_available' => false],
            ],
        ]]];

        $this->actingAs($owner, 'sanctum')->putJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}/customization-groups", $payload)->assertOk();
        $this->assertDatabaseHas('menu_customization_groups', ['menu_item_id' => $menu->id, 'name' => 'Topping']);
        $this->assertDatabaseHas('menu_customization_options', ['name' => 'Sosis', 'is_available' => false]);

        $otherOwner = $this->createOwner();
        $this->actingAs($otherOwner, 'sanctum')->putJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}/customization-groups", $payload)->assertNotFound();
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

    public function test_menu_list_supports_category_availability_and_pagination_filters(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $otherCategory = MenuCategory::create([
            'name' => 'Minuman',
            'slug' => 'minuman',
            'is_active' => true,
        ]);

        $this->createMenu($restaurant, $category, ['name' => 'Nasi Goreng']);
        $this->createMenu($restaurant, $category, [
            'name' => 'Mie Goreng',
            'is_available' => false,
        ]);
        $this->createMenu($restaurant, $otherCategory, ['name' => 'Es Teh']);

        $this->actingAs($owner, 'sanctum')
            ->getJson(
                "/api/v1/restaurants/{$restaurant->id}/menu-items"
                ."?category_id={$category->id}&is_available=1&per_page=1"
            )
            ->assertOk()
            ->assertJsonCount(1, 'data.data')
            ->assertJsonPath('data.data.0.name', 'Nasi Goreng')
            ->assertJsonPath('data.per_page', 1)
            ->assertJsonPath('data.total', 1);
    }

    public function test_menu_creation_supports_limited_and_unlimited_stock(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu Stok Terbatas',
                'price' => 15000,
                'stock' => 12,
            ])
            ->assertCreated()
            ->assertJsonPath('data.menu.stock', 12);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu Stok Bebas',
                'price' => 10000,
                'stock' => null,
            ])
            ->assertCreated()
            ->assertJsonPath('data.menu.stock', null);
    }

    public function test_menu_creation_rejects_negative_stock(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu Stok Invalid',
                'price' => 15000,
                'stock' => -1,
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('stock');
    }

    public function test_partial_update_keeps_omitted_fields(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category, [
            'description' => 'Deskripsi lama',
            'stock' => 8,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                'name' => 'Nama Baru',
            ])
            ->assertOk()
            ->assertJsonPath('data.menu.name', 'Nama Baru')
            ->assertJsonPath('data.menu.description', 'Deskripsi lama')
            ->assertJsonPath('data.menu.price', 25000)
            ->assertJsonPath('data.menu.stock', 8);
    }

    public function test_menu_update_can_clear_stock_to_unlimited(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category, ['stock' => 5]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                'stock' => null,
            ])
            ->assertOk()
            ->assertJsonPath('data.menu.stock', null);

        $this->assertNull($menu->fresh()->stock);
    }

    public function test_multipart_menu_update_with_empty_stock_clears_stock_to_unlimited(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category, ['stock' => 7]);

        $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                '_method' => 'PATCH',
                'name' => 'Menu Unlimited',
                'stock' => '',
            ])
            ->assertOk()
            ->assertJsonPath('data.menu.stock', null);

        $this->assertNull($menu->fresh()->stock);
    }

    public function test_owner_cannot_update_or_delete_another_owners_menu(): void
    {
        $owner = $this->createOwner();
        $otherOwner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($otherOwner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                'name' => 'Diubah Pihak Lain',
            ])
            ->assertNotFound();

        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}")
            ->assertNotFound();

        $this->assertDatabaseHas('menu_items', [
            'id' => $menu->id,
            'name' => 'Nasi Goreng',
            'deleted_at' => null,
        ]);
    }

    public function test_owner_can_upload_menu_image(): void
    {
        Storage::fake('s3');

        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $response = $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu Bergambar',
                'price' => 20000,
                'image' => UploadedFile::fake()->image('menu.jpg', 200, 200),
            ])
            ->assertCreated();

        $imagePath = $response->json('data.menu.image_path');

        $this->assertNotNull($imagePath);
        Storage::disk('s3')->assertExists($imagePath);
    }

    public function test_menu_image_rejects_invalid_and_oversized_files(): void
    {
        Storage::fake('s3');

        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();

        $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu File Salah',
                'price' => 20000,
                'image' => UploadedFile::fake()->create('menu.txt', 10, 'text/plain'),
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('image');

        $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items", [
                'menu_category_id' => $category->id,
                'name' => 'Menu File Besar',
                'price' => 20000,
                'image' => UploadedFile::fake()->image('besar.jpg')->size(6000),
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('image');
    }

    public function test_replacing_menu_image_deletes_old_file_only_after_success(): void
    {
        Storage::fake('s3');

        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category, [
            'image_path' => 'restaurants/1/menus/lama.jpg',
        ]);
        Storage::disk('s3')->put('restaurants/1/menus/lama.jpg', 'old');

        $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                '_method' => 'PATCH',
                'image' => UploadedFile::fake()->create('rusak.txt', 10, 'text/plain'),
            ])
            ->assertUnprocessable();

        $this->assertSame('restaurants/1/menus/lama.jpg', $menu->fresh()->image_path);
        Storage::disk('s3')->assertExists('restaurants/1/menus/lama.jpg');

        $response = $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                '_method' => 'PATCH',
                'image' => UploadedFile::fake()->image('baru.jpg', 200, 200),
            ])
            ->assertOk();

        $newPath = $response->json('data.menu.image_path');

        $this->assertNotSame('restaurants/1/menus/lama.jpg', $newPath);
        Storage::disk('s3')->assertMissing('restaurants/1/menus/lama.jpg');
        Storage::disk('s3')->assertExists($newPath);
    }

    public function test_replacing_menu_image_keeps_file_referenced_by_order_items(): void
    {
        Storage::fake('s3');

        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category, [
            'image_path' => 'restaurants/1/menus/lama.jpg',
        ]);
        Storage::disk('s3')->put('restaurants/1/menus/lama.jpg', 'old');

        $order = Order::create([
            'order_number' => 'LB-'.Str::ulid(),
            'user_id' => User::factory()->create()->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'pending',
            'delivery_method' => 'pickup',
            'subtotal' => 25000,
            'delivery_fee' => 0,
            'service_fee' => 0,
            'discount' => 0,
            'total' => 25000,
        ]);

        $orderItem = $order->items()->create([
            'menu_item_id' => $menu->id,
            'menu_name' => $menu->name,
            'menu_image_path' => 'restaurants/1/menus/lama.jpg',
            'unit_price' => $menu->price,
            'quantity' => 1,
            'subtotal' => $menu->price,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                '_method' => 'PATCH',
                'image' => UploadedFile::fake()->image('baru.jpg', 200, 200),
            ])
            ->assertOk();

        Storage::disk('s3')->assertExists('restaurants/1/menus/lama.jpg');
        $this->assertSame(
            'restaurants/1/menus/lama.jpg',
            $orderItem->fresh()->menu_image_path
        );
    }

    public function test_replacing_menu_image_keeps_file_referenced_by_another_menu(): void
    {
        Storage::fake('s3');

        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category, [
            'image_path' => 'restaurants/1/menus/lama.jpg',
        ]);
        $this->createMenu($restaurant, $category, [
            'name' => 'Menu Lain',
            'image_path' => 'restaurants/1/menus/lama.jpg',
        ]);
        Storage::disk('s3')->put('restaurants/1/menus/lama.jpg', 'old');

        $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}", [
                '_method' => 'PATCH',
                'image' => UploadedFile::fake()->image('baru.jpg', 200, 200),
            ])
            ->assertOk();

        Storage::disk('s3')->assertExists('restaurants/1/menus/lama.jpg');
    }

    public function test_deleting_menu_does_not_break_existing_order_items(): void
    {
        $owner = $this->createOwner();
        $restaurant = $this->createActiveRestaurant($owner);
        $category = $this->createCategory();
        $menu = $this->createMenu($restaurant, $category);

        $order = Order::create([
            'order_number' => 'LB-'.Str::ulid(),
            'user_id' => User::factory()->create()->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'pending',
            'delivery_method' => 'pickup',
            'subtotal' => 25000,
            'delivery_fee' => 0,
            'service_fee' => 0,
            'discount' => 0,
            'total' => 25000,
        ]);

        $orderItem = $order->items()->create([
            'menu_item_id' => $menu->id,
            'menu_name' => $menu->name,
            'unit_price' => $menu->price,
            'quantity' => 1,
            'subtotal' => $menu->price,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/restaurants/{$restaurant->id}/menu-items/{$menu->id}")
            ->assertOk();

        $this->assertSoftDeleted('menu_items', ['id' => $menu->id]);
        $this->assertDatabaseHas('order_items', [
            'id' => $orderItem->id,
            'menu_item_id' => $menu->id,
            'menu_name' => 'Nasi Goreng',
        ]);
        $this->assertDatabaseHas('orders', [
            'id' => $order->id,
            'status' => 'pending',
        ]);
    }
}
