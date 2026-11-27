<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class RestaurantOrderController extends Controller
{
    public function index(Request $request, Restaurant $restaurant): JsonResponse
    {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $orders = $restaurant->orders()
            ->with([
                'user:id,name',
                'items',
            ])
            ->latest()
            ->paginate(15);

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
        return $this->changeStatus(
            $request,
            $restaurant,
            $order,
            'pending',
            'rejected',
            'Pesanan berhasil ditolak.',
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
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $updatedOrder = DB::transaction(function () use (
            $restaurant,
            $order
        ): Order {
            $lockedOrder = $restaurant->orders()
                ->lockForUpdate()
                ->findOrFail($order->id);

            abort_unless(
                $lockedOrder->delivery_method === 'pickup',
                409,
                'Aksi ini hanya berlaku untuk pesanan pickup.'
            );

            abort_unless(
                $lockedOrder->status === 'ready_for_pickup',
                409,
                'Pesanan harus berstatus ready_for_pickup untuk diselesaikan.'
            );

            $lockedOrder->update([
                'status' => 'delivered',
                'completed_at' => now(),
            ]);

            return $lockedOrder->fresh()->load([
                'user:id,name',
                'items',
            ]);
        }, 3);

        return response()->json([
            'message' => 'Pesanan pickup berhasil diselesaikan.',
            'data' => [
                'order' => $updatedOrder,
            ],
        ]);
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
        string $message
    ): JsonResponse {
        $restaurant = $this->ownedActiveRestaurant($request, $restaurant);

        $updatedOrder = DB::transaction(function () use (
            $restaurant,
            $order,
            $currentStatus,
            $newStatus
        ): Order {
            $lockedOrder = $restaurant->orders()
                ->lockForUpdate()
                ->findOrFail($order->id);

            abort_unless(
                $lockedOrder->status === $currentStatus,
                409,
                "Pesanan harus berstatus {$currentStatus} untuk melakukan tindakan ini."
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
            ];

            if ($newStatus === 'confirmed') {
                $attributes['confirmed_at'] = now();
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
