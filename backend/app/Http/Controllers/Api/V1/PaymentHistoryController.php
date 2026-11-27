<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Payment;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PaymentHistoryController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'status' => ['sometimes', 'string', 'in:unpaid,pending,paid,failed,expired,cancelled,refunded'],
            'payment_method' => ['sometimes', 'string', 'in:midtrans,cod'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:50'],
        ]);

        $payments = $request->user()->payments()
            ->with([
                'orders:id,order_number,status,total,delivery_method',
                'attempts:id,payment_id,attempt_number,provider,status,gateway_response_code,expires_at,paid_at,failed_at,expired_at,created_at',
            ])
            ->when($validated['status'] ?? null, fn ($query, string $status) => $query->where('status', $status))
            ->when($validated['payment_method'] ?? null, fn ($query, string $method) => $query->where('payment_method', $method))
            ->latest()
            ->paginate($validated['per_page'] ?? 15);

        $payments->getCollection()->transform(
            fn (Payment $payment): array => $this->present($payment)
        );

        return response()->json([
            'message' => 'Riwayat pembayaran berhasil diambil.',
            'data' => $payments,
        ]);
    }

    public function show(Request $request, Payment $payment): JsonResponse
    {
        $ownedPayment = $request->user()->payments()
            ->with([
                'orders:id,order_number,status,total,delivery_method',
                'attempts:id,payment_id,attempt_number,provider,status,gateway_response_code,expires_at,paid_at,failed_at,expired_at,created_at',
            ])
            ->findOrFail($payment->id);

        return response()->json([
            'message' => 'Detail pembayaran berhasil diambil.',
            'data' => $this->present($ownedPayment),
        ]);
    }

    private function present(Payment $payment): array
    {
        return [
            'id' => $payment->id,
            'payment_number' => $payment->payment_number,
            'payment_method' => $payment->payment_method,
            'provider' => $payment->provider,
            'status' => $payment->status,
            'amount' => $payment->amount,
            'currency' => $payment->currency,
            'expires_at' => $payment->expires_at,
            'paid_at' => $payment->paid_at,
            'failed_at' => $payment->failed_at,
            'expired_at' => $payment->expired_at,
            'cancelled_at' => $payment->cancelled_at,
            'refunded_at' => $payment->refunded_at,
            'orders' => $payment->orders->map(fn ($order): array => [
                'id' => $order->id,
                'order_number' => $order->order_number,
                'status' => $order->status,
                'delivery_method' => $order->delivery_method,
                'total' => $order->total,
            ])->values(),
            'attempts' => $payment->attempts->map(fn ($attempt): array => [
                'id' => $attempt->id,
                'attempt_number' => $attempt->attempt_number,
                'provider' => $attempt->provider,
                'status' => $attempt->status,
                'gateway_response_code' => $attempt->gateway_response_code,
                'expires_at' => $attempt->expires_at,
                'paid_at' => $attempt->paid_at,
                'failed_at' => $attempt->failed_at,
                'expired_at' => $attempt->expired_at,
                'created_at' => $attempt->created_at,
            ])->values(),
            'created_at' => $payment->created_at,
        ];
    }
}
