<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

class RestaurantDistanceController extends Controller
{
    public function show(Request $request, Restaurant $restaurant): JsonResponse
    {
        abort_unless($restaurant->status === 'active', 404);
        $point = $request->validate([
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
        ]);
        abort_if($restaurant->latitude === null || $restaurant->longitude === null, 422, 'Lokasi restoran belum tersedia.');
        $lat = (float) $point['latitude']; $lon = (float) $point['longitude'];
        $rLat = (float) $restaurant->latitude; $rLon = (float) $restaurant->longitude;
        $earthKm = 6371.0088;
        $a = sin(deg2rad($lat - $rLat) / 2) ** 2 + cos(deg2rad($rLat)) * cos(deg2rad($lat)) * sin(deg2rad($lon - $rLon) / 2) ** 2;
        $straight = 2 * $earthKm * asin(min(1, sqrt($a)));
        $key = 'restaurant-route:'.hash('sha256', implode(',', array_map(fn ($v) => number_format($v, 5, '.', ''), [$rLat, $rLon, $lat, $lon])));
        $cached = Cache::remember($key, now()->addHours(6), function () use ($rLon, $rLat, $lon, $lat) {
            try {
                $response = Http::timeout(3)->get("https://router.project-osrm.org/route/v1/driving/{$rLon},{$rLat};{$lon},{$lat}", ['overview' => 'full', 'geometries' => 'geojson']);
                if (! $response->successful() || ($response->json('code') !== 'Ok')) return ['route' => null];
                $row = $response->json('routes.0');
                $coordinates = $row['geometry']['coordinates'] ?? null;
                if (! is_array($row) || ! is_numeric($row['distance'] ?? null) || ! is_array($coordinates) || count($coordinates) < 2) return ['route' => null];
                foreach ($coordinates as $coordinate) {
                    if (! is_array($coordinate) || count($coordinate) < 2 || ! is_numeric($coordinate[0]) || ! is_numeric($coordinate[1]) || (float) $coordinate[0] < -180 || (float) $coordinate[0] > 180 || (float) $coordinate[1] < -90 || (float) $coordinate[1] > 90) return ['route' => null];
                }
                return ['route' => ['distance_meters' => (int) $row['distance'], 'geometry' => $coordinates]];
            } catch (\Throwable) { return ['route' => null]; }
        });
        $route = $cached['route'] ?? null;
        return response()->json(['data' => [
            'restaurant' => ['latitude' => $rLat, 'longitude' => $rLon],
            'customer' => ['latitude' => $lat, 'longitude' => $lon],
            'straight_line_km' => round($straight, 2),
            'route' => $route ? ['type' => 'road', 'provider' => 'osrm', 'available' => true, ...$route, 'distance_km' => round($route['distance_meters'] / 1000, 2)] : ['type' => 'straight_line_fallback', 'provider' => null, 'available' => false, 'distance_km' => round($straight, 2), 'geometry' => [[$rLon, $rLat], [$lon, $lat]]],
            'fallback' => $route === null,
        ]]);
    }
}
