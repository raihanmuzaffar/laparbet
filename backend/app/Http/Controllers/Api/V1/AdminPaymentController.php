<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Payment;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminPaymentController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'status' => ['sometimes', 'string', 'in:unpaid,pending,paid,failed,expired,cancelled,refunded'],
            'payment_method' => ['sometimes', 'string', 'in:midtrans,cod'],
            'provider' => ['sometimes', 'nullable', 'string', 'in:midtrans'],
            'search' => ['sometimes', 'nullable', 'string', 'max:100'],
            'duplicate_settlement' => ['sometimes', 'boolean'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);

        $payments = Payment::query()
            ->with([
                'user:id,name,email',
                'orders:id,order_number,status,total',
            ])
            ->withCount('attempts')
            ->when($validated['status'] ?? null, fn ($query, string $status) => $query->where('status', $status))
            ->when($validated['payment_method'] ?? null, fn ($query, string $method) => $query->where('payment_method', $method))
            ->when(
                array_key_exists('provider', $validated),
                fn ($query) => $query->where('provider', $validated['provider'])
            )
            ->when(
                array_key_exists('duplicate_settlement', $validated),
                function ($query) use ($request): void {
                    $duplicateSettlement = $request->boolean('duplicate_settlement');

                    $query->where(function ($subquery) use ($duplicateSettlement): void {
                        if ($duplicateSettlement) {
                            $subquery->where(
                                'metadata->reconciliation->duplicate_settlement_detected',
                                true
                            );
                        } else {
                            $subquery
                                ->where(
                                    'metadata->reconciliation->duplicate_settlement_detected',
                                    false
                                )
                                ->orWhereNull(
                                    'metadata->reconciliation->duplicate_settlement_detected'
                                );
                        }
                    });
                }
            )
            ->when($validated['search'] ?? null, function ($query, string $search): void {
                $term = '%'.mb_strtolower($search).'%';

                $query->where(function ($subquery) use ($term): void {
                    $subquery
                        ->whereRaw('LOWER(payment_number) LIKE ?', [$term])
                        ->orWhereHas('user', function ($userQuery) use ($term): void {
                            $userQuery->whereRaw('LOWER(name) LIKE ?', [$term])
                                ->orWhereRaw('LOWER(email) LIKE ?', [$term]);
                        });
                });
            })
            ->latest()
            ->paginate($validated['per_page'] ?? 15);

        $payments->getCollection()->transform(
            fn (Payment $payment): array => $this->presentSummary($payment)
        );

        return response()->json([
            'message' => 'Daftar pembayaran berhasil diambil.',
            'data' => $payments,
        ]);
    }

    public function show(Payment $payment): JsonResponse
    {
        $payment->load([
            'user:id,name,email',
            'orders:id,order_number,status,total,delivery_method,created_at',
            'attempts:id,payment_id,attempt_number,provider,provider_order_id,provider_transaction_id,status,gateway_response_code,expires_at,paid_at,failed_at,expired_at,created_at,updated_at',
        ]);

        return response()->json([
            'message' => 'Detail pembayaran berhasil diambil.',
            'data' => [
                ...$this->presentSummary($payment),
                'metadata' => [
                    'reconciliation' => $payment->metadata['reconciliation'] ?? null,
                ],
                'orders' => $payment->orders->map(fn ($order): array => [
                    'id' => $order->id,
                    'order_number' => $order->order_number,
                    'status' => $order->status,
                    'delivery_method' => $order->delivery_method,
                    'total' => $order->total,
                    'created_at' => $order->created_at,
                ])->values(),
                'attempts' => $payment->attempts->map(fn ($attempt): array => [
                    'id' => $attempt->id,
                    'attempt_number' => $attempt->attempt_number,
                    'provider' => $attempt->provider,
                    'provider_order_id' => $attempt->provider_order_id,
                    'provider_transaction_id' => $attempt->provider_transaction_id,
                    'status' => $attempt->status,
                    'gateway_response_code' => $attempt->gateway_response_code,
                    'expires_at' => $attempt->expires_at,
                    'paid_at' => $attempt->paid_at,
                    'failed_at' => $attempt->failed_at,
                    'expired_at' => $attempt->expired_at,
                    'created_at' => $attempt->created_at,
                    'updated_at' => $attempt->updated_at,
                ])->values(),
            ],
        ]);
    }

    private function presentSummary(Payment $payment): array
    {
        return [
            'id' => $payment->id,
            'payment_number' => $payment->payment_number,
            'payment_method' => $payment->payment_method,
            'provider' => $payment->provider,
            'status' => $payment->status,
            'amount' => $payment->amount,
            'currency' => $payment->currency,
            'user' => $payment->relationLoaded('user') && $payment->user ? [
                'id' => $payment->user->id,
                'name' => $payment->user->name,
                'email' => $payment->user->email,
            ] : null,
            'orders' => $payment->relationLoaded('orders')
                ? $payment->orders->map(fn ($order): array => [
                    'id' => $order->id,
                    'order_number' => $order->order_number,
                    'status' => $order->status,
                    'total' => $order->total,
                ])->values()
                : [],
            'attempts_count' => $payment->attempts_count ?? $payment->attempts()->count(),
            'duplicate_settlement_detected' => (bool) data_get(
                $payment->metadata,
                'reconciliation.duplicate_settlement_detected',
                false
            ),
            'paid_at' => $payment->paid_at,
            'created_at' => $payment->created_at,
        ];
    }
}
