<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierProfile;
use App\Models\CourierApplication;
use App\Models\Order;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class AdminCourierController extends Controller
{
    private const ACTIVE_ASSIGNMENT_STATUSES = [
        'accepted',
        'picked_up',
        'on_the_way',
    ];

    private const BLOCKING_ASSIGNMENT_STATUSES = [
        'offered',
        'accepted',
        'picked_up',
        'on_the_way',
    ];

    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'verification_status' => ['sometimes', 'in:pending,verified'],
            'search' => ['nullable', 'string', 'max:100'],
        ]);

        $couriers = User::query()
            ->select(['id', 'name', 'email', 'created_at'])
            ->whereHas('roles', fn ($query) => $query->where('slug', 'courier'))
            ->whereHas('courierProfile')
            ->with('courierProfile:id,user_id,vehicle_type,vehicle_plate,availability_status,is_verified,verified_at')
            ->when(
                ($validated['verification_status'] ?? null) === 'pending',
                fn ($query) => $query->whereHas(
                    'courierProfile',
                    fn ($profile) => $profile->where('is_verified', false)
                )
            )
            ->when(
                ($validated['verification_status'] ?? null) === 'verified',
                fn ($query) => $query->whereHas(
                    'courierProfile',
                    fn ($profile) => $profile->where('is_verified', true)
                )
            )
            ->when($validated['search'] ?? null, function ($query, string $search): void {
                $term = '%'.mb_strtolower($search).'%';

                $query->where(function ($subquery) use ($term): void {
                    $subquery
                        ->whereRaw('LOWER(name) LIKE ?', [$term])
                        ->orWhereRaw('LOWER(email) LIKE ?', [$term]);
                });
            })
            ->latest()
            ->paginate(15);

        return response()->json([
            'message' => 'Daftar kurir.',
            'data' => $couriers,
        ]);
    }

    public function show(User $courier): JsonResponse
    {
        abort_unless($courier->hasRole('courier'), 404);

        $courier->load('courierProfile');

        $activeDeliveryCount = $courier->deliveryAssignments()
            ->whereIn('status', self::ACTIVE_ASSIGNMENT_STATUSES)
            ->count();

        return response()->json([
            'message' => 'Detail kurir.',
            'data' => [
                'courier' => [
                    'id' => $courier->id,
                    'name' => $courier->name,
                    'email' => $courier->email,
                    'created_at' => $courier->created_at,
                    'courier_profile' => $courier->courierProfile,
                    'active_delivery_count' => $activeDeliveryCount,
                ],
            ],
        ]);
    }

    public function verify(User $courier): JsonResponse
    {
        abort_unless($courier->hasRole('courier'), 404);

        $profile = DB::transaction(function () use ($courier): CourierProfile {
            $profile = CourierProfile::query()
                ->where('user_id', $courier->id)
                ->lockForUpdate()
                ->firstOrFail();

            $profile->update([
                'is_verified' => true,
                'verified_at' => now(),
            ]);

            return $profile->fresh();
        });

        return response()->json([
            'message' => 'Kurir berhasil diverifikasi.',
            'data' => [
                'courier_profile' => $profile,
            ],
        ]);
    }

    public function revoke(User $courier): JsonResponse
    {
        abort_unless($courier->hasRole('courier'), 404);

        $profile = DB::transaction(function () use ($courier): CourierProfile {
            $profile = CourierProfile::query()
                ->where('user_id', $courier->id)
                ->lockForUpdate()
                ->firstOrFail();

            $hasActiveDelivery = $courier->deliveryAssignments()
                ->whereIn('status', self::ACTIVE_ASSIGNMENT_STATUSES)
                ->exists();

            abort_if(
                $hasActiveDelivery,
                409,
                'Verifikasi tidak dapat dicabut selama kurir memiliki pengantaran aktif.'
            );

            $courier->deliveryAssignments()
                ->where('status', 'offered')
                ->update([
                    'status' => 'cancelled',
                    'cancelled_at' => now(),
                    'updated_at' => now(),
                ]);

            $profile->update([
                'is_verified' => false,
                'verified_at' => null,
                'availability_status' => 'offline',
            ]);

            return $profile->fresh();
        });

        return response()->json([
            'message' => 'Verifikasi kurir berhasil dicabut.',
            'data' => [
                'courier_profile' => $profile,
            ],
        ]);
    }

    public function deliveryOrders(): JsonResponse
    {
        $orders = Order::query()
            ->with([
                'user:id,name,email',
                'restaurant:id,name,slug,address,latitude,longitude',
                'items',
            ])
            ->where('status', 'ready_for_pickup')
            ->where('delivery_method', 'platform_courier')
            ->whereDoesntHave(
                'deliveryAssignments',
                fn ($query) => $query->whereIn('status', self::BLOCKING_ASSIGNMENT_STATUSES)
            )
            ->latest()
            ->paginate(15);

        return response()->json([
            'message' => 'Daftar pesanan yang membutuhkan kurir platform.',
            'data' => $orders,
        ]);
    }

    public function assignCourier(Request $request, Order $order): JsonResponse
    {
        $validated = $request->validate([
            'courier_id' => ['required', 'integer', 'exists:users,id'],
            'notes' => ['nullable', 'string', 'max:1000'],
        ]);

        $assignment = DB::transaction(function () use ($request, $order, $validated) {
            $lockedOrder = Order::query()
                ->whereKey($order->id)
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless(
                $lockedOrder->delivery_method === 'platform_courier',
                422,
                'Pesanan ini tidak menggunakan kurir platform.'
            );

            abort_unless(
                $lockedOrder->status === 'ready_for_pickup',
                409,
                'Pesanan belum siap diambil.'
            );

            abort_unless(
                $lockedOrder->restaurant()->where('status', 'active')->exists(),
                409,
                'Restoran pesanan tidak aktif.'
            );

            $hasActiveAssignment = $lockedOrder->deliveryAssignments()
                ->whereIn('status', self::BLOCKING_ASSIGNMENT_STATUSES)
                ->exists();

            abort_if(
                $hasActiveAssignment,
                409,
                'Pesanan sudah memiliki penugasan kurir aktif.'
            );

            $courier = User::query()
                ->whereKey($validated['courier_id'])
                ->whereHas('roles', fn ($query) => $query->where('slug', 'courier'))
                ->first();

            abort_unless($courier, 422, 'Pengguna yang dipilih bukan kurir.');

            $profile = CourierProfile::query()
                ->where('user_id', $courier->id)
                ->lockForUpdate()
                ->first();

            abort_unless($profile, 422, 'Profil kurir belum tersedia.');

            abort_unless(
                $profile->is_verified,
                422,
                'Kurir belum diverifikasi admin.'
            );

            abort_unless(
                $profile->availability_status === 'available',
                409,
                'Kurir tidak sedang tersedia.'
            );

            abort_unless(
                CourierApplication::query()
                    ->where('restaurant_id', $lockedOrder->restaurant_id)
                    ->where('applicant_user_id', $courier->id)
                    ->where('status', 'approved')
                    ->exists(),
                403,
                'Kurir belum memiliki hubungan aktif dengan restoran pesanan ini.'
            );

            $courierHasActiveAssignment = $courier->deliveryAssignments()
                ->whereIn('status', self::BLOCKING_ASSIGNMENT_STATUSES)
                ->exists();

            abort_if(
                $courierHasActiveAssignment,
                409,
                'Kurir sudah memiliki penugasan aktif.'
            );

            $assignment = $lockedOrder->deliveryAssignments()->create([
                'courier_id' => $courier->id,
                'assigned_by' => $request->user()->id,
                'status' => 'offered',
                'assigned_at' => now(),
                'notes' => $validated['notes'] ?? null,
            ]);

            $profile->update([
                'availability_status' => 'busy',
            ]);

            return $assignment->load([
                'courier:id,name,email',
                'assignedByUser:id,name,email',
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.items',
            ]);
        }, 3);

        return response()->json([
            'message' => 'Kurir berhasil ditugaskan. Menunggu konfirmasi kurir.',
            'data' => [
                'assignment' => $assignment,
            ],
        ], 201);
    }
}
