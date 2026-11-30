<?php

namespace Tests\Feature\Api\V1;

use App\Models\Restaurant;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Cache;
use Tests\TestCase;

class RestaurantDistanceTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Cache::flush();
    }

    public function test_distance_prefers_osrm_road_route_when_available(): void
    {
        $restaurant = Restaurant::factory()->create(['status' => 'active', 'latitude' => 5.5, 'longitude' => 95.3]);
        Http::fake(['router.project-osrm.org/*' => Http::response(['code' => 'Ok', 'routes' => [['distance' => 3800, 'duration' => 720, 'geometry' => ['coordinates' => [[95.3, 5.5], [95.33, 5.55]]]]]], 200)]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/distance?latitude=5.55&longitude=95.33")
            ->assertOk()->assertJsonPath('data.route.type', 'road')
            ->assertJsonPath('data.route.provider', 'osrm')
            ->assertJsonPath('data.route.available', true)
            ->assertJsonPath('data.fallback', false)
            ->assertJsonPath('data.route.distance_km', 3.8)
            ->assertJsonPath('data.route.geometry.0.0', 95.3);
    }

    public function test_distance_returns_explicit_straight_line_fallback_when_osrm_fails(): void
    {
        $restaurant = Restaurant::factory()->create(['status' => 'active', 'latitude' => 5.5, 'longitude' => 95.3]);
        Http::fake(['router.project-osrm.org/*' => Http::response([], 503)]);

        $response = $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/distance?latitude=5.55&longitude=95.33")
            ->assertOk()
            ->assertJsonPath('data.route.type', 'straight_line_fallback')
            ->assertJsonPath('data.route.provider', null)
            ->assertJsonPath('data.route.available', false)
            ->assertJsonPath('data.route.geometry.0.0', 95.3)
            ->assertJsonPath('data.fallback', true);
        $this->assertGreaterThan(0, $response->json('data.route.distance_km'));
    }

    public function test_distance_discards_invalid_osrm_geometry_and_uses_fallback(): void
    {
        $restaurant = Restaurant::factory()->create(['status' => 'active', 'latitude' => 5.5, 'longitude' => 95.3]);
        Http::fake(['router.project-osrm.org/*' => Http::response(['code' => 'Ok', 'routes' => [['distance' => 10, 'geometry' => ['coordinates' => []]]]], 200)]);

        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/distance?latitude=5.55&longitude=95.33")
            ->assertOk()->assertJsonPath('data.route.type', 'straight_line_fallback')
            ->assertJsonPath('data.route.geometry.1.0', 95.33);
    }

    public function test_distance_rejects_invalid_coordinates_and_restaurant_without_location(): void
    {
        $restaurant = Restaurant::factory()->create(['status' => 'active', 'latitude' => null, 'longitude' => null]);
        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/distance?latitude=95&longitude=200")
            ->assertUnprocessable();
        $this->getJson("/api/v1/public/restaurants/{$restaurant->id}/distance?latitude=5.5&longitude=95.3")
            ->assertStatus(422);
    }
}
