<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Cart;
use App\Models\CartItem;
use App\Models\MenuItem;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CartController extends Controller
{
    private function cartData(Cart $cart): array
    {
        $cart->load([
            'restaurant:id,name,slug,is_open',
            'items.menuItem:id,restaurant_id,name,price,image_path,is_available',
            'items.menuItem.category:id,name,slug',
        ]);

        abort_unless($cart->restaurant, 404, 'Restoran tidak ditemukan.');

        $items = $cart->items
            ->filter(fn (CartItem $item): bool => $item->menuItem !== null)
            ->values()
            ->map(function (CartItem $item): array {
                $menu = $item->menuItem;
                $unitPrice = (int) $menu->price;

                return [
                    'id' => $item->id,
                    'menu_item_id' => $menu->id,
                    'name' => $menu->name,
                    'image_path' => $menu->image_path,
                    'category' => $menu->category?->only(['id', 'name', 'slug']),
                    'unit_price' => $unitPrice,
                    'quantity' => $item->quantity,
                    'notes' => $item->notes,
                    'subtotal' => $unitPrice * $item->quantity,
                ];
            });

        return [
            'id' => $cart->id,
            'restaurant' => $cart->restaurant->only([
                'id',
                'name',
                'slug',
                'is_open',
            ]),
            'items' => $items,
            'total_items' => $items->sum('quantity'),
            'subtotal' => $items->sum('subtotal'),
        ];
    }

    public function index(Request $request): JsonResponse
    {
        $carts = $request->user()
            ->carts()
            ->with('restaurant:id,name,slug,is_open')
            ->with('items.menuItem:id,restaurant_id,name,price,image_path,is_available')
            ->with('items.menuItem.category:id,name,slug')
            ->latest()
            ->get();

        return response()->json([
            'data' => [
                'carts' => $carts->map(
                    fn (Cart $cart): array => $this->cartData($cart)
                )->values(),
            ],
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'menu_item_id' => ['required', 'integer', 'exists:menu_items,id'],
            'quantity' => ['sometimes', 'integer', 'min:1', 'max:99'],
            'notes' => ['sometimes', 'nullable', 'string', 'max:1000'],
        ]);

        $menuItem = MenuItem::query()
            ->with('restaurant:id,name,status,is_open')
            ->findOrFail($validated['menu_item_id']);

        abort_unless(
            $menuItem->restaurant->status === 'active',
            409,
            'Restoran tidak tersedia.'
        );

        abort_unless(
            $menuItem->is_available && $menuItem->category()->where('is_active', true)->exists(),
            409,
            'Menu sedang tidak tersedia.'
        );

        $quantity = $validated['quantity'] ?? 1;

        $cart = DB::transaction(function () use ($request, $menuItem, $validated, $quantity): Cart {
            $cart = $request->user()->carts()->firstOrCreate([
                'restaurant_id' => $menuItem->restaurant_id,
            ]);

            $item = $cart->items()
                ->where('menu_item_id', $menuItem->id)
                ->lockForUpdate()
                ->first();

            if ($item) {
                abort_if(
                    $item->quantity + $quantity > 99,
                    422,
                    'Jumlah menu dalam keranjang maksimal 99.'
                );

                $item->quantity += $quantity;

                if (array_key_exists('notes', $validated)) {
                    $item->notes = $validated['notes'];
                }

                $item->save();
            } else {
                $cart->items()->create([
                    'menu_item_id' => $menuItem->id,
                    'quantity' => $quantity,
                    'notes' => $validated['notes'] ?? null,
                ]);
            }

            return $cart;
        });

        return response()->json([
            'message' => 'Menu berhasil ditambahkan ke keranjang.',
            'data' => [
                'cart' => $this->cartData($cart),
            ],
        ], 201);
    }

    public function update(Request $request, CartItem $cartItem): JsonResponse
    {
        $validated = $request->validate([
            'quantity' => ['sometimes', 'required', 'integer', 'min:1', 'max:99'],
            'notes' => ['sometimes', 'nullable', 'string', 'max:1000'],
        ]);

        abort_if($validated === [], 422, 'Tidak ada perubahan yang dikirim.');

        $cart = $request->user()->carts()
            ->whereKey($cartItem->cart_id)
            ->firstOrFail();

        $ownedItem = $cart->items()->findOrFail($cartItem->id);
        $ownedItem->update($validated);

        return response()->json([
            'message' => 'Keranjang berhasil diperbarui.',
            'data' => [
                'cart' => $this->cartData($cart->refresh()),
            ],
        ]);
    }

    public function destroy(Request $request, CartItem $cartItem): JsonResponse
    {
        $cart = $request->user()->carts()
            ->whereKey($cartItem->cart_id)
            ->firstOrFail();

        $cart->items()->findOrFail($cartItem->id)->delete();

        if (! $cart->items()->exists()) {
            $cart->delete();
        }

        return response()->json([
            'message' => 'Item keranjang berhasil dihapus.',
        ]);
    }

    public function clear(Request $request): JsonResponse
    {
        $request->user()->carts()->delete();

        return response()->json([
            'message' => 'Semua keranjang berhasil dikosongkan.',
        ]);
    }
}
