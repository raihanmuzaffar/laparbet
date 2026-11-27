<?php

namespace Tests\Feature;

use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class RestaurantTest extends TestCase
{
    use RefreshDatabase;

    public function test_user_can_own_multiple_restaurants(): void
    {
        $owner = User::factory()->restaurant()->create();

        Restaurant::factory()->count(2)->create([
            'user_id' => $owner->id,
        ]);

        $this->assertCount(2, $owner->restaurants);
        $this->assertTrue($owner->hasRole('customer'));
        $this->assertTrue($owner->hasRole('restaurant'));
    }

    public function test_restaurant_belongs_to_its_owner(): void
    {
        $owner = User::factory()->restaurant()->create();

        $restaurant = Restaurant::factory()->create([
            'user_id' => $owner->id,
        ]);

        $this->assertTrue($restaurant->user->is($owner));
    }

    public function test_new_restaurant_has_pending_status_and_is_closed(): void
    {
        $restaurant = Restaurant::factory()->create();

        $this->assertSame('pending', $restaurant->status);
        $this->assertFalse($restaurant->is_open);
        $this->assertNull($restaurant->verified_at);
    }

    public function test_restaurant_opening_hours_are_cast_to_array(): void
    {
        $restaurant = Restaurant::factory()->create([
            'opening_hours' => [
                'monday' => [
                    'open' => '08:00',
                    'close' => '21:00',
                ],
            ],
        ]);

        $this->assertIsArray($restaurant->opening_hours);
        $this->assertSame(
            '08:00',
            $restaurant->opening_hours['monday']['open']
        );
    }

    public function test_restaurant_can_be_soft_deleted(): void
    {
        $restaurant = Restaurant::factory()->create();

        $restaurant->delete();

        $this->assertSoftDeleted('restaurants', [
            'id' => $restaurant->id,
        ]);
    }
}
