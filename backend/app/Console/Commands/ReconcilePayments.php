<?php

namespace App\Console\Commands;

use App\Models\Order;
use App\Models\Payment;
use App\Models\Payout;
use App\Services\Restaurants\SellerEarningsService;
use Illuminate\Console\Command;

class ReconcilePayments extends Command
{
    protected $signature = 'payments:reconcile';
    protected $description = 'Laporkan ketidaksesuaian payment, order, dan payout tanpa mengubah transaksi.';

    public function handle(SellerEarningsService $earnings): int
    {
        $findings = 0;
        Payment::with('orders')->chunkById(100, function ($payments) use (&$findings): void {
            foreach ($payments as $payment) {
                $orderTotal = (int) $payment->orders->sum('total');
                if ($payment->orders->isEmpty() || $payment->amount !== $orderTotal) {
                    $this->warn("Payment {$payment->payment_number}: amount={$payment->amount}, order_total={$orderTotal}, orders={$payment->orders->count()}");
                    $findings++;
                }
                $latestAttempt = $payment->attempts()->orderByDesc('attempt_number')->value('status');
                $expectedAttempt = match ($payment->status) { 'pending' => 'pending', 'paid' => 'paid', 'failed' => 'failed', 'expired' => 'expired', 'cancelled' => 'cancelled', default => null };
                $mismatch = $payment->status === 'paid' ? ! $payment->attempts()->where('status', 'paid')->exists() : ($expectedAttempt !== null && $latestAttempt !== null && $expectedAttempt !== $latestAttempt);
                if ($mismatch) {
                    $this->warn("Payment {$payment->payment_number}: status payment {$payment->status}/attempt {$latestAttempt} tidak konsisten.");
                    $findings++;
                }
            }
        });
        Order::where('status', 'delivered')->whereDoesntHave('payments', fn ($query) => $query->where('payment_method', 'cod')->orWhere(fn ($paid) => $paid->where('payment_method', 'midtrans')->where('status', 'paid')))->chunkById(100, function ($orders) use (&$findings): void {
            foreach ($orders as $order) { $this->warn("Order {$order->order_number}: delivered tanpa payment paid/COD."); $findings++; }
        });
        Payout::with('restaurant')->chunkById(100, function ($payouts) use ($earnings, &$findings): void {
            foreach ($payouts as $payout) {
                if ($earnings->committedPayouts($payout->restaurant) > $earnings->eligibleMidtransGross($payout->restaurant)) { $this->warn("Payout #{$payout->id}: committed melebihi eligible restaurant #{$payout->restaurant_id}."); $findings++; }
            }
        });
        if ($findings === 0) $this->info('Tidak ditemukan ketidaksesuaian.');
        $this->line("Jumlah temuan: {$findings}. Tidak ada transaksi yang diubah.");
        return self::SUCCESS;
    }
}
