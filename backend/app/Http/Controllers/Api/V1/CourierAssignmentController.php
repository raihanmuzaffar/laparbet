<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierProfile;
use App\Models\DeliveryAssignment;
use App\Services\ChatRoomService;
use App\Services\CourierEarningsService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CourierAssignmentController extends Controller
{
    private const ACTIVE_STATUSES = [
        'offered',
        'accepted',
        'picked_up',
        'on_the_way',
    ];

    private const HISTORY_STATUSES = [
        'delivered',
        'rejected',
        'cancelled',
    ];

    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'scope' => ['sometimes', 'in:active,history,all'],
            'status' => ['sometimes', 'in:offered,accepted,picked_up,on_the_way,delivered,rejected,cancelled'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);
        $scope = $validated['scope'] ?? 'active';
        $statuses = match ($scope) {
            'history' => self::HISTORY_STATUSES,
            'all' => array_values(array_unique([...self::ACTIVE_STATUSES, ...self::HISTORY_STATUSES])),
            default => self::ACTIVE_STATUSES,
        };
        if (isset($validated['status'])) {
            $statuses = [$validated['status']];
        }
        $assignments = $request->user()
            ->deliveryAssignments()
            ->with([
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.user:id,name,email',
                'order.items',
                'assignedByUser:id,name,email',
                'proof',
            ])
            ->whereIn('status', $statuses)
            ->latest()
            ->paginate($validated['per_page'] ?? 15);

        return response()->json([
            'message' => 'Daftar tugas pengantaran.',
            'data' => $assignments,
        ]);
    }

    public function summary(Request $request): JsonResponse
    {
        $user = $request->user();
        $today = now()->startOfDay();
        $assignments = $user->deliveryAssignments();

        return response()->json([
            'message' => 'Ringkasan kurir.',
            'data' => [
                'user' => $user->only(['id', 'name', 'email']),
                'courier_profile' => $user->courierProfile()->first(),
                'active_count' => (clone $assignments)->whereIn('status', self::ACTIVE_STATUSES)->count(),
                'offered_count' => (clone $assignments)->where('status', 'offered')->count(),
                'completed_today' => (clone $assignments)->where('status', 'delivered')->where('delivered_at', '>=', $today)->count(),
                'recent_activity' => (clone $assignments)
                    ->with(['order.restaurant:id,name', 'order.user:id,name'])
                    ->whereIn('status', [...self::ACTIVE_STATUSES, ...self::HISTORY_STATUSES])
                    ->latest('updated_at')
                    ->limit(5)
                    ->get(),
            ],
        ]);
    }

    public function accept(Request $request, DeliveryAssignment $assignment): JsonResponse
    {
        $updated = DB::transaction(function () use ($request, $assignment): DeliveryAssignment {
            $locked = DeliveryAssignment::query()
                ->whereKey($assignment->id)
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($locked->courier_id === $request->user()->id, 404);
            abort_unless($locked->status === 'offered', 409, 'Tawaran ini sudah tidak aktif.');

            $profile = CourierProfile::query()
                ->where('user_id', $request->user()->id)
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($profile->is_verified, 403, 'Profil kurir belum diverifikasi.');
            abort_unless($profile->availability_status === 'busy', 409, 'Status ketersediaan kurir tidak valid.');

            $locked->update([
                'status' => 'accepted',
                'accepted_at' => now(),
            ]);

            $chatRoomService = app(ChatRoomService::class);
            $chatRoom = $chatRoomService->ensureForOrder(
                $locked->order()->firstOrFail()
            );

            $chatRoomService->addParticipant(
                $chatRoom,
                $request->user(),
                'courier',
            );

            return $locked->fresh()->load([
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.items',
            ]);
        }, 3);

        return response()->json([
            'message' => 'Tawaran pengantaran berhasil diterima.',
            'data' => ['assignment' => $updated],
        ]);
    }

    public function reject(Request $request, DeliveryAssignment $assignment): JsonResponse
    {
        $updated = DB::transaction(function () use ($request, $assignment): DeliveryAssignment {
            $locked = DeliveryAssignment::query()
                ->whereKey($assignment->id)
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($locked->courier_id === $request->user()->id, 404);
            abort_unless($locked->status === 'offered', 409, 'Tawaran ini sudah tidak aktif.');

            $profile = CourierProfile::query()
                ->where('user_id', $request->user()->id)
                ->lockForUpdate()
                ->firstOrFail();

            $locked->update([
                'status' => 'rejected',
                'rejected_at' => now(),
            ]);

            $hasOtherActiveAssignment = $request->user()
                ->deliveryAssignments()
                ->whereIn('status', self::ACTIVE_STATUSES)
                ->exists();

            if (! $hasOtherActiveAssignment && $profile->is_verified) {
                $profile->update(['availability_status' => 'available']);
            }

            return $locked->fresh()->load([
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.items',
            ]);
        }, 3);

        return response()->json([
            'message' => 'Tawaran pengantaran ditolak.',
            'data' => ['assignment' => $updated],
        ]);
    }

    public function pickup(Request $request, DeliveryAssignment $assignment): JsonResponse
    {
        $updated = DB::transaction(function () use ($request, $assignment): DeliveryAssignment {
            $locked = DeliveryAssignment::query()
                ->whereKey($assignment->id)
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($locked->courier_id === $request->user()->id, 404);
            abort_unless($locked->status === 'accepted', 409, 'Penugasan belum diterima atau sudah diproses.');

            $order = $locked->order()
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($order->delivery_method === 'platform_courier', 409);
            abort_unless($order->status === 'ready_for_pickup', 409, 'Pesanan belum siap diambil.');

            $locked->update([
                'status' => 'picked_up',
                'picked_up_at' => now(),
            ]);

            $order->update([
                'status' => 'picked_up',
            ]);

            return $locked->fresh()->load([
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.items',
            ]);
        }, 3);

        return response()->json([
            'message' => 'Pesanan berhasil diambil dari restoran.',
            'data' => ['assignment' => $updated],
        ]);
    }

    public function startDelivery(Request $request, DeliveryAssignment $assignment): JsonResponse
    {
        $updated = DB::transaction(function () use ($request, $assignment): DeliveryAssignment {
            $locked = DeliveryAssignment::query()
                ->whereKey($assignment->id)
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($locked->courier_id === $request->user()->id, 404);
            abort_unless($locked->status === 'picked_up', 409, 'Pesanan belum diambil atau sudah diproses.');

            $order = $locked->order()
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($order->delivery_method === 'platform_courier', 409);
            abort_unless($order->status === 'picked_up', 409, 'Status pesanan belum sesuai untuk memulai pengantaran.');

            $locked->update([
                'status' => 'on_the_way',
            ]);

            $order->update([
                'status' => 'on_the_way',
            ]);

            return $locked->fresh()->load([
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.items',
            ]);
        }, 3);

        return response()->json([
            'message' => 'Pengantaran sedang berlangsung.',
            'data' => ['assignment' => $updated],
        ]);
    }

    public function complete(Request $request, DeliveryAssignment $assignment, CourierEarningsService $earnings): JsonResponse
    {
        $updated = DB::transaction(function () use ($request, $assignment, $earnings): DeliveryAssignment {
            $locked = DeliveryAssignment::query()
                ->whereKey($assignment->id)
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($locked->courier_id === $request->user()->id, 404);
            abort_unless($locked->status === 'on_the_way', 409, 'Pesanan belum dalam proses pengantaran.');

            $order = $locked->order()
                ->lockForUpdate()
                ->firstOrFail();

            abort_unless($order->delivery_method === 'platform_courier', 409);
            abort_unless($order->status === 'on_the_way', 409, 'Status pesanan belum sesuai untuk diselesaikan.');

            $profile = CourierProfile::query()
                ->where('user_id', $request->user()->id)
                ->lockForUpdate()
                ->firstOrFail();

            $proof = $locked->proof()->lockForUpdate()->first();
            abort_unless($proof, 422, 'Bukti pengantaran wajib diunggah sebelum pesanan diselesaikan.');

            $completedAt = now();

            $locked->update([
                'status' => 'delivered',
                'delivered_at' => $completedAt,
            ]);

            $order->update([
                'status' => 'delivered',
                'completed_at' => $completedAt,
            ]);
            $proof->update(['confirmed_at' => $completedAt]);
            $earnings->createForDelivered($locked);

            $hasOtherActiveAssignment = $request->user()
                ->deliveryAssignments()
                ->whereIn('status', self::ACTIVE_STATUSES)
                ->exists();

            if (! $hasOtherActiveAssignment && $profile->is_verified) {
                $profile->update([
                    'availability_status' => 'available',
                ]);
            }

            return $locked->fresh()->load([
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.items',
                'proof',
                'earning',
            ]);
        }, 3);

        return response()->json([
            'message' => 'Pesanan berhasil diselesaikan.',
            'data' => ['assignment' => $updated],
        ]);
    }
}
