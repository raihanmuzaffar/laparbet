<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Restaurant;
use App\Models\Review;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class RestaurantReviewController extends Controller
{
    private function ownedRestaurant(Request $request, Restaurant $restaurant): Restaurant
    {
        return $request->user()
            ->restaurants()
            ->findOrFail($restaurant->id);
    }

    public function index(Request $request, Restaurant $restaurant): JsonResponse
    {
        $restaurant = $this->ownedRestaurant($request, $restaurant);

        $reviews = $restaurant->reviews()
            ->with('user:id,name')
            ->latest()
            ->paginate(20);

        $counts = $restaurant->reviews()
            ->selectRaw('rating, COUNT(*) as total')
            ->groupBy('rating')
            ->pluck('total', 'rating');

        $total = $restaurant->reviews()->count();
        $average = $total > 0
            ? round($restaurant->reviews()->avg('rating'), 1)
            : 0;

        return response()->json([
            'data' => [
                'reviews' => $reviews,
                'summary' => [
                    'average' => $average,
                    'total' => $total,
                    'counts' => [
                        '5' => (int) ($counts[5] ?? 0),
                        '4' => (int) ($counts[4] ?? 0),
                        '3' => (int) ($counts[3] ?? 0),
                        '2' => (int) ($counts[2] ?? 0),
                        '1' => (int) ($counts[1] ?? 0),
                    ],
                ],
            ],
        ]);
    }

    public function reply(
        Request $request,
        Restaurant $restaurant,
        Review $review
    ): JsonResponse {
        $restaurant = $this->ownedRestaurant($request, $restaurant);

        $review = $restaurant->reviews()->findOrFail($review->id);

        $validated = $request->validate([
            'reply' => ['required', 'string', 'min:1', 'max:2000'],
        ]);

        $review->update([
            'reply' => $validated['reply'],
            'replied_at' => now(),
        ]);

        return response()->json([
            'message' => 'Balasan ulasan berhasil disimpan.',
            'data' => [
                'review' => $review->fresh()->load('user:id,name'),
            ],
        ]);
    }
}
