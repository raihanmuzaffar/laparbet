<?php

namespace App\Services;

use App\Models\CourierApplication;
use App\Models\CourierProfile;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;
use Illuminate\Database\QueryException;

class CourierApplicationService
{
    public function create(Restaurant $restaurant, User $seller, array $data): array
    {
        abort_unless($restaurant->user_id === $seller->id, 404);
        abort_unless($restaurant->status === 'active', 409, 'Restoran belum aktif.');

        $phone = self::normalizePhone($data['phone']);
        self::assertValidPhone($phone);
        abort_if($seller->phone !== null && self::normalizePhone($seller->phone) === $phone, 422, 'Seller tidak dapat mendaftarkan dirinya sebagai kurir.');
        $token = Str::random(64);

        try {
            $application = DB::transaction(function () use ($restaurant, $data, $phone, $token): CourierApplication {
            $duplicate = CourierApplication::query()
                ->where('restaurant_id', $restaurant->id)
                ->where('phone', $phone)
                ->whereIn('status', ['pending', 'approved'])
                ->lockForUpdate()
                ->exists();
            abort_if($duplicate, 409, 'Nomor telepon sudah terdaftar pada restoran ini.');

            return CourierApplication::query()->create([
                'restaurant_id' => $restaurant->id,
                'applicant_user_id' => null,
                'candidate_name' => $data['candidate_name'],
                'phone' => $phone,
                'email' => $data['email'] ?? null,
                'address' => $data['address'],
                'vehicle_type' => $data['vehicle_type'],
                'vehicle_plate' => $data['vehicle_plate'] ?? null,
                'notes' => $data['notes'] ?? null,
                'status' => 'pending',
                'invitation_token_hash' => hash('sha256', $token),
                'expires_at' => now()->addHours(24),
            ]);
            }, 3);
        } catch (QueryException $exception) {
            if (self::isUniqueViolation($exception)) {
                abort(409, 'Nomor telepon sudah terdaftar pada restoran ini.');
            }
            throw $exception;
        }

        return [$application->load('restaurant:id,name'), $application->invitation_token_hash ? $token : null];
    }

    public function claim(CourierApplication $application, array $data): array
    {
        return DB::transaction(function () use ($application, $data): array {
            $locked = CourierApplication::query()->whereKey($application->id)->lockForUpdate()->firstOrFail();
            abort_unless(
                $locked->status === 'pending'
                && $locked->applicant_user_id === null
                && $locked->invitation_token_hash !== null
                && $locked->revoked_at === null
                && $locked->expires_at?->isFuture()
                && hash_equals($locked->invitation_token_hash, hash('sha256', $data['token']))
                && self::normalizePhone($data['phone']) === $locked->phone,
                404,
                'Kode onboarding tidak valid atau sudah tidak berlaku.'
            );

            $email = strtolower($data['email']);
            $user = User::query()->where('email', $email)->lockForUpdate()->first();
            abort_if($user || User::query()->where('phone', $locked->phone)->exists(), 409, 'Masuk ke akun yang sudah ada lalu klaim undangan kurir.');
            $user = User::query()->create([
                'name' => $data['candidate_name'],
                'email' => $email,
                'phone' => $locked->phone,
                'password' => Str::random(96),
            ]);

            // Recovery token lets a provisional applicant open a new session
            // after logout/token revocation without repeating the claim.
            $recoveryToken = Str::random(64);
            $locked->update([
                'applicant_user_id' => $user->id,
                'email' => $user->email,
                'candidate_name' => $user->name,
                'invitation_token_hash' => null,
                'recovery_token_hash' => hash('sha256', $recoveryToken),
                'recovery_expires_at' => now()->addDays(30),
                'claimed_at' => now(),
                'candidate_confirmed_at' => now(),
            ]);

            return [$user, $recoveryToken];
        }, 3);
    }

    public function resumeWithToken(string $recoveryToken): array
    {
        return DB::transaction(function () use ($recoveryToken): array {
            $locked = CourierApplication::query()
                ->where('recovery_token_hash', hash('sha256', $recoveryToken))
                ->lockForUpdate()
                ->first();

            abort_unless(
                $locked
                && $locked->applicant_user_id !== null
                && in_array($locked->status, ['pending', 'approved'], true)
                && $locked->activated_at === null
                && $locked->revoked_at === null
                && $locked->recovery_expires_at?->isFuture(),
                404,
                'Sesi pengajuan tidak ditemukan atau sudah kedaluwarsa.'
            );

            $user = User::query()->whereKey($locked->applicant_user_id)->lockForUpdate()->firstOrFail();

            return [$locked->fresh(['restaurant:id,name', 'applicant:id,name,email,phone']), $user];
        }, 3);
    }

    public function activateWithToken(CourierApplication $application, ?User $authenticatedUser, string $token, ?string $password): array
    {
        return DB::transaction(function () use ($application, $authenticatedUser, $token, $password): array {
            $locked = CourierApplication::query()->whereKey($application->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->status === 'approved' && $locked->candidate_confirmed_at !== null, 409, 'Pengajuan belum disetujui atau belum dikonfirmasi.');
            abort_unless($locked->applicant_user_id !== null, 409, 'Pengajuan belum terhubung ke akun.');
            abort_unless($locked->activated_at === null && $locked->activation_token_hash !== null && $locked->activation_expires_at?->isFuture() && hash_equals($locked->activation_token_hash, hash('sha256', $token)), 404, 'Token aktivasi tidak valid atau sudah kedaluwarsa.');
            $user = User::query()->whereKey($locked->applicant_user_id)->lockForUpdate()->firstOrFail();
            abort_unless($user->phone === $locked->phone, 409, 'Nomor telepon akun tidak cocok.');
            $existingAccount = $user->hasRole('customer', 'seller', 'restaurant', 'admin', 'courier');
            if ($existingAccount) {
                abort_unless($authenticatedUser?->id === $user->id, 404, 'Masuk ke akun pemilik undangan untuk mengaktifkan akses kurir.');
            } else {
                abort_unless(is_string($password) && strlen($password) >= 10, 422, 'Password baru wajib diisi.');
                $user->update(['password' => $password]);
            }
            $user->assignRole('courier');
            CourierProfile::query()->updateOrCreate(['user_id' => $user->id], [
                'vehicle_type' => $locked->vehicle_type,
                'vehicle_plate' => $locked->vehicle_plate,
                'availability_status' => 'offline',
                'is_verified' => true,
                'verified_at' => now(),
            ]);
            $locked->update([
                'activated_at' => now(),
                'activation_token_hash' => null,
                'activation_expires_at' => null,
                'recovery_token_hash' => null,
                'recovery_expires_at' => null,
            ]);
            return [$locked->fresh(['restaurant:id,name', 'applicant:id,name,email,phone']), $user];
        }, 3);
    }

    public function claimForAuthenticatedUser(CourierApplication $application, User $user, array $data): CourierApplication
    {
        return DB::transaction(function () use ($application, $user, $data): CourierApplication {
            $locked = CourierApplication::query()->whereKey($application->id)->lockForUpdate()->firstOrFail();
            abort_unless(
                $locked->status === 'pending'
                && $locked->applicant_user_id === null
                && $locked->invitation_token_hash !== null
                && $locked->revoked_at === null
                && $locked->expires_at?->isFuture()
                && hash_equals($locked->invitation_token_hash, hash('sha256', $data['token']))
                && self::normalizePhone($data['phone']) === $locked->phone
                && $user->phone === $locked->phone,
                404,
                'Kode onboarding tidak valid atau sudah tidak berlaku.'
            );
            $locked->update([
                'applicant_user_id' => $user->id,
                'email' => $user->email,
                'candidate_name' => $user->name,
                'invitation_token_hash' => null,
                'claimed_at' => now(),
                'candidate_confirmed_at' => now(),
            ]);
            return $locked->fresh(['restaurant:id,name', 'applicant:id,name,email,phone']);
        }, 3);
    }

    public function approve(CourierApplication $application, User $admin): array
    {
        return DB::transaction(function () use ($application, $admin): array {
            $locked = CourierApplication::query()->with('applicant')->whereKey($application->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->restaurant()->where('status', 'active')->where('user_id', '!=', $admin->id)->exists(), 403, 'Admin tidak dapat menyetujui pengajuan dari restorannya sendiri atau restoran nonaktif.');
            abort_unless($locked->status === 'pending', 409, 'Status pengajuan tidak dapat disetujui.');
            abort_unless($locked->applicant_user_id !== null, 409, 'Calon kurir belum menyelesaikan onboarding.');
            abort_unless($locked->candidate_confirmed_at !== null, 409, 'Calon kurir belum mengonfirmasi data.');

            $activationToken = Str::random(64);
            $locked->update([
                'status' => 'approved',
                'approved_at' => now(),
                'acted_by' => $admin->id,
                'rejection_reason' => null,
                'activation_token_hash' => hash('sha256', $activationToken),
                'activation_expires_at' => now()->addDay(),
            ]);

            return [$locked->fresh(['restaurant:id,name', 'applicant:id,name,email,phone']), $activationToken];
        }, 3);
    }

    public function reject(CourierApplication $application, User $admin, string $reason): CourierApplication
    {
        return DB::transaction(function () use ($application, $admin, $reason): CourierApplication {
            $locked = CourierApplication::query()->whereKey($application->id)->lockForUpdate()->firstOrFail();
            abort_unless($locked->status === 'pending', 409, 'Status pengajuan tidak dapat ditolak.');
            $locked->update([
                'status' => 'rejected',
                'rejection_reason' => $reason,
                'rejected_at' => now(),
                'revoked_at' => now(),
                'acted_by' => $admin->id,
                'activation_token_hash' => null,
                'activation_expires_at' => null,
                'recovery_token_hash' => null,
                'recovery_expires_at' => null,
            ]);
            return $locked->fresh(['restaurant:id,name', 'applicant:id,name,email,phone']);
        }, 3);
    }

    public static function normalizePhone(string $phone): string
    {
        $value = preg_replace('/[^0-9+]/', '', trim($phone)) ?? '';
        if (str_starts_with($value, '+62')) return '0'.substr($value, 3);
        if (str_starts_with($value, '62')) return '0'.substr($value, 2);
        return $value;
    }

    public static function assertValidPhone(string $phone): void
    {
        if (! preg_match('/^0[0-9]{9,14}$/', $phone)) {
            throw ValidationException::withMessages(['phone' => ['Nomor telepon tidak valid.']]);
        }
    }

    private static function isUniqueViolation(QueryException $exception): bool
    {
        return in_array((string) $exception->getCode(), ['23000', '23505'], true);
    }
}
