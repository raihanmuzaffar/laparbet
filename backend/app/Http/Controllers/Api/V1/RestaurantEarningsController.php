<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Payout;
use App\Models\Restaurant;
use App\Services\Restaurants\SellerEarningsService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class RestaurantEarningsController extends Controller
{
    public function __construct(
        private readonly SellerEarningsService $earnings,
    ) {}

    private function ownedRestaurant(Request $request, Restaurant $restaurant): Restaurant
    {
        return $request->user()
            ->restaurants()
            ->findOrFail($restaurant->id);
    }

    public function summary(Request $request, Restaurant $restaurant): JsonResponse
    {
        $restaurant = $this->ownedRestaurant($request, $restaurant);

        return response()->json([
            'data' => $this->earnings->summary($restaurant),
        ]);
    }

    public function withdraw(Request $request, Restaurant $restaurant): JsonResponse
    {
        $restaurant = $this->ownedRestaurant($request, $restaurant);

        // Extract idempotency key dari header atau body
        $headerKey = $request->header('Idempotency-Key');
        $bodyKey = $request->input('idempotency_key');

        // Validasi konflik antara header dan body
        if ($headerKey && $bodyKey && $headerKey !== $bodyKey) {
            return response()->json([
                'message' => 'Header Idempotency-Key dan body idempotency_key berbeda.',
                'errors' => [
                    'idempotency_key' => ['Header dan body tidak sesuai.'],
                ],
            ], 422);
        }

        $idempotencyKey = $headerKey ?? $bodyKey;

        // Validasi key panjangnya terlebih dahulu
        if (!$idempotencyKey) {
            return response()->json([
                'errors' => [
                    'idempotency_key' => ['Idempotency key wajib diisi dari header atau body.'],
                ],
            ], 422);
        }

        if (strlen($idempotencyKey) < 8 || strlen($idempotencyKey) > 128) {
            return response()->json([
                'errors' => [
                    'idempotency_key' => ['Idempotency key harus 8-128 karakter.'],
                ],
            ], 422);
        }

        if (!preg_match('/^[A-Za-z0-9][A-Za-z0-9._-]{7,127}$/', $idempotencyKey)) {
            return response()->json([
                'errors' => [
                    'idempotency_key' => ['Format idempotency key tidak valid.'],
                ],
            ], 422);
        }

        $isReplay = false;

        try {
            $payout = DB::transaction(function () use ($request, $restaurant, $idempotencyKey, &$isReplay) {
                $lockedRestaurant = Restaurant::query()
                    ->lockForUpdate()
                    ->findOrFail($restaurant->id);

                // A used key is compared before amount validation, status, and balance.
                $existingPayout = $lockedRestaurant->payouts()
                    ->where('idempotency_key', $idempotencyKey)
                    ->first();

                if ($existingPayout) {
                    $requestedAmount = filter_var($request->input('amount'), FILTER_VALIDATE_INT);

                    if ($requestedAmount !== false && $requestedAmount === (int) $existingPayout->amount) {
                        $isReplay = true;

                        return $existingPayout;
                    }

                    abort(409, 'Idempotency key sudah digunakan untuk nominal berbeda.');
                }

                $validated = $request->validate([
                    'amount' => [
                        'required',
                        'integer',
                        'min:'.SellerEarningsService::MINIMUM_PAYOUT,
                        'max:1000000000',
                    ],
                ]);

                abort_unless(
                    $lockedRestaurant->status === 'active',
                    409,
                    'Restoran tidak aktif. Pengajuan pencairan ditahan sampai ditinjau admin.'
                );

                $available = $this->earnings->availableBalance($lockedRestaurant);

                if ($validated['amount'] > $available) {
                    throw ValidationException::withMessages([
                        'amount' => 'Saldo yang bisa dicairkan tidak mencukupi.',
                    ]);
                }

                return $lockedRestaurant->payouts()->create([
                    'amount' => $validated['amount'],
                    'idempotency_key' => $idempotencyKey,
                    'status' => 'pending',
                    'requested_at' => now(),
                ]);
            }, 3);
        } catch (QueryException $exception) {
            if (! $this->isPayoutIdempotencyUniqueViolation($exception)) {
                throw $exception;
            }

            // DB::transaction has rolled back before this catch; query on a clean transaction.
            $payout = Payout::query()
                ->where('restaurant_id', $restaurant->id)
                ->where('idempotency_key', $idempotencyKey)
                ->first();

            if (! $payout) {
                throw $exception;
            }

            $requestedAmount = filter_var($request->input('amount'), FILTER_VALIDATE_INT);

            if ($requestedAmount === false || $requestedAmount !== (int) $payout->amount) {
                abort(409, 'Idempotency key sudah digunakan untuk nominal berbeda.');
            }

            $isReplay = true;
        }

        $statusCode = $isReplay ? 200 : 201;

        return response()->json([
            'message' => $isReplay
                ? 'Permintaan pencairan dengan key yang sama sudah pernah diproses.'
                : 'Permintaan pencairan saldo berhasil dikirim.',
            'data' => [
                'payout' => $payout,
                'idempotent_replay' => $isReplay,
            ],
        ], $statusCode);
    }

    private function isPayoutIdempotencyUniqueViolation(QueryException $exception): bool
    {
        $sqlState = $exception->errorInfo[0] ?? (string) $exception->getCode();
        $message = $exception->getMessage();

        if ($sqlState === '23505') {
            return str_contains($message, 'idx_payouts_restaurant_idempotency');
        }

        // SQLite is used by some local test runs; limit matching to this exact column pair.
        return $sqlState === '23000'
            && str_contains($message, 'UNIQUE constraint failed: payouts.restaurant_id, payouts.idempotency_key');
    }
}
