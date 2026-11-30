<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierProfile;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class CourierProfileController extends Controller
{
    public function show(Request $request): JsonResponse
    {
        $profile = $request->user()->courierProfile()->first();

        return response()->json([
            'data' => [
                'user' => $request->user()->only(['id', 'name', 'email']),
                'courier_profile' => $profile,
            ],
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'vehicle_type' => [
                'required',
                'string',
                Rule::in(CourierProfile::VEHICLE_TYPES),
            ],
            'vehicle_plate' => ['nullable', 'string', 'max:20'],
        ]);

        if ($request->user()->courierProfile()->exists()) {
            return response()->json([
                'message' => 'Profil kurir sudah tersedia.',
            ], 409);
        }

        abort_unless($request->user()->hasRole('courier'), 403, 'Akun belum diaktifkan sebagai kurir.');

        $profile = $request->user()->courierProfile()->create([
            ...$validated,
            'availability_status' => 'offline',
            'is_verified' => false,
        ]);

        return response()->json([
            'message' => 'Profil kurir berhasil dibuat dan menunggu verifikasi admin.',
            'data' => [
                'courier_profile' => $profile,
            ],
        ], 201);
    }

    public function update(Request $request): JsonResponse
    {
        $profile = $request->user()
            ->courierProfile()
            ->firstOrFail();

        $validated = $request->validate([
            'vehicle_type' => [
                'sometimes',
                'required',
                'string',
                Rule::in(CourierProfile::VEHICLE_TYPES),
            ],
            'vehicle_plate' => ['sometimes', 'nullable', 'string', 'max:20'],
        ]);

        $profile->update($validated);

        return response()->json([
            'message' => 'Profil kendaraan berhasil diperbarui.',
            'data' => [
                'courier_profile' => $profile->fresh(),
            ],
        ]);
    }

    public function updateAvailability(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'availability_status' => [
                'required',
                'string',
                Rule::in(['available', 'offline']),
            ],
        ]);

        $profile = DB::transaction(function () use ($request, $validated): CourierProfile {
            $profile = $request->user()
                ->courierProfile()
                ->lockForUpdate()
                ->firstOrFail();

            $status = $validated['availability_status'];

            if ($status === 'available' && ! $profile->is_verified) {
                abort(403, 'Profil kurir belum diverifikasi admin.');
            }

            if ($status === 'offline') {
                $hasActiveAssignment = $request->user()
                    ->deliveryAssignments()
                    ->whereIn('status', [
                        'offered',
                        'accepted',
                        'picked_up',
                        'on_the_way',
                    ])
                    ->exists();

                if ($hasActiveAssignment) {
                    abort(409, 'Kurir tidak dapat offline selama masih memiliki pengantaran aktif.');
                }
            }

            $profile->update([
                'availability_status' => $status,
            ]);

            return $profile->fresh();
        });

        return response()->json([
            'message' => 'Status ketersediaan kurir berhasil diperbarui.',
            'data' => [
                'courier_profile' => $profile,
            ],
        ]);
    }
}
