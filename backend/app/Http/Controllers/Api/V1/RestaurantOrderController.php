<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\MenuItem;
use App\Models\Order;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class RestaurantOrderController extends Controller
{
    public function index(Request $request, Restaurant $restaurant): JsonResponse
    {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $validated = $request->validate([
            'status' => ['sometimes', 'string', Rule::in(Order::STATUSES)],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $orders = $restaurant->orders()
            ->with([
                'user:id,name',
                'items',
            ])
            ->when(
                isset($validated['status']),
                fn ($query) => $query->where('status', $validated['status'])
            )
            ->latest()
            ->paginate($validated['per_page'] ?? 15)
            ->withQueryString();

        return response()->json([
            'message' => 'Daftar pesanan restoran.',
            'data' => $orders,
        ]);
    }

    public function show(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $order = $restaurant->orders()
            ->with([
                'user:id,name',
                'items',
            ])
            ->findOrFail($order->id);

        return response()->json([
            'message' => 'Detail pesanan.',
            'data' => [
                'order' => $order,
            ],
        ]);
    }

    public function confirm(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'pending',
            'confirmed',
            'Pesanan berhasil diterima.',
        );
    }

    public function reject(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        $validated = $request->validate([
            'reason' => ['nullable', 'string', 'max:500'],
        ]);

        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'pending',
            'rejected',
            'Pesanan berhasil ditolak.',
            ['rejection_reason' => $validated['reason'] ?? null],
        );
    }

    public function preparing(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'confirmed',
            'preparing',
            'Pesanan mulai disiapkan.',
        );
    }

    public function ready(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'preparing',
            'ready_for_pickup',
            'Pesanan siap diambil.',
        );
    }

    public function pickupComplete(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'ready_for_pickup',
            'delivered',
            'Pesanan pickup berhasil diselesaikan.',
            requiredDeliveryMethod: 'pickup',
            deliveryMethodError: 'Aksi ini hanya berlaku untuk pesanan pickup.',
            statusError: 'Pesanan harus berstatus ready_for_pickup untuk diselesaikan.',
        );
    }

    public function startDelivery(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'ready_for_pickup',
            'on_the_way',
            'Pesanan sedang diantar oleh warung.',
            requiredDeliveryMethod: 'restaurant_delivery',
            deliveryMethodError: 'Aksi ini hanya berlaku untuk pesanan diantar warung.',
            statusError: 'Pesanan harus berstatus ready_for_pickup untuk memulai pengantaran.',
        );
    }

    public function deliveryComplete(
        Request $request,
        Restaurant $restaurant,
        Order $order
    ): JsonResponse {
        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'on_the_way',
            'delivered',
            'Pesanan diantar warung berhasil diselesaikan.',
            requiredDeliveryMethod: 'restaurant_delivery',
            deliveryMethodError: 'Aksi ini hanya berlaku untuk pesanan diantar warung.',
            statusError: 'Pesanan harus berstatus on_the_way untuk diselesaikan.',
        );
    }

    private function restoreStock(Order $order): void
    {
        $order->load('items');

        foreach ($order->items as $item) {
            if (! $item->menu_item_id) {
                continue;
            }

            $menu = MenuItem::withTrashed()
                ->whereKey($item->menu_item_id)
                ->lockForUpdate()
                ->first();

            if ($menu && $menu->stock !== null) {
                $menu->increment('stock', (int) $item->quantity);
            }
        }
    }

    private function ownedActiveRestaurant(
        Request $request,
        Restaurant $restaurant
    ): Restaurant {
        $restaurant = $request->user()
            ->restaurants()
            ->findOrFail($restaurant->id);

        abort_unless(
            $restaurant->status === 'active',
            409,
            'Restoran tidak aktif dan tidak dapat mengelola pesanan.'
        );

        return $restaurant;
    }

    private function changeStatus(
        Request $request,
        Restaurant $restaurant,
        Order $order,
        string $currentStatus,
        string $newStatus,
        string $message,
        array $extraAttributes = [],
        ?string $requiredDeliveryMethod = null,
        ?string $deliveryMethodError = null,
        ?string $statusError = null,
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $updatedOrder = DB::transaction(function () use (
            $restaurant,
            $order,
            $currentStatus,
            $newStatus,
            $extraAttributes,
            $requiredDeliveryMethod,
            $deliveryMethodError,
            $statusError
        ): Order {
            $lockedOrder = $restaurant->orders()
                ->lockForUpdate()
                ->findOrFail($order->id);

            if ($requiredDeliveryMethod !== null) {
                abort_unless(
                    $lockedOrder->delivery_method === $requiredDeliveryMethod,
                    409,
                    $deliveryMethodError ?? 'Metode pengiriman pesanan tidak sesuai.'
                );
            }

            abort_unless(
                $lockedOrder->status === $currentStatus,
                409,
                $statusError ?? "Pesanan harus berstatus {$currentStatus} untuk melakukan tindakan ini."
            );

            if ($newStatus === 'confirmed') {
                $payment = $lockedOrder->payments()
                    ->lockForUpdate()
                    ->first();

                abort_if(
                    $payment
                        && $payment->payment_method === 'midtrans'
                        && $payment->status !== 'paid',
                    409,
                    'Pesanan hanya dapat diterima setelah pembayaran online terverifikasi.'
                );
            }

            $attributes = [
                'status' => $newStatus,
                ...$extraAttributes,
            ];

            if ($newStatus === 'confirmed') {
                $attributes['confirmed_at'] = now();
            }

            if ($newStatus === 'delivered') {
                $attributes['completed_at'] = now();
            }

            if ($newStatus === 'rejected') {
                $this->restoreStock($lockedOrder);
            }

            $lockedOrder->update($attributes);

            return $lockedOrder->fresh()->load([
                'user:id,name',
                'items',
            ]);
        }, 3);

        return response()->json([
            'message' => $message,
            'data' => [
                'order' => $updatedOrder,
            ],
        ]);
    }
}
