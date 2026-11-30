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
                'deliveryProofs:id,delivery_assignment_id,order_id,mime_type,file_size,uploaded_at,confirmed_at',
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
                'deliveryProofs:id,delivery_assignment_id,order_id,mime_type,file_size,uploaded_at,confirmed_at',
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
