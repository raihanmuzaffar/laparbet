<?php

namespace Tests\Feature\Api\V1;

use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class SellerStoreTest extends TestCase
{
    use RefreshDatabase;

    private function owner(): User
    {
        return User::factory()->restaurant()->create();
    }

    private function restaurant(User $owner, array $attributes = []): Restaurant
    {
        return Restaurant::factory()->create([
            'user_id' => $owner->id,
            'status' => 'active',
            ...$attributes,
        ]);
    }

    public function test_owner_can_toggle_open_and_update_store_settings(): void
    {
        $owner = $this->owner();
        $restaurant = $this->restaurant($owner, ['is_open' => false]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'is_open' => true,
                'auto_accept_orders' => true,
                'accept_pickup' => false,
                'prep_time_minutes' => 35,
            ])
            ->assertOk()
            ->assertJsonPath('data.restaurant.is_open', true)
            ->assertJsonPath('data.restaurant.auto_accept_orders', true)
            ->assertJsonPath('data.restaurant.accept_pickup', false)
            ->assertJsonPath('data.restaurant.prep_time_minutes', 35);

        $this->assertDatabaseHas('restaurants', [
            'id' => $restaurant->id,
            'is_open' => true,
            'auto_accept_orders' => true,
            'accept_pickup' => false,
            'prep_time_minutes' => 35,
        ]);
    }

    public function test_owner_can_save_opening_hours_and_profile(): void
    {
        $owner = $this->owner();
        $restaurant = $this->restaurant($owner);

        $hours = [
            ['day' => 'Senin', 'open' => true, 'from' => 480, 'to' => 1260],
            ['day' => 'Selasa', 'open' => false, 'from' => 480, 'to' => 1260],
        ];

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'name' => 'Warung Baru',
                'phone' => '081200000000',
                'address' => 'Jl. Baru No. 1',
                'province' => 'Aceh',
                'city' => 'Banda Aceh',
                'opening_hours' => $hours,
            ])
            ->assertOk()
            ->assertJsonPath('data.restaurant.name', 'Warung Baru')
            ->assertJsonPath('data.restaurant.opening_hours.0.day', 'Senin')
            ->assertJsonPath('data.restaurant.opening_hours.1.open', false);
    }

    public function test_owner_can_upload_store_logo_and_cover(): void
    {
        Storage::fake('s3');

        $owner = $this->owner();
        $restaurant = $this->restaurant($owner);

        $response = $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}", [
                '_method' => 'PATCH',
                'logo' => UploadedFile::fake()->image('logo.jpg', 300, 300),
                'cover_image' => UploadedFile::fake()->image('cover.jpg', 800, 400),
            ])
            ->assertOk();

        $logo = $response->json('data.restaurant.logo_path');
        $cover = $response->json('data.restaurant.cover_image_path');

        $this->assertNotNull($logo);
        $this->assertNotNull($cover);
        Storage::disk('s3')->assertExists($logo);
        Storage::disk('s3')->assertExists($cover);
    }

    public function test_store_settings_are_validated(): void
    {
        $owner = $this->owner();
        $restaurant = $this->restaurant($owner);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'prep_time_minutes' => 500,
                'opening_hours' => [
                    ['day' => 'Senin', 'open' => true, 'from' => 2000, 'to' => 2000],
                ],
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors([
                'prep_time_minutes',
                'opening_hours.0.from',
                'opening_hours.0.to',
            ]);
    }

    public function test_owner_cannot_update_another_restaurant(): void
    {
        $owner = $this->owner();
        $other = $this->owner();
        $restaurant = $this->restaurant($other);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'is_open' => true,
            ])
            ->assertNotFound();

        $this->assertFalse($restaurant->fresh()->is_open);
    }

    public function test_customer_cannot_update_store_settings(): void
    {
        $customer = User::factory()->create();
        $restaurant = $this->restaurant($this->owner());

        $this->actingAs($customer, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'is_open' => true,
            ])
            ->assertForbidden();
    }

    public function test_multipart_update_accepts_json_encoded_opening_hours(): void
    {
        $owner = $this->owner();
        $restaurant = $this->restaurant($owner);

        $hours = [
            ['day' => 'Senin', 'open' => true, 'from' => 540, 'to' => 1200],
        ];

        $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}", [
                '_method' => 'PATCH',
                'opening_hours' => json_encode($hours),
            ])
            ->assertOk()
            ->assertJsonPath('data.restaurant.opening_hours.0.day', 'Senin')
            ->assertJsonPath('data.restaurant.opening_hours.0.from', 540);
    }

    public function test_pending_restaurant_cannot_be_opened(): void
    {
        $owner = $this->owner();
        $restaurant = $this->restaurant($owner, [
            'status' => 'pending',
            'is_open' => false,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->patchJson("/api/v1/restaurants/{$restaurant->id}", [
                'is_open' => true,
            ])
            ->assertStatus(409);

        $this->assertFalse($restaurant->fresh()->is_open);
    }

    public function test_uploaded_s3_image_is_accessible_via_storage_route(): void
    {
        Storage::fake('s3');

        $owner = $this->owner();
        $restaurant = $this->restaurant($owner);

        $response = $this->actingAs($owner, 'sanctum')
            ->post("/api/v1/restaurants/{$restaurant->id}", [
                '_method' => 'PATCH',
                'logo' => UploadedFile::fake()->image('logo.png', 100, 100),
            ])
            ->assertOk();

        $logo = $response->json('data.restaurant.logo_path');

        $this->get("/api/v1/public/media/{$logo}")
            ->assertOk();

        $this->get('/api/v1/public/media/../.env')
            ->assertNotFound();
    }
}
