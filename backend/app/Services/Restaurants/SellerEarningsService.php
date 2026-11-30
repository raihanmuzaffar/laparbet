<?php

namespace App\Services\Restaurants;

use App\Models\Restaurant;
use App\Models\OrderModificationRefund;
use Illuminate\Support\Carbon;

/**
 * Satu-satunya sumber perhitungan earnings/payout seller.
 *
 * Saldo yang dapat dicairkan hanya berasal dari order delivered yang
 * dibayar melalui Midtrans dengan status payment `paid`. COD dan komponen
 * biaya lain tidak pernah masuk available balance.
 */
class SellerEarningsService
{
    public const MINIMUM_PAYOUT = 50000;

    /**
     * Subtotal order delivered yang pembayarannya Midtrans dan sudah `paid`.
     *
     * Memakai whereHas (exists) agar satu payment yang menaungi beberapa
     * order tidak menggandakan subtotal. Atribusi selalu per order.restaurant_id.
     */
    public function eligibleMidtransGross(Restaurant $restaurant): int
    {
        return (int) $restaurant->orders()
            ->where('status', 'delivered')
            ->whereHas('payments', fn ($query) => $query
                ->where('payment_method', 'midtrans')
                ->where('status', 'paid'))
            ->sum('subtotal');
    }

    /**
     * Subtotal order delivered dengan pembayaran COD (omzet tunai terpisah).
     */
    public function codGross(Restaurant $restaurant): int
    {
        return (int) $restaurant->orders()
            ->where('status', 'delivered')
            ->whereHas('payments', fn ($query) => $query
                ->where('payment_method', 'cod'))
            ->sum('subtotal');
    }

    /**
     * Total subtotal seluruh order delivered (field lama `gross`).
     */
    public function deliveredGross(Restaurant $restaurant): int
    {
        return (int) $restaurant->orders()
            ->where('status', 'delivered')
            ->sum('subtotal');
    }

    /**
     * @return array{pending:int, processing:int, paid:int, rejected:int}
     */
    public function payoutTotals(Restaurant $restaurant): array
    {
        $totals = $restaurant->payouts()
            ->selectRaw('status, COALESCE(SUM(amount), 0) as total')
            ->groupBy('status')
            ->pluck('total', 'status');

        return [
            'pending' => (int) ($totals->get('pending') ?? 0),
            'processing' => (int) ($totals->get('processing') ?? 0),
            'paid' => (int) ($totals->get('paid') ?? 0),
            'rejected' => (int) ($totals->get('rejected') ?? 0),
        ];
    }

    /**
     * Payout pending, processing, dan paid mengurangi saldo tersedia.
     * Payout rejected tidak mengurangi saldo (kapasitas dikembalikan).
     */
    public function committedPayouts(Restaurant $restaurant): int
    {
        $totals = $this->payoutTotals($restaurant);

        return $totals['pending'] + $totals['processing'] + $totals['paid'];
    }

    /**
     * Saldo mentah; bisa negatif bila payout lama melebihi eligible earnings baru.
     */
    public function rawAvailableBalance(Restaurant $restaurant): int
    {
        return $this->eligibleMidtransGross($restaurant)
            - $this->committedPayouts($restaurant)
            - $this->pendingRefundLiability($restaurant);
    }

    /** Refund belum berhasil mengurangi saldo agar dana seller tidak dicairkan. */
    public function pendingRefundLiability(Restaurant $restaurant): int
    {
        return (int) OrderModificationRefund::query()
            ->whereIn('status', ['pending', 'processing', 'manual_review'])
            ->whereHas('modification', fn ($query) => $query->where('restaurant_id', $restaurant->id))
            ->sum('amount');
    }

    public function availableBalance(Restaurant $restaurant): int
    {
        return max(0, $this->rawAvailableBalance($restaurant));
    }

    /**
     * @return array<string, mixed>
     */
    public function summary(Restaurant $restaurant): array
    {
        $deliveredOrders = $restaurant->orders()
            ->where('status', 'delivered')
            ->get(['id', 'subtotal', 'completed_at', 'created_at']);

        $eligibleMidtransGross = $this->eligibleMidtransGross($restaurant);
        $codGross = $this->codGross($restaurant);
        $gross = (int) $deliveredOrders->sum('subtotal');
        $totals = $this->payoutTotals($restaurant);

        $committed = $totals['pending'] + $totals['processing'] + $totals['paid'];
        $refundLiability = $this->pendingRefundLiability($restaurant);
        $rawAvailable = $eligibleMidtransGross - $committed - $refundLiability;
        $deficit = $rawAvailable < 0 ? abs($rawAvailable) : 0;

        $weekStart = Carbon::today()->subDays(6);
        $week = [];
        $weekLabels = [];

        for ($i = 0; $i < 7; $i++) {
            $day = $weekStart->copy()->addDays($i);
            $weekLabels[] = $day->locale('id')->isoFormat('ddd');
            $week[] = (int) $deliveredOrders
                ->filter(fn ($order) => $this->completedAt($order)->isSameDay($day))
                ->sum('subtotal');
        }

        $monthStart = Carbon::today()->subDays(27);
        $month = [0, 0, 0, 0];
        $monthLabels = ['Mgg 1', 'Mgg 2', 'Mgg 3', 'Mgg 4'];

        foreach ($deliveredOrders as $order) {
            $completed = $this->completedAt($order)->startOfDay();

            if ($completed->lt($monthStart)) {
                continue;
            }

            $index = min(3, (int) floor($monthStart->diffInDays($completed) / 7));
            $month[$index] += (int) $order->subtotal;
        }

        return [
            // Field lama (kompatibilitas kontrak API).
            'available_balance' => max(0, $rawAvailable),
            'gross' => $gross,
            'withdrawn' => $committed,
            'completed_orders' => $deliveredOrders->count(),

            // Field baru.
            'eligible_midtrans_gross' => $eligibleMidtransGross,
            'cod_gross' => $codGross,
            'pending_withdrawn' => $totals['pending'],
            'processing_withdrawn' => $totals['processing'],
            'paid_withdrawn' => $totals['paid'],
            'rejected_withdrawn' => $totals['rejected'],
            'refund_liability' => $refundLiability,
            'minimum_payout' => self::MINIMUM_PAYOUT,
            'balance_review_required' => $deficit > 0,
            'balance_deficit' => $deficit,
            'restaurant_status' => $restaurant->status,

            'week' => [
                'labels' => $weekLabels,
                'values' => $week,
            ],
            'month' => [
                'labels' => $monthLabels,
                'values' => $month,
            ],
            'payouts' => $restaurant->payouts()
                ->with(['auditLogs.actor:id,name'])
                ->latest('requested_at')
                ->limit(20)
                ->get(),
        ];
    }

    private function completedAt($order): Carbon
    {
        return Carbon::parse($order->completed_at ?? $order->created_at);
    }
}
