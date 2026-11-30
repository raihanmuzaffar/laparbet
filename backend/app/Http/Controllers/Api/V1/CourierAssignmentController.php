<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierProfile;
use App\Models\DeliveryAssignment;
use App\Services\ChatRoomService;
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

    public function index(Request $request): JsonResponse
    {
        $assignments = $request->user()
            ->deliveryAssignments()
            ->with([
                'order.restaurant:id,name,slug,address,latitude,longitude',
                'order.items',
                'assignedByUser:id,name,email',
            ])
            ->whereIn('status', self::ACTIVE_STATUSES)
            ->latest()
            ->paginate(15);

        return response()->json([
            'message' => 'Daftar tugas pengantaran.',
            'data' => $assignments,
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

    public function complete(Request $request, DeliveryAssignment $assignment): JsonResponse
    {
        $updated = DB::transaction(function () use ($request, $assignment): DeliveryAssignment {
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

            $completedAt = now();

            $locked->update([
                'status' => 'delivered',
                'delivered_at' => $completedAt,
            ]);

            $order->update([
                'status' => 'delivered',
                'completed_at' => $completedAt,
            ]);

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
            ]);
        }, 3);

        return response()->json([
            'message' => 'Pesanan berhasil diselesaikan.',
            'data' => ['assignment' => $updated],
        ]);
    }
}
