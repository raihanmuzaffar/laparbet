<?php

namespace App\Filament\Pages;

use App\Models\Order;
use App\Models\Payment;
use App\Models\PaymentAttempt;
use App\Models\Payout;
use App\Models\ReconciliationReview;
use App\Models\OrderModificationRefund;
use App\Services\Restaurants\SellerEarningsService;
use Filament\Pages\Page;
use Illuminate\Support\Facades\DB;

class PaymentReconciliation extends Page
{
    protected static string|\BackedEnum|null $navigationIcon = \Filament\Support\Icons\Heroicon::OutlinedClipboardDocumentCheck;
    protected static ?string $navigationLabel = 'Rekonsiliasi';
    protected static string|\UnitEnum|null $navigationGroup = 'Keuangan';
    protected static ?int $navigationSort = 3;
    protected string $view = 'filament.pages.payment-reconciliation';
    public string $note = '';

    public function findings(): array
    {
        $rows = [];
        foreach (Payment::with('orders')->get() as $payment) {
            $total = (int) $payment->orders->sum('total');
            if ($payment->amount !== $total) $rows[] = ['key' => "amount:{$payment->id}", 'type' => 'Nominal payment berbeda', 'subject' => $payment->payment_number, 'detail' => "Payment {$payment->amount}; total order {$total}"];
            if ($payment->orders->isEmpty()) $rows[] = ['key' => "orphan:{$payment->id}", 'type' => 'Payment tanpa order', 'subject' => $payment->payment_number, 'detail' => 'Payment tidak terhubung ke order.'];
            $latestAttempt = $payment->attempts()->orderByDesc('attempt_number')->value('status');
            $expectedAttempt = match ($payment->status) { 'pending' => 'pending', 'paid' => 'paid', 'failed' => 'failed', 'expired' => 'expired', 'cancelled' => 'cancelled', default => null };
            $statusMismatch = $payment->status === 'paid' ? ! $payment->attempts()->where('status', 'paid')->exists() : ($expectedAttempt !== null && $latestAttempt !== null && $latestAttempt !== $expectedAttempt);
            if ($statusMismatch) $rows[] = ['key' => "status:{$payment->id}", 'type' => 'Status payment berbeda', 'subject' => $payment->payment_number, 'detail' => "Status payment {$payment->status}; attempt terbaru {$latestAttempt}."];
        }
        Order::where('status', 'delivered')->whereDoesntHave('payments', fn ($query) => $query->where(fn ($q) => $q->where('payment_method', 'cod')->orWhere(fn ($paid) => $paid->where('payment_method', 'midtrans')->where('status', 'paid'))))->get()->each(fn ($order) => $rows[] = ['key' => "delivered:{$order->id}", 'type' => 'Order delivered belum dibayar', 'subject' => $order->order_number, 'detail' => 'Order delivered tanpa payment paid/COD.']);
        $earnings = app(SellerEarningsService::class);
        foreach (Payout::with('restaurant')->get() as $payout) {
            if ($earnings->committedPayouts($payout->restaurant) > $earnings->eligibleMidtransGross($payout->restaurant)) $rows[] = ['key' => "payout:{$payout->restaurant_id}", 'type' => 'Payout melebihi saldo eligible', 'subject' => $payout->restaurant->name, 'detail' => 'Total payout committed melebihi earnings Midtrans delivered.'];
        }
        OrderModificationRefund::with('modification.order')->whereIn('status', ['manual_review', 'processing', 'failed'])->get()->each(function ($refund) use (&$rows): void {
            $rows[] = ['key' => "refund:{$refund->id}", 'type' => 'Refund perubahan order perlu tindak lanjut', 'subject' => $refund->modification?->order?->order_number ?? (string) $refund->id, 'detail' => "Refund {$refund->amount} berstatus {$refund->status}."];
        });
        return collect($rows)->unique('key')->map(function ($row) { $row['review'] = ReconciliationReview::with('events.actor')->where('finding_key', $row['key'])->first(); return $row; })->all();
    }

    public function markReviewed(string $key): void
    {
        abort_unless(auth()->user()?->hasRole('admin'), 403);
        $finding = collect($this->findings())->firstWhere('key', $key);
        abort_unless($finding, 404);
        validator(['note' => $this->note])->validate(['note' => ['required', 'string', 'min:3', 'max:2000']]);
        $review = ReconciliationReview::updateOrCreate(['finding_key' => $key], ['finding_type' => $finding['type'], 'subject_type' => null, 'subject_id' => null, 'reviewed_by' => auth()->id(), 'note' => $this->note, 'reviewed_at' => now()]);
        DB::table('reconciliation_review_events')->insert(['reconciliation_review_id' => $review->id, 'actor_id' => auth()->id(), 'note' => $this->note, 'created_at' => now()]);
        $this->note = '';
    }
}
