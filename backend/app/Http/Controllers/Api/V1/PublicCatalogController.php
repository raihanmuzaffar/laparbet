<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\MenuCategory;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PublicCatalogController extends Controller
{
    public function restaurants(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'q' => ['sometimes', 'string', 'max:100'],
            'city' => ['sometimes', 'string', 'max:100'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);

        $restaurants = Restaurant::query()
            ->where('status', 'active')
            ->when(
                ! empty($validated['q']),
                fn ($query) => $query->whereRaw(
                    'LOWER(name) LIKE ?',
                    ['%'.mb_strtolower($validated['q']).'%']
                )
            )
            ->when(
                ! empty($validated['city']),
                fn ($query) => $query->whereRaw(
                    'LOWER(city) = ?',
                    [mb_strtolower($validated['city'])]
                )
            )
            ->withCount([
                'menuItems as available_menu_items_count' => fn ($query) => $query
                    ->where('is_available', true)
                    ->whereHas('category', fn ($category) => $category->where('is_active', true)),
            ])
            ->orderBy('name')
            ->paginate($validated['per_page'] ?? 15);

        $restaurants->through(
            fn (Restaurant $restaurant) => $this->publicRestaurantData($restaurant)
        );

        return response()->json(['data' => $restaurants]);
    }

    public function showRestaurant(Restaurant $restaurant): JsonResponse
    {
        abort_unless($restaurant->status === 'active', 404);

        $restaurant->loadCount([
            'menuItems as available_menu_items_count' => fn ($query) => $query
                ->where('is_available', true)
                ->whereHas('category', fn ($category) => $category->where('is_active', true)),
        ]);

        return response()->json([
            'data' => [
                'restaurant' => $this->publicRestaurantData($restaurant),
            ],
        ]);
    }

    public function categories(): JsonResponse
    {
        $categories = MenuCategory::query()
            ->where('is_active', true)
            ->orderBy('sort_order')
            ->orderBy('name')
            ->get(['id', 'name', 'slug', 'description', 'sort_order']);

        return response()->json(['data' => $categories]);
    }

    public function restaurantMenus(Request $request, Restaurant $restaurant): JsonResponse
    {
        abort_unless($restaurant->status === 'active', 404);

        $validated = $request->validate([
            'q' => ['sometimes', 'string', 'max:100'],
            'category_id' => ['sometimes', 'integer', 'exists:menu_categories,id'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);

        $menus = $restaurant->menuItems()
            ->where('is_available', true)
            ->whereHas('category', fn ($query) => $query->where('is_active', true))
            ->with('category:id,name,slug')
            ->when(
                isset($validated['category_id']),
                fn ($query) => $query->where('menu_category_id', $validated['category_id'])
            )
            ->when(
                ! empty($validated['q']),
                fn ($query) => $query->whereRaw(
                    'LOWER(name) LIKE ?',
                    ['%'.mb_strtolower($validated['q']).'%']
                )
            )
            ->orderBy('sort_order')
            ->orderBy('name')
            ->paginate($validated['per_page'] ?? 20);

        $menus->through(fn ($menu) => $menu->only([
            'id',
            'menu_category_id',
            'name',
            'description',
            'price',
            'image_path',
            'preparation_time_minutes',
            'sort_order',
            'category',
        ]));

        return response()->json(['data' => $menus]);
    }

    private function publicRestaurantData(Restaurant $restaurant): array
    {
        return $restaurant->only([
            'id',
            'name',
            'slug',
            'description',
            'phone',
            'address',
            'province',
            'city',
            'district',
            'postal_code',
            'latitude',
            'longitude',
            'logo_path',
            'cover_image_path',
            'is_open',
            'opening_hours',
            'available_menu_items_count',
        ]);
    }
}
