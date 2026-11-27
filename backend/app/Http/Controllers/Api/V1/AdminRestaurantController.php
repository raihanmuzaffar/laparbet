<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Restaurant;
use App\Services\Restaurants\RestaurantApplicationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminRestaurantController extends Controller
{
    public function index(): JsonResponse
    {
        $restaurants = Restaurant::query()
            ->with('user:id,name,email')
            ->where('status', 'pending')
            ->latest()
            ->paginate(15);

        return response()->json([
            'message' => 'Daftar pengajuan restoran.',
            'data' => $restaurants,
        ]);
    }

    public function approve(
        Restaurant $restaurant,
        RestaurantApplicationService $service
    ): JsonResponse {
        $restaurant = $service->approve($restaurant);

        return response()->json([
            'message' => 'Pengajuan restoran berhasil disetujui.',
            'data' => [
                'restaurant' => $restaurant,
            ],
        ]);
    }

    public function reject(
        Request $request,
        Restaurant $restaurant,
        RestaurantApplicationService $service
    ): JsonResponse {
        $validated = $request->validate([
            'reason' => ['required', 'string', 'min:5', 'max:2000'],
        ]);

        $restaurant = $service->reject(
            $restaurant,
            $validated['reason']
        );

        return response()->json([
            'message' => 'Pengajuan restoran berhasil ditolak.',
            'data' => [
                'restaurant' => $restaurant,
            ],
        ]);
    }
}
