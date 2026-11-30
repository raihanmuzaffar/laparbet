<?php

namespace Database\Factories;

use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Database\Eloquent\Factories\Factory;
use Illuminate\Support\Str;

/**
 * @extends Factory<Restaurant>
 */
class RestaurantFactory extends Factory
{
    protected $model = Restaurant::class;

    public function definition(): array
    {
        $name = fake()->company().' Restaurant';

        return [
            'user_id' => User::factory(),
            'name' => $name,
            'slug' => Str::slug($name).'-'.Str::lower(Str::random(6)),
            'description' => fake()->paragraph(),
            'phone' => fake()->numerify('08##########'),
            'email' => fake()->safeEmail(),
            'address' => fake()->address(),
            'province' => 'Aceh',
            'city' => 'Banda Aceh',
            'district' => fake()->city(),
            'postal_code' => fake()->postcode(),
            'latitude' => 5.5483,
            'longitude' => 95.3238,
            'status' => 'pending',
            'is_open' => false,
            'auto_accept_orders' => false,
            'accept_pickup' => true,
            'prep_time_minutes' => 20,
            'opening_hours' => null,
            'verified_at' => null,
            'rejection_reason' => null,
        ];
    }
}
