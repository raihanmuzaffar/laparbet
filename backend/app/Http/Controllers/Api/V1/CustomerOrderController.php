<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Order;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class CustomerOrderController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $orders = $request->user()
            ->orders()
            ->with([
                'restaurant:id,name,slug,logo_path',
                'items',
            ])
            ->latest()
            ->paginate(15);

        return response()->json([
            'message' => 'Riwayat pesanan berhasil diambil.',
            'data' => $orders,
        ]);
    }

    public function show(Request $request, Order $order): JsonResponse
    {
        $order = $request->user()
            ->orders()
            ->with([
                'restaurant:id,name,slug,logo_path',
                'items',
            ])
            ->findOrFail($order->id);

        return response()->json([
            'message' => 'Detail pesanan berhasil diambil.',
            'data' => [
                'order' => $order,
            ],
        ]);
    }
}
