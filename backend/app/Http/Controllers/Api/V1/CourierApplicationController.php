<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierApplication;
use App\Models\Restaurant;
use App\Services\CourierApplicationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Illuminate\Support\Facades\DB;

class CourierApplicationController extends Controller
{
    public function sellerIndex(Request $request, Restaurant $restaurant): JsonResponse
    {
        $this->assertOwner($request, $restaurant);
        $applications = $restaurant->courierApplications()->with('applicant:id,name,email,phone')->latest()->paginate(20);
        return response()->json(['message' => 'Daftar pengajuan kurir.', 'data' => $applications]);
    }

    public function sellerStore(Request $request, Restaurant $restaurant, CourierApplicationService $service): JsonResponse
    {
        $this->assertOwner($request, $restaurant);
        $data = $request->validate([
            'candidate_name' => ['required', 'string', 'max:150'],
            'phone' => ['required', 'string', 'max:30'],
            'email' => ['nullable', 'email:rfc', 'max:255'],
            'address' => ['required', 'string', 'max:2000'],
            'vehicle_type' => ['required', Rule::in(['motorcycle', 'car', 'bicycle'])],
            'vehicle_plate' => ['nullable', 'string', 'max:20'],
            'notes' => ['nullable', 'string', 'max:2000'],
        ]);
        [$application, $token] = $service->create($restaurant, $request->user(), $data);
        return response()->json([
            'message' => 'Pengajuan kurir dibuat dan menunggu onboarding calon kurir.',
            'data' => ['application' => $application, 'onboarding_token' => $token],
        ], 201);
    }

    public function sellerShow(Request $request, Restaurant $restaurant, CourierApplication $application): JsonResponse
    {
        $this->assertOwner($request, $restaurant);
        abort_unless($application->restaurant_id === $restaurant->id, 404);
        return response()->json(['data' => ['application' => $application->load('applicant:id,name,email,phone', 'actor:id,name')]]);
    }

    public function sellerCancel(Request $request, Restaurant $restaurant, CourierApplication $application): JsonResponse
    {
        $this->assertOwner($request, $restaurant);
        abort_unless($application->restaurant_id === $restaurant->id, 404);
        abort_unless($application->status === 'pending', 409, 'Hanya pengajuan pending yang dapat dibatalkan.');
        $updated = DB::transaction(function () use ($application, $restaurant, $request): CourierApplication {
            $locked = CourierApplication::query()->whereKey($application->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->restaurant_id === $restaurant->id && $locked->status === 'pending', 409, 'Pengajuan tidak dapat dibatalkan.');
            $locked->update(['status' => 'cancelled', 'cancelled_at' => now(), 'revoked_at' => now(), 'acted_by' => $request->user()->id, 'activation_token_hash' => null, 'activation_expires_at' => null, 'recovery_token_hash' => null, 'recovery_expires_at' => null]);
            return $locked->fresh();
        });
        return response()->json(['message' => 'Pengajuan kurir dibatalkan.', 'data' => ['application' => $updated]]);
    }

    public function mine(Request $request): JsonResponse
    {
        $applications = CourierApplication::query()->where('applicant_user_id', $request->user()->id)->with('restaurant:id,name')->latest()->get();
        return response()->json(['data' => $applications]);
    }

    public function confirm(Request $request, CourierApplication $application): JsonResponse
    {
        $data = $request->validate([
            'candidate_name' => ['required', 'string', 'max:150'],
            'address' => ['required', 'string', 'max:2000'],
            'vehicle_type' => ['required', Rule::in(['motorcycle', 'car', 'bicycle'])],
            'vehicle_plate' => ['nullable', 'string', 'max:20'],
        ]);
        $updated = DB::transaction(function () use ($application, $request, $data): CourierApplication {
            $locked = CourierApplication::query()->whereKey($application->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->applicant_user_id === $request->user()->id, 404);
            abort_unless($locked->status === 'pending', 409, 'Pengajuan sudah tidak dapat diperbarui.');
            $locked->update([...$data, 'candidate_confirmed_at' => now()]);
            return $locked->fresh('restaurant:id,name');
        });
        return response()->json(['message' => 'Data kurir dikonfirmasi.', 'data' => ['application' => $updated]]);
    }

    public function claim(Request $request, CourierApplicationService $service): JsonResponse
    {
        $data = $request->validate([
            'token' => ['required', 'string', 'size:64', 'regex:/^[A-Za-z0-9]+$/'],
            'phone' => ['required', 'string', 'max:30'],
            'candidate_name' => ['required', 'string', 'max:150'],
            'email' => ['required', 'email:rfc', 'max:255'],
        ]);
        $application = CourierApplication::query()->where('invitation_token_hash', hash('sha256', $data['token']))->first();
        abort_unless($application, 404, 'Kode onboarding tidak valid atau sudah tidak berlaku.');
        [$user, $recoveryToken] = $service->claim($application, $data);
        return response()->json([
            'message' => 'Onboarding kurir berhasil. Pengajuan menunggu verifikasi.',
            'data' => [
                'application' => $application->fresh(['restaurant:id,name']),
                'user' => $user,
                'token' => $user->createToken('laparbet-mobile')->plainTextToken,
                'token_type' => 'Bearer',
                'recovery_token' => $recoveryToken,
            ],
        ], 201);
    }

    public function resume(Request $request, CourierApplicationService $service): JsonResponse
    {
        $data = $request->validate([
            'recovery_token' => ['required', 'string', 'size:64', 'regex:/^[A-Za-z0-9]+$/'],
        ]);
        [$application, $user] = $service->resumeWithToken($data['recovery_token']);
        return response()->json([
            'message' => 'Sesi pengajuan kurir dipulihkan.',
            'data' => [
                'application' => $application,
                'user' => $user,
                'token' => $user->createToken('laparbet-mobile')->plainTextToken,
                'token_type' => 'Bearer',
            ],
        ]);
    }

    public function activate(Request $request, CourierApplication $application, CourierApplicationService $service): JsonResponse
    {
        $data = $request->validate([
            'password' => ['nullable', 'string', 'min:10', 'confirmed'],
            'activation_token' => ['required', 'string', 'size:64', 'regex:/^[A-Za-z0-9]+$/'],
        ]);
        [, $user] = $service->activateWithToken($application, $request->user('sanctum'), $data['activation_token'], $data['password'] ?? null);
        $user = $user->fresh();
        return response()->json(['message' => 'Akun kurir berhasil diaktifkan.', 'data' => ['user' => $user, 'token' => $user->createToken('laparbet-mobile')->plainTextToken, 'token_type' => 'Bearer']], 201);
    }

    public function claimExisting(Request $request, CourierApplicationService $service): JsonResponse
    {
        $data = $request->validate([
            'token' => ['required', 'string', 'size:64', 'regex:/^[A-Za-z0-9]+$/'],
            'phone' => ['required', 'string', 'max:30'],
        ]);
        $application = CourierApplication::query()
            ->where('invitation_token_hash', hash('sha256', $data['token']))
            ->first();
        abort_unless($application, 404, 'Kode onboarding tidak valid atau sudah tidak berlaku.');
        $claimed = $service->claimForAuthenticatedUser($application, $request->user(), $data);

        return response()->json([
            'message' => 'Pengajuan kurir berhasil terhubung ke akun.',
            'data' => ['application' => $claimed],
        ]);
    }

    public function adminIndex(Request $request): JsonResponse
    {
        $data = $request->validate(['status' => ['sometimes', Rule::in(CourierApplication::STATUSES)], 'search' => ['nullable', 'string', 'max:100']]);
        $rows = CourierApplication::query()->with(['restaurant:id,name', 'applicant:id,name,email,phone'])
            ->when($data['status'] ?? null, fn ($query, $status) => $query->where('status', $status))
            ->when($data['search'] ?? null, fn ($query, $search) => $query->where(function ($q) use ($search) { $term = '%'.mb_strtolower($search).'%'; $q->whereRaw('LOWER(candidate_name) LIKE ?', [$term])->orWhere('phone', 'like', '%'.$search.'%'); }))
            ->latest()->paginate(20);
        return response()->json(['data' => $rows]);
    }

    public function adminApprove(Request $request, CourierApplication $application, CourierApplicationService $service): JsonResponse
    {
        [$updated, $activationToken] = $service->approve($application, $request->user());
        return response()->json(['message' => 'Pengajuan kurir disetujui.', 'data' => ['application' => $updated, 'activation_token' => $activationToken]]);
    }

    public function adminReject(Request $request, CourierApplication $application, CourierApplicationService $service): JsonResponse
    {
        $data = $request->validate(['reason' => ['required', 'string', 'min:5', 'max:2000']]);
        return response()->json(['message' => 'Pengajuan kurir ditolak.', 'data' => ['application' => $service->reject($application, $request->user(), $data['reason'])]]);
    }

    private function assertOwner(Request $request, Restaurant $restaurant): void
    {
        abort_unless($restaurant->user_id === $request->user()->id, 404);
    }
}
