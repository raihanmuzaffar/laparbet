<?php

namespace App\Services\Restaurants;

use App\Models\Restaurant;
use App\Notifications\RestaurantApplicationStatus;
use Illuminate\Support\Facades\DB;
use Symfony\Component\HttpKernel\Exception\ConflictHttpException;

class RestaurantApplicationService
{
    public function approve(Restaurant $restaurant): Restaurant
    {
        return DB::transaction(function () use ($restaurant): Restaurant {
            $restaurant = Restaurant::query()
                ->lockForUpdate()
                ->findOrFail($restaurant->id);

            if ($restaurant->status !== 'pending') {
                throw new ConflictHttpException(
                    'Hanya pengajuan berstatus pending yang dapat disetujui.'
                );
            }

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
    }

    public function reject(Restaurant $restaurant, string $reason): Restaurant
    {
        return DB::transaction(function () use ($restaurant, $reason): Restaurant {
            $restaurant = Restaurant::query()
                ->lockForUpdate()
                ->findOrFail($restaurant->id);

            if ($restaurant->status !== 'pending') {
                throw new ConflictHttpException(
                    'Hanya pengajuan berstatus pending yang dapat ditolak.'
                );
            }

            $restaurant->update([
                'status' => 'rejected',
                'verified_at' => null,
                'rejection_reason' => $reason,
                'is_open' => false,
            ]);

            $restaurant->user->notify(new RestaurantApplicationStatus(
                status: 'rejected',
                restaurantId: $restaurant->id,
                restaurantName: $restaurant->name,
                rejectionReason: $reason,
            ));

            return $restaurant->fresh()->load('user:id,name,email');
        });
    }
}
