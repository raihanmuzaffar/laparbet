<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Payout;
use App\Services\PayoutManagementService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminPayoutController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $filters = $request->validate([
            'status' => ['sometimes', 'string', 'in:pending,processing,paid,rejected'],
            'from' => ['sometimes', 'date'],
            'to' => ['sometimes', 'date', 'after_or_equal:from'],
            'min_amount' => ['sometimes', 'integer', 'min:0'],
            'max_amount' => ['sometimes', 'integer', 'min:0', 'gte:min_amount'],
            'search' => ['sometimes', 'string', 'max:100'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:100'],
        ]);
        $query = Payout::query()->with(['restaurant:id,user_id,name', 'restaurant.user:id,name,email'])->latest('requested_at');
        if (isset($filters['status'])) $query->where('status', $filters['status']);
        if (isset($filters['from'])) $query->whereDate('requested_at', '>=', $filters['from']);
        if (isset($filters['to'])) $query->whereDate('requested_at', '<=', $filters['to']);
        if (isset($filters['min_amount'])) $query->where('amount', '>=', $filters['min_amount']);
        if (isset($filters['max_amount'])) $query->where('amount', '<=', $filters['max_amount']);
        if (isset($filters['search'])) $query->whereHas('restaurant', fn ($q) => $q->where('name', 'ilike', '%'.$filters['search'].'%')->orWhereHas('user', fn ($u) => $u->where('name', 'ilike', '%'.$filters['search'].'%')));
        return response()->json(['data' => $query->paginate($filters['per_page'] ?? 20)]);
    }

    public function overview(): JsonResponse
    {
        $rows = Payout::query()->selectRaw('status, COUNT(*) as count, COALESCE(SUM(amount),0) as amount')->groupBy('status')->get()->keyBy('status');
        $summary = [];
        foreach (Payout::STATUSES as $status) $summary[$status] = ['count' => (int) ($rows[$status]->count ?? 0), 'amount' => (int) ($rows[$status]->amount ?? 0)];
        $summary['current_month'] = ['count' => Payout::whereBetween('requested_at', [now()->startOfMonth(), now()->endOfMonth()])->count(), 'amount' => (int) Payout::whereBetween('requested_at', [now()->startOfMonth(), now()->endOfMonth()])->sum('amount')];
        return response()->json(['data' => $summary]);
    }

    public function show(Payout $payout): JsonResponse
    {
        return response()->json(['data' => $payout->load(['restaurant.user', 'auditLogs.actor'])]);
    }

    public function action(Request $request, Payout $payout, string $action, PayoutManagementService $service): JsonResponse
    {
        abort_unless(in_array($action, ['approve', 'reject', 'paid'], true), 404);
        $validated = $request->validate(['reason' => [$action === 'reject' ? 'required' : 'nullable', 'string', 'min:5', 'max:2000'], 'reference' => [$action === 'paid' ? 'required' : 'nullable', 'string', 'min:3', 'max:120'], 'note' => ['nullable', 'string', 'max:2000']]);
        $updated = $service->transition($payout, (int) $request->user()->id, $action, $validated['reason'] ?? $validated['note'] ?? null, $validated['reference'] ?? null);
        return response()->json(['message' => 'Status payout diperbarui.', 'data' => $updated]);
    }
}
