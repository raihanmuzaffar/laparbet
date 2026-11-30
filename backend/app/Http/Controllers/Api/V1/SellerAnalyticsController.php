<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Restaurant;
use App\Services\Restaurants\SellerEarningsService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

class SellerAnalyticsController extends Controller
{
    public function show(Request $request, Restaurant $restaurant, SellerEarningsService $earnings): JsonResponse
    {
        $restaurant = $request->user()->restaurants()->findOrFail($restaurant->id);
        $validated = $request->validate(['from' => ['sometimes', 'date'], 'to' => ['sometimes', 'date', 'after_or_equal:from']]);
        $from = Carbon::parse($validated['from'] ?? now()->startOfMonth())->startOfDay();
        $to = Carbon::parse($validated['to'] ?? now())->endOfDay();
        $periodDays = max(1, (int) $from->diffInDays($to) + 1);
        $previousFrom = $from->copy()->subDays($periodDays);
        $previousTo = $from->copy()->subSecond();
        $orders = $restaurant->orders()->whereBetween(DB::raw('COALESCE(completed_at, created_at)'), [$from, $to]);
        $complete = (clone $orders)->where('status', 'delivered');
        $completedCount = (clone $complete)->count();
        $sales = (int) (clone $complete)->sum('subtotal');
        $previousCompleted = $restaurant->orders()->where('status', 'delivered')->whereBetween(DB::raw('COALESCE(completed_at, created_at)'), [$previousFrom, $previousTo]);
        $previousSales = (int) (clone $previousCompleted)->sum('subtotal');
        $previousCount = (clone $previousCompleted)->count();
        $paidMidtrans = (int) (clone $complete)->whereHas('payments', fn ($q) => $q->where('payment_method', 'midtrans')->where('status', 'paid'))->sum('subtotal');
        $cod = (int) (clone $complete)->whereHas('payments', fn ($q) => $q->where('payment_method', 'cod'))->sum('subtotal');
        $statusCounts = (clone $orders)->selectRaw('status, COUNT(*) as total')->groupBy('status')->pluck('total', 'status');
        $trend = (clone $complete)->selectRaw('DATE(COALESCE(completed_at, created_at)) as day, SUM(subtotal) as revenue, COUNT(*) as orders')->groupByRaw('DATE(COALESCE(completed_at, created_at))')->orderBy('day')->get();
        $top = DB::table('order_items')->join('orders', 'orders.id', '=', 'order_items.order_id')->where('orders.restaurant_id', $restaurant->id)->where('orders.status', 'delivered')->whereBetween(DB::raw('COALESCE(orders.completed_at, orders.created_at)'), [$from, $to])->groupBy('order_items.menu_name')->orderByDesc(DB::raw('SUM(order_items.quantity)'))->limit(10)->get(['order_items.menu_name as name', DB::raw('SUM(order_items.quantity) as quantity_sold'), DB::raw('SUM(order_items.subtotal) as subtotal')]);
        return response()->json(['data' => ['period' => ['from' => $from->toDateString(), 'to' => $to->toDateString()], 'previous_period' => ['from' => $previousFrom->toDateString(), 'to' => $previousTo->toDateString(), 'completed_orders' => $previousCount, 'sales_subtotal' => $previousSales], 'total_orders' => (clone $orders)->count(), 'completed_orders' => $completedCount, 'cancelled_orders' => (clone $orders)->whereIn('status', ['cancelled', 'rejected'])->count(), 'sales_subtotal' => $sales, 'eligible_midtrans' => $paidMidtrans, 'cod_revenue' => $cod, 'payout_total' => $earnings->committedPayouts($restaurant), 'withdrawable_balance' => $earnings->availableBalance($restaurant), 'average_order_value' => $completedCount ? (int) floor($sales / $completedCount) : 0, 'orders_by_status' => $statusCounts, 'sales_trend' => $trend, 'top_products' => $top]]);
    }
}
