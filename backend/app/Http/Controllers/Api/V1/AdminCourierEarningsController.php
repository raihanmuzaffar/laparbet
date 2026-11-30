<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierEarning;
use App\Models\User;
use App\Services\CourierEarningsService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AdminCourierEarningsController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $rows = CourierEarning::query()
            ->with(['courier:id,name,email', 'assignment.order:id,order_number'])
            ->latest()
            ->paginate(min((int) $request->input('per_page', 20), 50));
        return response()->json(['data' => $rows]);
    }

    public function adjustment(Request $request, User $courier): JsonResponse
    {
        abort_unless($courier->hasRole('courier'), 404);
        $data = $request->validate([
            'kind' => ['required', 'in:adjustment_credit,adjustment_debit'],
            'amount' => ['required', 'integer', 'min:1'],
            'reason' => ['required', 'string', 'min:5', 'max:2000'],
        ]);
        $earning = app(CourierEarningsService::class)->createAdjustment($courier->id, $request->user()->id, $data['kind'], (int) $data['amount'], $data['reason']);
        return response()->json(['message' => 'Penyesuaian earning dicatat.', 'data' => ['earning' => $earning]], 201);
    }

    public function pay(Request $request, User $courier, CourierEarningsService $service): JsonResponse
    {
        abort_unless($courier->hasRole('courier'), 404);
        $data = $request->validate([
            'idempotency_key' => ['nullable', 'string', 'max:120'],
            'transfer_reference' => ['required', 'string', 'min:3', 'max:160'],
            'admin_note' => ['nullable', 'string', 'max:2000'],
        ]);
        $result = $service->payAvailable($courier->id, $request->user()->id, $data['idempotency_key'] ?? null, $data['transfer_reference'], $data['admin_note'] ?? null);
        return response()->json(['message' => $result['replay'] ? 'Pembayaran courier sudah diproses sebelumnya.' : 'Pembayaran courier dicatat.', 'data' => $result['payment']], $result['replay'] ? 200 : 201);
    }
}
