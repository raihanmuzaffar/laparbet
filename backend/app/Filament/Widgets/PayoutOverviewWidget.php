<?php

namespace App\Filament\Widgets;

use App\Models\Payout;
use Filament\Widgets\StatsOverviewWidget;
use Filament\Widgets\StatsOverviewWidget\Stat;

class PayoutOverviewWidget extends StatsOverviewWidget
{
    protected function getStats(): array
    {
        $totals = Payout::query()->selectRaw('status, COUNT(*) as count, COALESCE(SUM(amount),0) as amount')->groupBy('status')->get()->keyBy('status');
        $stats = [];
        foreach (Payout::STATUSES as $status) {
            $row = $totals->get($status);
            $stats[] = Stat::make('Payout '.$status, 'Rp '.number_format((int) ($row->amount ?? 0), 0, ',', '.'))
                ->description(((int) ($row->count ?? 0)).' permintaan')
                ->color(match ($status) { 'pending' => 'warning', 'processing' => 'info', 'paid' => 'success', 'rejected' => 'danger', default => 'gray' });
        }
        $stats[] = Stat::make('Total nominal payout', 'Rp '.number_format((int) Payout::sum('amount'), 0, ',', '.'));
        $stats[] = Stat::make('Payout bulan ini', 'Rp '.number_format((int) Payout::whereBetween('requested_at', [now()->startOfMonth(), now()->endOfMonth()])->sum('amount'), 0, ',', '.'))
            ->description(Payout::whereBetween('requested_at', [now()->startOfMonth(), now()->endOfMonth()])->count().' permintaan');
        $stats[] = Stat::make('Semua payout', (string) Payout::query()->count())->description('Jumlah permintaan');
        return $stats;
    }
}
