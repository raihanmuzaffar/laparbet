<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\MenuCategory;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\StreamedResponse;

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
                    ->where(fn ($stock) => $stock->whereNull('stock')->orWhere('stock', '>', 0))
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
                ->where(fn ($stock) => $stock->whereNull('stock')->orWhere('stock', '>', 0))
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

    public function media(string $path): StreamedResponse
    {
        $normalized = ltrim($path, '/');

        abort_if(
            $normalized === ''
            || str_contains($normalized, '..')
            || str_contains($normalized, "\0"),
            404
        );

        foreach (['public', 's3'] as $disk) {
            if (Storage::disk($disk)->exists($normalized)) {
                return Storage::disk($disk)->response($normalized);
            }
        }

        abort(404);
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
            ->where(fn ($query) => $query->whereNull('stock')->orWhere('stock', '>', 0))
            ->whereHas('category', fn ($query) => $query->where('is_active', true))
            ->with('category:id,name,slug')
            ->with(['customizationGroups' => fn ($query) => $query->with(['options' => fn ($options) => $options->where('is_available', true)->orderBy('sort_order')])])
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
            'customization_groups',
        ]));

        return response()->json(['data' => $menus]);
    }

    public function menuCustomizations(\App\Models\MenuItem $menuItem): JsonResponse
    {
        abort_unless($menuItem->is_available && $menuItem->restaurant?->status === 'active', 404);
        $menuItem->load(['customizationGroups' => fn ($query) => $query->with(['options' => fn ($options) => $options->orderBy('sort_order')])]);
        return response()->json(['data' => [
            'menu_item_id' => $menuItem->id,
            'base_price' => (int) $menuItem->price,
            'groups' => $menuItem->customizationGroups->map(fn ($group) => [
                'id' => $group->id, 'name' => $group->name, 'is_required' => $group->is_required,
                'min_selections' => $group->min_selections, 'max_selections' => $group->max_selections,
                'options' => $group->options->map(fn ($option) => [
                    'id' => $option->id, 'name' => $option->name, 'price' => (int) $option->price,
                    'is_available' => $option->is_available,
                ]),
            ]),
        ]]);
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
