<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class OrderController extends Controller
{
    public function index(Request $request, Restaurant $restaurant): JsonResponse
    {
        $restaurant = $this->ownedRestaurant($request, $restaurant);

        $orders = $restaurant->orders()
            ->with(['user:id,name', 'items'])
            ->latest()
            ->paginate(15);

        return response()->json([
            'message' => 'Daftar pesanan restoran.',
            'data' => $orders,
        ]);
    }

    public function show(Request $request, Restaurant $restaurant, Order $order): JsonResponse
    {
        $restaurant = $this->ownedRestaurant($request, $restaurant);

        $order = $restaurant->orders()
            ->with(['user:id,name', 'items'])
            ->findOrFail($order->id);

        return response()->json([
            'message' => 'Detail pesanan.',
            'data' => [
                'order' => $order,
            ],
        ]);
    }

    public function confirm(Request $request, Restaurant $restaurant, Order $order): JsonResponse
    {
        return $this->transition(
            $request,
            $restaurant,
            $order,
            'pending',
            'confirmed',
            'confirmed_at'
        );
    }

    public function reject(Request $request, Restaurant $restaurant, Order $order): JsonResponse
    {
        return $this->transition(
            $request,
            $restaurant,
            $order,
            'pending',
            'rejected'
        );
    }

    public function preparing(Request $request, Restaurant $restaurant, Order $order): JsonResponse
    {
        return $this->transition(
            $request,
            $restaurant,
            $order,
            'confirmed',
            'preparing'
        );
    }

    public function ready(Request $request, Restaurant $restaurant, Order $order): JsonResponse
    {
        return $this->transition(
            $request,
            $restaurant,
            $order,
            'preparing',
            'ready_for_pickup'
        );
    }

    private function transition(
        Request $request,
        Restaurant $restaurant,
        Order $order,
        string $expectedStatus,
        string $newStatus,
        ?string $timestamp = null
    ): JsonResponse {
        $restaurant = $this->ownedRestaurant($request, $restaurant);

        $order = DB::transaction(function () use (
            $restaurant,
            $order,
            $expectedStatus,
            $newStatus,
            $timestamp
        ): Order {
            $lockedOrder = $restaurant->orders()
                ->lockForUpdate()
                ->findOrFail($order->id);

            abort_unless(
                $lockedOrder->status === $expectedStatus,
                409,
                "Pesanan tidak dapat diubah dari status {$lockedOrder->status} menjadi {$newStatus}."
            );

            $changes = ['status' => $newStatus];

            if ($timestamp !== null) {
                $changes[$timestamp] = now();
            }

            $lockedOrder->update($changes);

            return $lockedOrder->fresh()
                ->load(['user:id,name', 'items']);
        });

        return response()->json([
            'message' => 'Status pesanan berhasil diperbarui.',
            'data' => [
                'order' => $order,
            ],
        ]);
    }

    private function ownedRestaurant(Request $request, Restaurant $restaurant): Restaurant
    {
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
}
