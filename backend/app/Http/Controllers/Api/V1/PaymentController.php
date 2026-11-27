<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Payment;
use App\Models\PaymentAttempt;
use App\Services\Payments\MidtransService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;
use Throwable;

class PaymentController extends Controller
{
    public function initialize(
        Request $request,
        Payment $payment,
        MidtransService $midtrans
    ): JsonResponse {
        $ownedPayment = $request->user()
            ->payments()
            ->findOrFail($payment->id);

        if ($ownedPayment->payment_method !== 'midtrans') {
            return response()->json([
                'message' => 'Pembayaran ini tidak menggunakan Midtrans.',
            ], 422);
        }

        if (in_array($ownedPayment->status, ['paid', 'cancelled', 'refunded'], true)) {
            return response()->json([
                'message' => 'Pembayaran ini tidak dapat diinisialisasi kembali.',
            ], 409);
        }

        // Attempt yang melewati masa berlaku lokal wajib diverifikasi
        // ke Midtrans sebelum attempt baru dibuat.
        $lastAttempt = $ownedPayment->attempts()
            ->latest('attempt_number')
            ->first();

        if (
            $lastAttempt
            && $lastAttempt->status === 'pending'
            && $lastAttempt->expires_at
            && $lastAttempt->expires_at->isPast()
        ) {
            try {
                $gateway = $midtrans->getTransactionStatus(
                    $lastAttempt->provider_order_id
                );
            } catch (Throwable $exception) {
                report($exception);

                return response()->json([
                    'message' => 'Status attempt sebelumnya belum dapat diverifikasi. Attempt baru belum dibuat.',
                    'data' => [
                        'payment_status' => $ownedPayment->fresh()->status,
                        'attempt_status' => $lastAttempt->fresh()->status,
                    ],
                ], $exception->getCode() === 404 ? 409 : 502);
            }

            $gatewayStatus = strtolower(
                (string) ($gateway->transaction_status ?? '')
            );
            $fraudStatus = strtolower(
                (string) ($gateway->fraud_status ?? '')
            );

            $terminal = match ($gatewayStatus) {
                'deny' => ['attempt' => 'failed', 'payment' => 'failed'],
                'expire' => ['attempt' => 'expired', 'payment' => 'expired'],
                'cancel' => ['attempt' => 'cancelled', 'payment' => 'pending'],
                default => null,
            };

            if ($gatewayStatus === 'settlement' || (
                $gatewayStatus === 'capture' && $fraudStatus === 'accept'
            )) {
                DB::transaction(function () use (
                    $ownedPayment,
                    $lastAttempt,
                    $gateway
                ): void {
                    $lockedPayment = Payment::query()
                        ->whereKey($ownedPayment->id)
                        ->lockForUpdate()
                        ->firstOrFail();

                    $lockedAttempt = PaymentAttempt::query()
                        ->whereKey($lastAttempt->id)
                        ->where('payment_id', $lockedPayment->id)
                        ->lockForUpdate()
                        ->firstOrFail();

                    $lockedAttempt->update([
                        'status' => 'paid',
                        'paid_at' => now(),
                        'failed_at' => null,
                        'expired_at' => null,
                        'provider_transaction_id' => $gateway->transaction_id ?? $lockedAttempt->provider_transaction_id,
                        'gateway_response_code' => $gateway->status_code ?? null,
                        'gateway_response' => (array) $gateway,
                    ]);

                    $lockedPayment->flagDuplicateSettlement($lockedAttempt);

                    if ($lockedPayment->status === 'refunded') {
                        $lockedPayment->flagLateSettlementAfterRefund($lockedAttempt);

                        return;
                    }

                    $lockedPayment->update([
                        'status' => 'paid',
                        'paid_at' => now(),
                        'failed_at' => null,
                        'expired_at' => null,
                        'cancelled_at' => null,
                    ]);
                }, 3);

                $currentPaymentStatus = $ownedPayment->fresh()->status;
                $currentAttemptStatus = $lastAttempt->fresh()->status;

                return response()->json([
                    'message' => $currentPaymentStatus === 'refunded'
                        ? 'Settlement diterima setelah refund. Pembayaran memerlukan rekonsiliasi manual.'
                        : 'Pembayaran sudah berhasil. Attempt baru tidak diperlukan.',
                    'data' => [
                        'payment_status' => $currentPaymentStatus,
                        'attempt_status' => $currentAttemptStatus,
                        'gateway_status' => $gatewayStatus,
                        'reconciliation_required' => $currentPaymentStatus === 'refunded',
                    ],
                ], 409);
            }

            if ($terminal === null) {
                return response()->json([
                    'message' => 'Transaksi sebelumnya belum berstatus terminal. Attempt baru belum dibuat.',
                    'data' => [
                        'payment_status' => $ownedPayment->fresh()->status,
                        'attempt_status' => $lastAttempt->fresh()->status,
                        'gateway_status' => $gatewayStatus ?: 'unknown',
                    ],
                ], 409);
            }

            DB::transaction(function () use (
                $ownedPayment,
                $lastAttempt,
                $gateway,
                $terminal
            ): void {
                $lockedPayment = Payment::query()
                    ->whereKey($ownedPayment->id)
                    ->lockForUpdate()
                    ->firstOrFail();

                if (in_array($lockedPayment->status, ['paid', 'refunded'], true)) {
                    return;
                }

                $lockedAttempt = PaymentAttempt::query()
                    ->whereKey($lastAttempt->id)
                    ->where('payment_id', $lockedPayment->id)
                    ->lockForUpdate()
                    ->firstOrFail();

                if ($lockedAttempt->status !== 'pending') {
                    return;
                }

                $attemptUpdates = [
                    'status' => $terminal['attempt'],
                    'gateway_response_code' => $gateway->status_code ?? null,
                    'gateway_response' => (array) $gateway,
                ];

                if ($terminal['attempt'] === 'failed') {
                    $attemptUpdates['failed_at'] = now();
                } elseif ($terminal['attempt'] === 'expired') {
                    $attemptUpdates['expired_at'] = now();
                }

                $lockedAttempt->update($attemptUpdates);

                $paymentUpdates = [
                    'status' => $terminal['payment'],
                ];

                if ($terminal['payment'] === 'failed') {
                    $paymentUpdates['failed_at'] = now();
                } elseif ($terminal['payment'] === 'expired') {
                    $paymentUpdates['expired_at'] = now();
                } elseif ($terminal['payment'] === 'cancelled') {
                    $paymentUpdates['cancelled_at'] = now();
                }

                $lockedPayment->update($paymentUpdates);
            }, 3);
        }

        $result = DB::transaction(function () use ($ownedPayment): array {
            $lockedPayment = Payment::query()
                ->whereKey($ownedPayment->id)
                ->lockForUpdate()
                ->firstOrFail();

            if (in_array($lockedPayment->status, ['paid', 'cancelled', 'refunded'], true)) {
                return [
                    'error' => 'Pembayaran ini tidak dapat diinisialisasi kembali.',
                    'status' => 409,
                ];
            }

            $lastAttempt = $lockedPayment->attempts()
                ->latest('attempt_number')
                ->lockForUpdate()
                ->first();

            if ($lastAttempt && $lastAttempt->status === 'pending') {
                if ($lastAttempt->snap_token && $lastAttempt->redirect_url) {
                    return [
                        'attempt' => $lastAttempt,
                        'reused' => true,
                    ];
                }

                return [
                    'error' => 'Inisialisasi pembayaran sedang diproses. Silakan periksa status pembayaran terlebih dahulu.',
                    'status' => 409,
                ];
            }

            $attemptNumber = ((int) $lockedPayment->attempts()
                ->max('attempt_number')) + 1;

            $attempt = $lockedPayment->attempts()->create([
                'attempt_number' => $attemptNumber,
                'provider' => 'midtrans',
                'provider_order_id' => $lockedPayment->payment_number.'-A'.$attemptNumber,
                'idempotency_key' => (string) Str::uuid(),
                'status' => 'pending',
                'expires_at' => now()->addHours(24),
            ]);

            $lockedPayment->update([
                'status' => 'pending',
                'provider' => 'midtrans',
                'expires_at' => $attempt->expires_at,
                'failed_at' => null,
                'expired_at' => null,
                'cancelled_at' => null,
            ]);

            return [
                'attempt' => $attempt,
                'reused' => false,
            ];
        }, 3);

        if (isset($result['error'])) {
            return response()->json([
                'message' => $result['error'],
            ], $result['status']);
        }

        /** @var PaymentAttempt $attempt */
        $attempt = $result['attempt'];

        if (! $result['reused']) {
            try {
                $snap = $midtrans->createSnapTransaction(
                    $ownedPayment->fresh(),
                    $attempt
                );

                $attempt->update([
                    'snap_token' => $snap['token'],
                    'redirect_url' => $snap['redirect_url'],
                ]);
            } catch (Throwable $exception) {
                report($exception);

                return response()->json([
                    'message' => 'Status inisialisasi pembayaran belum dapat dipastikan. Silakan periksa kembali beberapa saat lagi.',
                ], 502);
            }
        }

        return response()->json([
            'message' => 'Pembayaran berhasil diinisialisasi.',
            'data' => [
                'payment_id' => $ownedPayment->id,
                'payment_number' => $ownedPayment->payment_number,
                'payment_status' => 'pending',
                'attempt' => [
                    'id' => $attempt->id,
                    'attempt_number' => $attempt->attempt_number,
                    'status' => $attempt->status,
                    'snap_token' => $attempt->snap_token,
                    'redirect_url' => $attempt->redirect_url,
                    'expires_at' => $attempt->expires_at,
                ],
                'reused' => $result['reused'],
            ],
        ]);
    }

    public function status(
        Request $request,
        Payment $payment,
        MidtransService $midtrans
    ): JsonResponse {
        $ownedPayment = $request->user()
            ->payments()
            ->findOrFail($payment->id);

        if ($ownedPayment->payment_method !== 'midtrans') {
            return response()->json([
                'message' => 'Pembayaran ini tidak menggunakan Midtrans.',
            ], 422);
        }

        if (in_array($ownedPayment->status, ['paid', 'refunded'], true)) {
            return response()->json([
                'data' => [
                    'payment_status' => $ownedPayment->status,
                    'attempt_status' => $ownedPayment->attempts()
                        ->latest('attempt_number')->value('status'),
                    'gateway_status' => null,
                ],
            ]);
        }

        $attempt = $ownedPayment->attempts()
            ->where('provider', 'midtrans')
            ->latest('attempt_number')
            ->first();

        if (! $attempt) {
            return response()->json([
                'data' => [
                    'payment_status' => $ownedPayment->status,
                    'attempt_status' => null,
                    'gateway_status' => null,
                ],
            ]);
        }

        try {
            $gateway = $midtrans->getTransactionStatus(
                $attempt->provider_order_id
            );
        } catch (Throwable $exception) {
            // 404 dapat terjadi ketika Snap belum memiliki transaksi
            // yang dapat dibaca melalui Get Status. Jangan anggap gagal.
            if ($exception->getCode() === 404) {
                return response()->json([
                    'message' => 'Transaksi belum tersedia pada status gateway. Status pembayaran lokal tidak diubah.',
                    'data' => [
                        'payment_status' => $ownedPayment->fresh()->status,
                        'attempt_status' => $attempt->fresh()->status,
                        'gateway_status' => 'not_found',
                    ],
                ]);
            }

            report($exception);

            return response()->json([
                'message' => 'Status pembayaran belum dapat diverifikasi. Silakan coba kembali.',
            ], 502);
        }

        $gatewayStatus = strtolower((string) ($gateway->transaction_status ?? ''));
        $fraudStatus = strtolower((string) ($gateway->fraud_status ?? ''));

        $mapping = match ($gatewayStatus) {
            'settlement' => ['attempt' => 'paid', 'payment' => 'paid'],
            'capture' => $fraudStatus === 'accept'
                ? ['attempt' => 'paid', 'payment' => 'paid']
                : ['attempt' => 'pending', 'payment' => 'pending'],
            'pending' => ['attempt' => 'pending', 'payment' => 'pending'],
            'deny' => ['attempt' => 'failed', 'payment' => 'failed'],
            'expire' => ['attempt' => 'expired', 'payment' => 'expired'],
            'cancel' => ['attempt' => 'cancelled', 'payment' => 'pending'],
            default => null,
        };

        if ($mapping === null) {
            return response()->json([
                'message' => 'Status dari gateway belum dikenali. Status pembayaran lokal tidak diubah.',
                'data' => [
                    'payment_status' => $ownedPayment->fresh()->status,
                    'attempt_status' => $attempt->fresh()->status,
                    'gateway_status' => $gatewayStatus ?: 'unknown',
                ],
            ], 502);
        }

        DB::transaction(function () use (
            $ownedPayment,
            $attempt,
            $gateway,
            $mapping
        ): void {
            $lockedPayment = Payment::query()
                ->whereKey($ownedPayment->id)
                ->lockForUpdate()
                ->firstOrFail();

            $lockedAttempt = PaymentAttempt::query()
                ->whereKey($attempt->id)
                ->where('payment_id', $lockedPayment->id)
                ->lockForUpdate()
                ->firstOrFail();

            // Status terminal payment tidak boleh diturunkan oleh
            // respons non-paid. Settlement terlambat tetap boleh diproses.
            if (
                in_array($lockedPayment->status, [
                    'paid',
                    'cancelled',
                    'refunded',
                ], true)
                && $mapping['attempt'] !== 'paid'
            ) {
                return;
            }

            // Respons non-paid tidak boleh menimpa attempt terminal.
            if (
                $mapping['attempt'] !== 'paid'
                && in_array($lockedAttempt->status, [
                    'paid',
                    'failed',
                    'expired',
                    'cancelled',
                ], true)
            ) {
                return;
            }

            $attemptUpdates = [
                'status' => $mapping['attempt'],
                'provider_transaction_id' => $gateway->transaction_id
                    ?? $lockedAttempt->provider_transaction_id,
                'gateway_response_code' => $gateway->status_code ?? null,
                'gateway_response' => (array) $gateway,
            ];

            if ($mapping['attempt'] === 'paid') {
                $attemptUpdates['paid_at'] = now();
                $attemptUpdates['failed_at'] = null;
                $attemptUpdates['expired_at'] = null;
            } elseif ($mapping['attempt'] === 'failed') {
                $attemptUpdates['paid_at'] = null;
                $attemptUpdates['failed_at'] = now();
                $attemptUpdates['expired_at'] = null;
            } elseif ($mapping['attempt'] === 'expired') {
                $attemptUpdates['paid_at'] = null;
                $attemptUpdates['failed_at'] = null;
                $attemptUpdates['expired_at'] = now();
            } elseif ($mapping['attempt'] === 'pending') {
                $attemptUpdates['paid_at'] = null;
                $attemptUpdates['failed_at'] = null;
                $attemptUpdates['expired_at'] = null;
            }

            $lockedAttempt->update($attemptUpdates);

            if ($mapping['attempt'] === 'paid') {
                $lockedPayment->flagDuplicateSettlement($lockedAttempt);

                // Settlement setelah refund dicatat, tetapi tidak membatalkan refund.
                if ($lockedPayment->status === 'refunded') {
                    $lockedPayment->flagLateSettlementAfterRefund($lockedAttempt);

                    return;
                }
            }

            // Baris payment dikunci sebelum memeriksa attempt terbaru.
            // initialize() juga mengunci baris payment yang sama.
            $latestAttemptNumber = (int) $lockedPayment->attempts()
                ->max('attempt_number');

            $isLatestAttempt = $lockedAttempt->attempt_number === $latestAttemptNumber;

            // Konfirmasi sukses dari attempt mana pun tetap melunasi payment.
            // Respons non-sukses dari attempt lama hanya memperbarui attempt itu.
            if ($mapping['attempt'] !== 'paid' && ! $isLatestAttempt) {
                return;
            }

            $paymentUpdates = [
                'status' => $mapping['payment'],
            ];

            if ($mapping['payment'] === 'paid') {
                $paymentUpdates['paid_at'] = now();
                $paymentUpdates['failed_at'] = null;
                $paymentUpdates['expired_at'] = null;
                $paymentUpdates['cancelled_at'] = null;
            } elseif ($mapping['payment'] === 'failed') {
                $paymentUpdates['paid_at'] = null;
                $paymentUpdates['failed_at'] = now();
                $paymentUpdates['expired_at'] = null;
                $paymentUpdates['cancelled_at'] = null;
            } elseif ($mapping['payment'] === 'expired') {
                $paymentUpdates['paid_at'] = null;
                $paymentUpdates['failed_at'] = null;
                $paymentUpdates['expired_at'] = now();
                $paymentUpdates['cancelled_at'] = null;
            } elseif ($mapping['payment'] === 'pending') {
                $paymentUpdates['paid_at'] = null;
                $paymentUpdates['failed_at'] = null;
                $paymentUpdates['expired_at'] = null;
                $paymentUpdates['cancelled_at'] = null;
            }

            $lockedPayment->update($paymentUpdates);
        }, 3);

        return response()->json([
            'message' => 'Status pembayaran berhasil diperiksa.',
            'data' => [
                'payment_status' => $ownedPayment->fresh()->status,
                'attempt_status' => $attempt->fresh()->status,
                'gateway_status' => $gatewayStatus,
            ],
        ]);
    }
}
