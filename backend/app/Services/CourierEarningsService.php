<?php

namespace App\Services;

use App\Models\CourierEarning;
use App\Models\CourierEarningRate;
use App\Models\DeliveryAssignment;
use Illuminate\Support\Facades\DB;

class CourierEarningsService
{
    public function createAdjustment(int $courierId, int $adminId, string $kind, int $amount, string $reason): CourierEarning
    {
        return DB::transaction(function () use ($courierId, $adminId, $kind, $amount, $reason): CourierEarning {
            $available = (int) CourierEarning::query()
                ->where('courier_id', $courierId)
                ->where('status', 'available')
                ->lockForUpdate()
                ->get(['amount'])
                ->sum('amount');
            $signed = $kind === 'adjustment_debit' ? -abs($amount) : abs($amount);
            if ($signed < 0 && abs($signed) > $available) {
                abort(422, 'Penyesuaian debit melebihi saldo courier yang tersedia.');
            }
            return CourierEarning::query()->create([
                'courier_id' => $courierId,
                'kind' => $kind,
                'status' => 'available',
                'amount' => $signed,
                'reason' => $reason,
                'created_by' => $adminId,
            ]);
        }, 3);
    }

    public function createForDelivered(DeliveryAssignment $assignment): ?CourierEarning
    {
        $rate = CourierEarningRate::query()
            ->where('active', true)
            ->where(fn ($query) => $query->whereNull('effective_from')->orWhere('effective_from', '<=', now()))
            ->latest('effective_from')
            ->first();

        // Delivery can complete safely even while the admin has not configured a rate.
        // The earning remains absent and is surfaced as unavailable to the courier/admin.
        if (! $rate) {
            return null;
        }

        $amount = (int) $rate->base_amount;
        if ($rate->minimum_amount !== null) {
            $amount = max($amount, (int) $rate->minimum_amount);
        }
        if ($rate->maximum_amount !== null) {
            $amount = min($amount, (int) $rate->maximum_amount);
        }

        return CourierEarning::query()->firstOrCreate(
            ['delivery_assignment_id' => $assignment->id],
            [
                'courier_id' => $assignment->courier_id,
                'order_id' => $assignment->order_id,
                'courier_earning_rate_id' => $rate->id,
                'kind' => 'delivery',
                'status' => 'available',
                'amount' => $amount,
                'base_amount' => $rate->base_amount,
                'rate_snapshot' => [
                    'name' => $rate->name,
                    'base_amount' => $rate->base_amount,
                    'per_km_amount' => $rate->per_km_amount,
                    'minimum_amount' => $rate->minimum_amount,
                    'maximum_amount' => $rate->maximum_amount,
                    'effective_from' => $rate->effective_from?->toISOString(),
                ],
            ],
        );
    }

    public function summary(int $courierId): array
    {
        $rows = CourierEarning::query()->where('courier_id', $courierId)->get();
        $available = $rows->where('status', 'available')->sum('amount');
        $paid = $rows->where('status', 'paid')->sum('amount');
        $total = $rows->sum('amount');
        $processing = DB::table('courier_payments')
            ->where('courier_id', $courierId)
            ->whereIn('status', ['pending', 'processing'])
            ->sum('amount');

        return [
            'total_earnings' => (int) $total,
            'available_balance' => (int) $available,
            'processing_balance' => (int) $processing,
            'paid_total' => (int) $paid,
            'rate_configured' => CourierEarningRate::query()->where('active', true)->exists(),
        ];
    }

    public function payAvailable(int $courierId, int $adminId, ?string $idempotencyKey, ?string $reference, ?string $note): array
    {
        return DB::transaction(function () use ($courierId, $adminId, $idempotencyKey, $reference, $note): array {
            if ($idempotencyKey) {
                $existing = \App\Models\CourierPayment::query()->where('idempotency_key', $idempotencyKey)->first();
                if ($existing) return ['payment' => $existing, 'replay' => true];
            }
            $earnings = CourierEarning::query()
                ->where('courier_id', $courierId)
                ->where('status', 'available')
                ->lockForUpdate()
                ->get();
            $amount = (int) $earnings->sum('amount');
            if ($amount <= 0) {
                abort(422, 'Tidak ada saldo earning courier yang tersedia.');
            }
            $payment = \App\Models\CourierPayment::query()->create([
                'courier_id' => $courierId,
                'amount' => $amount,
                'status' => 'paid',
                'idempotency_key' => $idempotencyKey,
                'transfer_reference' => $reference,
                'admin_note' => $note,
                'processed_by' => $adminId,
                'processed_at' => now(),
            ]);
            CourierEarning::query()->whereKey($earnings->modelKeys())->update([
                'status' => 'paid', 'payment_id' => $payment->id, 'paid_at' => now(),
            ]);
            return ['payment' => $payment->fresh()->load('earnings'), 'replay' => false];
        }, 3);
    }
}
