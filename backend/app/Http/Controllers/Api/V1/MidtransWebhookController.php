<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Payment;
use App\Models\PaymentAttempt;
use App\Notifications\DomainUserNotification;
use App\Services\OrderModificationFinancialService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;

class MidtransWebhookController extends Controller
{
    public function handle(Request $request): JsonResponse
    {
        $serverKey = config('services.midtrans.server_key');

        if (! is_string($serverKey) || trim($serverKey) === '') {
            return response()->json([
                'message' => 'Konfigurasi Midtrans Server Key belum tersedia.',
            ], 503);
        }

        $payload = $request->validate([
            'order_id' => ['required', 'string', 'max:100'],
            'status_code' => ['required', 'string', 'max:10'],
            'gross_amount' => ['required', 'string', 'max:30'],
            'signature_key' => ['required', 'string', 'regex:/\A[a-fA-F0-9]{128}\z/'],
            'transaction_status' => ['required', 'string', 'max:30'],
            'transaction_id' => ['nullable', 'string', 'max:100'],
            'fraud_status' => ['nullable', 'string', 'max:30'],
        ]);

        $expectedSignature = hash(
            'sha512',
            $payload['order_id']
                .$payload['status_code']
                .$payload['gross_amount']
                .$serverKey
        );

        if (! hash_equals($expectedSignature, strtolower($payload['signature_key']))) {
            return response()->json([
                'message' => 'Signature notifikasi Midtrans tidak valid.',
            ], 401);
        }

        $grossAmount = $this->normalizeAmount($payload['gross_amount']);

        if ($grossAmount === null) {
            return response()->json([
                'message' => 'Format nominal transaksi tidak valid.',
            ], 422);
        }

        $attempt = PaymentAttempt::query()
            ->where('provider', 'midtrans')
            ->where('provider_order_id', $payload['order_id'])
            ->first();

        if (! $attempt) {
            return response()->json([
                'message' => 'Attempt pembayaran tidak ditemukan.',
            ], 404);
        }

        $payment = Payment::query()->find($attempt->payment_id);

        if (
            ! $payment
            || $payment->payment_method !== 'midtrans'
            || $payment->provider !== 'midtrans'
        ) {
            return response()->json([
                'message' => 'Pembayaran Midtrans tidak ditemukan.',
            ], 404);
        }

        if ($grossAmount !== $this->normalizeAmount((string) $payment->amount)) {
            return response()->json([
                'message' => 'Nominal notifikasi tidak sesuai dengan nominal pembayaran.',
            ], 422);
        }

        $transactionStatus = strtolower($payload['transaction_status']);
        $fraudStatus = strtolower((string) ($payload['fraud_status'] ?? ''));

        $mapping = match ($transactionStatus) {
            'settlement' => [
                'attempt' => 'paid',
                'payment' => 'paid',
            ],
            'capture' => $fraudStatus === 'accept'
                ? [
                    'attempt' => 'paid',
                    'payment' => 'paid',
                ]
                : [
                    'attempt' => 'pending',
                    'payment' => 'pending',
                ],
            'pending' => [
                'attempt' => 'pending',
                'payment' => 'pending',
            ],
            'deny' => [
                'attempt' => 'failed',
                'payment' => 'failed',
            ],
            'expire' => [
                'attempt' => 'expired',
                'payment' => 'expired',
            ],
            'cancel' => [
                'attempt' => 'cancelled',
                'payment' => 'pending',
            ],
            default => null,
        };

        if ($mapping === null) {
            return response()->json([
                'message' => 'Notifikasi Midtrans diterima, tetapi status transaksi belum didukung.',
                'data' => [
                    'processed' => false,
                    'gateway_status' => $transactionStatus,
                ],
            ]);
        }

        $safePayload = Arr::except($payload, ['signature_key']);

        DB::transaction(function () use (
            $attempt,
            $mapping,
            $safePayload
        ): void {
            // Kunci payment lebih dahulu agar konsisten dengan proses
            // inisialisasi dan pemeriksaan status pembayaran.
            $lockedPayment = Payment::query()
                ->whereKey($attempt->payment_id)
                ->lockForUpdate()
                ->firstOrFail();

            $lockedAttempt = PaymentAttempt::query()
                ->whereKey($attempt->id)
                ->where('payment_id', $lockedPayment->id)
                ->lockForUpdate()
                ->firstOrFail();

            $isPaidNotification = $mapping['attempt'] === 'paid';

            // Status paid/refunded/cancelled tidak boleh diturunkan
            // oleh notifikasi non-paid.
            if (
                in_array($lockedPayment->status, [
                    'paid',
                    'refunded',
                    'cancelled',
                ], true)
                && ! $isPaidNotification
            ) {
                return;
            }

            // Attempt terminal tidak boleh ditimpa notifikasi non-paid.
            if (
                ! $isPaidNotification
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
                'provider_transaction_id' => $safePayload['transaction_id']
                    ?? $lockedAttempt->provider_transaction_id,
                'gateway_response_code' => $safePayload['status_code'] ?? null,
                'gateway_response' => $safePayload,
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

            // payment_attempts tidak memiliki kolom cancelled_at.
            $lockedAttempt->update($attemptUpdates);

            if ($isPaidNotification) {
                $lockedPayment->flagDuplicateSettlement($lockedAttempt);

                // Settlement setelah refund tetap dicatat pada attempt,
                // tetapi payment harus tetap refunded untuk rekonsiliasi manual.
                if ($lockedPayment->status === 'refunded') {
                    $lockedPayment->flagLateSettlementAfterRefund($lockedAttempt);

                    return;
                }
            }

            $latestAttemptNumber = (int) $lockedPayment->attempts()
                ->max('attempt_number');

            $isLatestAttempt = (int) $lockedAttempt->attempt_number
                === $latestAttemptNumber;

            // Settlement dari attempt lama tetap sah.
            // Notifikasi non-paid dari attempt lama tidak boleh
            // mengubah status payment.
            if (! $isPaidNotification && ! $isLatestAttempt) {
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

        // Pembayaran tambahan diproses hanya sesudah webhook bertanda paid
        // dan seluruh signature/nominal sudah diverifikasi di atas.
        if ($mapping['payment'] === 'paid') {
            $change = app(OrderModificationFinancialService::class)
                ->settleAdditionalPayment($payment);
            if ($change) {
                $change->order->user?->notify(new DomainUserNotification(['title' => 'Perubahan pesanan diterapkan', 'message' => 'Pembayaran tambahan terverifikasi dan perubahan pesanan diterapkan.', 'type' => 'order_modification_additional_paid', 'resource_type' => 'order_modification', 'resource_id' => $change->id, 'action_url' => '/orders/'.$change->order_id]));
                $change->creator?->notify(new DomainUserNotification(['title' => 'Pembayaran tambahan berhasil', 'message' => 'Perubahan order dapat diproses karena pembayaran tambahan telah terverifikasi.', 'type' => 'order_modification_additional_paid', 'resource_type' => 'order_modification', 'resource_id' => $change->id, 'action_url' => '/orders/'.$change->order_id]));
            }
        }

        return response()->json([
            'message' => 'Notifikasi pembayaran berhasil diproses.',
        ]);
    }

    /**
     * Normalisasi nominal IDR tanpa konversi float.
     */
    private function normalizeAmount(string $amount): ?string
    {
        if (! preg_match('/\A\d+(?:\.00)?\z/', $amount)) {
            return null;
        }

        $integerAmount = str_ends_with($amount, '.00')
            ? substr($amount, 0, -3)
            : $amount;

        return ltrim($integerAmount, '0') ?: '0';
    }
}
