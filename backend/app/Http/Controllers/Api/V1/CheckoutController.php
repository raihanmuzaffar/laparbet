<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Cart;
use App\Models\Order;
use App\Models\Payment;
use App\Services\ChatRoomService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;

class CheckoutController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $request->merge([
            'payment_method' => $request->input('payment_method', 'midtrans'),
        ]);

        $validated = $request->validate([
            'payment_method' => [
                'required',
                'string',
                Rule::in(Payment::METHODS),
            ],
            'carts' => ['required', 'array', 'min:1'],
            'carts.*.cart_id' => [
                'required',
                'integer',
                'distinct',
            ],
            'carts.*.delivery_method' => [
                'required',
                'string',
                Rule::in(Order::DELIVERY_METHODS),
            ],
            'carts.*.recipient_name' => [
                'nullable',
                'string',
                'max:150',
            ],
            'carts.*.recipient_phone' => [
                'nullable',
                'string',
                'max:30',
            ],
            'carts.*.delivery_address' => [
                'nullable',
                'string',
                'max:2000',
            ],
            'carts.*.delivery_latitude' => [
                'nullable',
                'numeric',
                'between:-90,90',
            ],
            'carts.*.delivery_longitude' => [
                'nullable',
                'numeric',
                'between:-180,180',
            ],
            'carts.*.notes' => [
                'nullable',
                'string',
                'max:2000',
            ],
        ]);

        foreach ($validated['carts'] as $index => $data) {
            if ($data['delivery_method'] !== 'pickup') {
                abort_if(
                    empty($data['recipient_name']) ||
                    empty($data['recipient_phone']) ||
                    empty($data['delivery_address']),
                    422,
                    'Nama penerima, nomor telepon, dan alamat wajib diisi untuk pengiriman.'
                );
            }

            abort_if(
                isset($data['delivery_latitude']) !== isset($data['delivery_longitude']),
                422,
                'Koordinat latitude dan longitude harus diisi bersamaan.'
            );
        }

        $checkout = DB::transaction(function () use ($request, $validated) {
            $user = $request->user();

            $cartIds = collect($validated['carts'])
                ->pluck('cart_id')
                ->all();

            $carts = Cart::query()
                ->where('user_id', $user->id)
                ->whereIn('id', $cartIds)
                ->lockForUpdate()
                ->with('restaurant')
                ->get()
                ->keyBy('id');

            abort_if(
                $carts->count() !== count($cartIds),
                404,
                'Satu atau beberapa keranjang tidak ditemukan.'
            );

            $createdOrders = [];

            foreach ($validated['carts'] as $checkoutData) {
                /** @var Cart $cart */
                $cart = $carts->get($checkoutData['cart_id']);

                $restaurant = $cart->restaurant;

                abort_unless(
                    $restaurant && $restaurant->status === 'active',
                    409,
                    'Restoran tidak tersedia.'
                );

                abort_unless(
                    $restaurant->is_open,
                    409,
                    'Restoran sedang tutup: '.$restaurant->name
                );

                $items = $cart->items()
                    ->lockForUpdate()
                    ->with('menuItem.category')
                    ->get();

                abort_if(
                    $items->isEmpty(),
                    422,
                    'Keranjang '.$restaurant->name.' kosong.'
                );

                $subtotal = 0;

                foreach ($items as $item) {
                    $menu = $item->menuItem;

                    abort_unless(
                        $menu &&
                        $menu->restaurant_id === $restaurant->id &&
                        $menu->is_available &&
                        $menu->category?->is_active,
                        409,
                        'Ada menu yang sudah tidak tersedia di restoran '.$restaurant->name.'.'
                    );

                    $subtotal += (int) $menu->price * (int) $item->quantity;
                }

                // Tarif sementara nol sampai aturan biaya ditentukan.
                $deliveryFee = 0;
                $serviceFee = 0;
                $discount = 0;

                $total = $subtotal + $deliveryFee + $serviceFee - $discount;

                $order = $user->orders()->create([
                    'order_number' => 'LB-'.(string) Str::ulid(),
                    'restaurant_id' => $restaurant->id,
                    'status' => 'pending',
                    'delivery_method' => $checkoutData['delivery_method'],
                    'recipient_name' => $checkoutData['recipient_name'] ?? null,
                    'recipient_phone' => $checkoutData['recipient_phone'] ?? null,
                    'delivery_address' => $checkoutData['delivery_method'] === 'pickup'
                        ? null
                        : ($checkoutData['delivery_address'] ?? null),
                    'delivery_latitude' => $checkoutData['delivery_method'] === 'pickup'
                        ? null
                        : ($checkoutData['delivery_latitude'] ?? null),
                    'delivery_longitude' => $checkoutData['delivery_method'] === 'pickup'
                        ? null
                        : ($checkoutData['delivery_longitude'] ?? null),
                    'subtotal' => $subtotal,
                    'delivery_fee' => $deliveryFee,
                    'service_fee' => $serviceFee,
                    'discount' => $discount,
                    'total' => $total,
                    'notes' => $checkoutData['notes'] ?? null,
                ]);

                foreach ($items as $item) {
                    $menu = $item->menuItem;
                    $unitPrice = (int) $menu->price;
                    $quantity = (int) $item->quantity;

                    $order->items()->create([
                        'menu_item_id' => $menu->id,
                        'menu_name' => $menu->name,
                        'menu_image_path' => $menu->image_path,
                        'unit_price' => $unitPrice,
                        'quantity' => $quantity,
                        'subtotal' => $unitPrice * $quantity,
                        'notes' => $item->notes,
                    ]);
                }

                app(ChatRoomService::class)->ensureForOrder($order);

                $createdOrders[] = $order;

                // Hanya keranjang yang berhasil di-checkout yang dihapus.
                $cart->delete();
            }

            $orders = collect($createdOrders);

            $payment = $user->payments()->create([
                'payment_number' => 'LPAY-'.(string) Str::ulid(),
                'payment_method' => $validated['payment_method'],
                'provider' => $validated['payment_method'] === 'midtrans'
                    ? 'midtrans'
                    : null,
                'status' => 'unpaid',
                'amount' => $orders->sum('total'),
                'currency' => 'IDR',
            ]);

            $payment->orders()->attach($orders->pluck('id')->all());

            return [
                'orders' => $orders,
                'payment' => $payment,
            ];
        }, 3);

        $orders = $checkout['orders'];
        $payment = $checkout['payment'];

        $orders->each(fn (Order $order) => $order->load([
            'restaurant:id,name,slug',
            'items',
        ]));

        return response()->json([
            'message' => 'Checkout berhasil. Pesanan berhasil dibuat.',
            'data' => [
                'payment' => [
                    'id' => $payment->id,
                    'payment_number' => $payment->payment_number,
                    'payment_method' => $payment->payment_method,
                    'provider' => $payment->provider,
                    'status' => $payment->status,
                    'amount' => $payment->amount,
                    'currency' => $payment->currency,
                ],
                'orders' => $orders->map(fn (Order $order): array => [
                    'id' => $order->id,
                    'order_number' => $order->order_number,
                    'status' => $order->status,
                    'delivery_method' => $order->delivery_method,
                    'restaurant' => $order->restaurant?->only([
                        'id',
                        'name',
                        'slug',
                    ]),
                    'recipient_name' => $order->recipient_name,
                    'recipient_phone' => $order->recipient_phone,
                    'delivery_address' => $order->delivery_address,
                    'subtotal' => $order->subtotal,
                    'delivery_fee' => $order->delivery_fee,
                    'service_fee' => $order->service_fee,
                    'discount' => $order->discount,
                    'total' => $order->total,
                    'notes' => $order->notes,
                    'items' => $order->items->map(fn ($item): array => $item->only([
                        'id',
                        'menu_item_id',
                        'menu_name',
                        'menu_image_path',
                        'unit_price',
                        'quantity',
                        'subtotal',
                        'notes',
                    ])),
                    'created_at' => $order->created_at,
                ])->values(),
            ],
        ], 201);
    }
}
