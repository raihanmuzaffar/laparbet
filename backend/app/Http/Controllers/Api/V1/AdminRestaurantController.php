<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Restaurant;
use App\Notifications\RestaurantApplicationStatus;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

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

    public function approve(Restaurant $restaurant): JsonResponse
    {
        $restaurant = DB::transaction(function () use ($restaurant): Restaurant {
            $restaurant = Restaurant::query()
                ->lockForUpdate()
                ->findOrFail($restaurant->id);

            abort_unless(
                $restaurant->status === 'pending',
                409,
                'Hanya pengajuan berstatus pending yang dapat disetujui.'
            );

            $restaurant->update([
                'status' => 'active',
                'verified_at' => now(),
                'rejection_reason' => null,
            ]);

            $restaurant->user->assignRole('restaurant');
            $restaurant->user->notify(new RestaurantApplicationStatus(
                status: 'approved',
                restaurantId: $restaurant->id,
                restaurantName: $restaurant->name,
            ));

            return $restaurant->fresh()->load('user:id,name,email');
        });

        return response()->json([
            'message' => 'Pengajuan restoran berhasil disetujui.',
            'data' => [
                'restaurant' => $restaurant,
            ],
        ]);
    }

    public function reject(Request $request, Restaurant $restaurant): JsonResponse
    {
        $validated = $request->validate([
            'reason' => ['required', 'string', 'min:5', 'max:2000'],
        ]);

        $restaurant = DB::transaction(function () use ($restaurant, $validated): Restaurant {
            $restaurant = Restaurant::query()
                ->lockForUpdate()
                ->findOrFail($restaurant->id);

            abort_unless(
                $restaurant->status === 'pending',
                409,
                'Hanya pengajuan berstatus pending yang dapat ditolak.'
            );

            $restaurant->update([
                'status' => 'rejected',
                'verified_at' => null,
                'rejection_reason' => $validated['reason'],
                'is_open' => false,
            ]);

            $restaurant->user->notify(new RestaurantApplicationStatus(
                status: 'rejected',
                restaurantId: $restaurant->id,
                restaurantName: $restaurant->name,
                rejectionReason: $validated['reason'],
            ));

            return $restaurant->fresh()->load('user:id,name,email');
        });

        return response()->json([
            'message' => 'Pengajuan restoran berhasil ditolak.',
            'data' => [
                'restaurant' => $restaurant,
            ],
        ]);
    }
}
