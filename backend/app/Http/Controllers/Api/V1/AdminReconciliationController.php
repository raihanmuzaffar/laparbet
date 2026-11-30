<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Order;
use App\Models\Payment;
use App\Models\PaymentAttempt;
use App\Models\Payout;
use App\Models\ReconciliationReview;
use App\Services\Restaurants\SellerEarningsService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class AdminReconciliationController extends Controller
{
    public function index(): JsonResponse
    {
        $findings = collect();
        $payments = Payment::with('orders')->withCount('attempts')->get();
        foreach ($payments as $payment) {
            $orderTotal = (int) $payment->orders->sum('total');
            $this->add($findings, 'payment_amount_mismatch', $payment, "Payment {$payment->payment_number}: amount {$payment->amount}, total orders {$orderTotal}", $payment->amount !== $orderTotal);
            $expectedAttempt = match ($payment->status) { 'pending' => 'pending', 'paid' => 'paid', 'failed' => 'failed', 'expired' => 'expired', 'cancelled' => 'cancelled', default => null };
            $actualAttempt = $payment->attempts()->orderByDesc('attempt_number')->value('status');
            $statusMismatch = $payment->status === 'paid'
                ? ! $payment->attempts()->where('status', 'paid')->exists()
                : ($expectedAttempt !== null && $actualAttempt !== null && $actualAttempt !== $expectedAttempt);
            $this->add($findings, 'payment_status_mismatch', $payment, "Status payment {$payment->status} berbeda dari attempt {$actualAttempt}", $statusMismatch);
            $this->add($findings, 'payment_without_order', $payment, "Payment {$payment->payment_number} tidak memiliki order", $payment->orders->isEmpty());
            $this->add($findings, 'duplicate_provider_reference', $payment, "Payment {$payment->payment_number} memiliki referensi provider duplikat", $payment->attempts()->whereNotNull('provider_transaction_id')->whereIn('provider_transaction_id', PaymentAttempt::query()->select('provider_transaction_id')->whereNotNull('provider_transaction_id')->groupBy('provider_transaction_id')->havingRaw('COUNT(*) > 1'))->exists());
        }
        Order::query()->where('status', 'delivered')->whereDoesntHave('payments', fn ($q) => $q->where('status', 'paid')->where('payment_method', 'midtrans'))->whereDoesntHave('payments', fn ($q) => $q->where('payment_method', 'cod'))->with('payments')->chunkById(100, function ($orders) use ($findings): void { foreach ($orders as $order) $findings->push(['key' => "delivered_unpaid:{$order->id}", 'type' => 'delivered_unpaid', 'subject_id' => $order->id, 'message' => "Order {$order->order_number} delivered tetapi tidak memiliki pembayaran paid/COD", 'review' => null]); });
        foreach (Payout::with('restaurant')->get() as $payout) {
            $service = app(SellerEarningsService::class);
            $eligible = $service->eligibleMidtransGross($payout->restaurant);
            $committed = $service->committedPayouts($payout->restaurant);
            $this->add($findings, 'payout_over_eligible', $payout, "Restaurant {$payout->restaurant_id}: committed {$committed}, eligible {$eligible}", $committed > $eligible);
        }
        $findings = $findings->unique('key')->values()->map(function (array $finding): array {
            $finding['review'] = ReconciliationReview::with('events.actor')->where('finding_key', $finding['key'])->first();
            return $finding;
        });
        $statusTotals = Payment::query()->selectRaw('status, COUNT(*) as count, COALESCE(SUM(amount),0) as amount')->groupBy('status')->get()->keyBy('status');
        $unmatchedPayments = $findings->filter(fn (array $finding): bool => str_starts_with($finding['type'], 'payment_') || $finding['type'] === 'duplicate_provider_reference')->pluck('subject_id')->unique()->count();
        return response()->json(['data' => ['summary' => ['payment_statuses' => $statusTotals, 'findings' => $findings->count(), 'unmatched' => $findings->count(), 'matched' => max(0, $payments->count() - $unmatchedPayments), 'reviewed' => $findings->filter(fn ($f) => $f['review']?->reviewed_at)->count()], 'findings' => $findings->forPage(max(1, request()->integer('page', 1)), 30)->values()]]);
    }

    public function review(Request $request): JsonResponse
    {
        $data = $request->validate(['finding_key' => ['required', 'string', 'max:190'], 'finding_type' => ['required', 'string', 'max:60'], 'subject_type' => ['nullable', 'string', 'max:100'], 'subject_id' => ['nullable', 'integer'], 'note' => ['required', 'string', 'min:3', 'max:2000']]);
        $review = ReconciliationReview::updateOrCreate(['finding_key' => $data['finding_key']], [...$data, 'reviewed_by' => $request->user()->id, 'reviewed_at' => now()]);
        DB::table('reconciliation_review_events')->insert(['reconciliation_review_id' => $review->id, 'actor_id' => $request->user()->id, 'note' => $data['note'], 'created_at' => now()]);
        return response()->json(['data' => $review]);
    }

    private function add($findings, string $type, $subject, string $message, bool $condition): void
    {
        if ($condition) $findings->push(['key' => strtolower($type.':'.class_basename($subject).':'.$subject->id), 'type' => $type, 'subject_id' => $subject->id, 'message' => $message, 'review' => null]);
    }
}
