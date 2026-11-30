<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\MenuItem;
use App\Models\OrderItem;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;

class RestaurantMenuController extends Controller
{
    private function ownedActiveRestaurant(
        Request $request,
        Restaurant $restaurant
    ): Restaurant {
        $ownedRestaurant = $request->user()
            ->restaurants()
            ->findOrFail($restaurant->id);

        abort_unless(
            $ownedRestaurant->status === 'active',
            409,
            'Restoran harus berstatus aktif untuk mengelola menu.'
        );

        return $ownedRestaurant;
    }

    private function deleteImageIfUnused(string $path, int $exceptMenuItemId): void
    {
        $referencedByMenu = MenuItem::withTrashed()
            ->where('image_path', $path)
            ->whereKeyNot($exceptMenuItemId)
            ->exists();

        $referencedByOrder = OrderItem::query()
            ->where('menu_image_path', $path)
            ->exists();

        if (! $referencedByMenu && ! $referencedByOrder) {
            Storage::disk('s3')->delete($path);
        }
    }

    public function index(
        Request $request,
        Restaurant $restaurant
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $validated = $request->validate([
            'category_id' => [
                'sometimes',
                'integer',
                Rule::exists('menu_categories', 'id')->where('is_active', true),
            ],
            'is_available' => ['sometimes', 'boolean'],
            'q' => ['sometimes', 'string', 'max:100'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $menus = $restaurant->menuItems()
            ->with('category:id,name,slug')
            ->withSum(['orderItems as sold_count' => fn ($query) => $query
                ->whereHas('order', fn ($order) => $order->where('status', 'delivered'))], 'quantity')
            ->when(
                isset($validated['category_id']),
                fn ($query) => $query->where('menu_category_id', $validated['category_id'])
            )
            ->when(
                array_key_exists('is_available', $validated),
                fn ($query) => $query->where('is_available', $validated['is_available'])
            )
            ->when(
                ! empty($validated['q']),
                fn ($query) => $query->whereRaw(
                    'LOWER(name) LIKE ?',
                    ['%'.mb_strtolower($validated['q']).'%']
                )
            )
            ->orderBy('sort_order')
            ->latest()
            ->paginate($validated['per_page'] ?? 20)
            ->withQueryString();

        return response()->json([
            'data' => $menus,
        ]);
    }

    public function store(
        Request $request,
        Restaurant $restaurant
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $validated = $request->validate([
            'menu_category_id' => [
                'required',
                'integer',
                Rule::exists('menu_categories', 'id')->where('is_active', true),
            ],
            'name' => ['required', 'string', 'max:150'],
            'description' => ['nullable', 'string', 'max:5000'],
            'price' => ['required', 'integer', 'min:1', 'max:1000000000'],
            'image' => ['nullable', 'image', 'mimes:jpg,jpeg,png,webp', 'max:5120'],
            'is_available' => ['sometimes', 'boolean'],
            'stock' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:1000000'],
            'preparation_time_minutes' => ['nullable', 'integer', 'min:1', 'max:1440'],
            'sort_order' => ['sometimes', 'integer', 'min:0', 'max:1000000'],
        ]);

        $image = $validated['image'] ?? null;
        unset($validated['image']);

        $imagePath = null;

        if ($image) {
            $imagePath = $image->store(
                "restaurants/{$restaurant->id}/menus",
                's3'
            );

            abort_if($imagePath === false, 500, 'Gagal menyimpan gambar menu.');

            $validated['image_path'] = $imagePath;
        }

        try {
            $menuItem = DB::transaction(
                fn () => $restaurant->menuItems()->create($validated)
            );
        } catch (\Throwable $exception) {
            if ($imagePath) {
                Storage::disk('s3')->delete($imagePath);
            }

            throw $exception;
        }

        $menuItem->load('category:id,name,slug');
        $menuItem->loadSum(['orderItems as sold_count' => fn ($query) => $query
            ->whereHas('order', fn ($order) => $order->where('status', 'delivered'))], 'quantity');

        return response()->json([
            'message' => 'Menu berhasil ditambahkan.',
            'data' => [
                'menu' => $menuItem,
            ],
        ], 201);
    }

    public function show(
        Request $request,
        Restaurant $restaurant,
        MenuItem $menuItem
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $menuItem = $restaurant->menuItems()
            ->with('category:id,name,slug')
            ->with('customizationGroups.options')
            ->withSum(['orderItems as sold_count' => fn ($query) => $query
                ->whereHas('order', fn ($order) => $order->where('status', 'delivered'))], 'quantity')
            ->findOrFail($menuItem->id);

        return response()->json([
            'data' => [
                'menu' => $menuItem,
            ],
        ]);
    }

    public function update(
        Request $request,
        Restaurant $restaurant,
        MenuItem $menuItem
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $menuItem = $restaurant->menuItems()->findOrFail($menuItem->id);

        $validated = $request->validate([
            'menu_category_id' => [
                'sometimes',
                'required',
                'integer',
                Rule::exists('menu_categories', 'id')->where('is_active', true),
            ],
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'description' => ['sometimes', 'nullable', 'string', 'max:5000'],
            'price' => ['sometimes', 'required', 'integer', 'min:1', 'max:1000000000'],
            'image' => ['sometimes', 'nullable', 'image', 'mimes:jpg,jpeg,png,webp', 'max:5120'],
            'is_available' => ['sometimes', 'boolean'],
            'stock' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:1000000'],
            'preparation_time_minutes' => ['sometimes', 'nullable', 'integer', 'min:1', 'max:1440'],
            'sort_order' => ['sometimes', 'integer', 'min:0', 'max:1000000'],
        ]);

        $oldImagePath = $menuItem->image_path;
        $image = $validated['image'] ?? null;
        unset($validated['image']);

        $newImagePath = null;

        if ($image) {
            $newImagePath = $image->store(
                "restaurants/{$restaurant->id}/menus",
                's3'
            );

            abort_if($newImagePath === false, 500, 'Gagal menyimpan gambar menu.');

            $validated['image_path'] = $newImagePath;
        }

        try {
            $updated = DB::transaction(fn () => $menuItem->update($validated));
        } catch (\Throwable $exception) {
            if ($newImagePath) {
                Storage::disk('s3')->delete($newImagePath);
            }

            throw $exception;
        }

        if (! $updated) {
            if ($newImagePath) {
                Storage::disk('s3')->delete($newImagePath);
            }

            abort(500, 'Gagal memperbarui menu.');
        }

        if ($newImagePath && $oldImagePath) {
            $this->deleteImageIfUnused($oldImagePath, $menuItem->id);
        }

        $menuItem->refresh()->load('category:id,name,slug');
        $menuItem->loadSum(['orderItems as sold_count' => fn ($query) => $query
            ->whereHas('order', fn ($order) => $order->where('status', 'delivered'))], 'quantity');

        return response()->json([
            'message' => 'Menu berhasil diperbarui.',
            'data' => [
                'menu' => $menuItem,
            ],
        ]);
    }

    public function destroy(
        Request $request,
        Restaurant $restaurant,
        MenuItem $menuItem
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $menuItem = $restaurant->menuItems()->findOrFail($menuItem->id);
        $menuItem->delete();

        return response()->json([
            'message' => 'Menu berhasil dihapus.',
        ]);
    }
}
