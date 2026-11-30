<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierEarning;
use App\Services\CourierEarningsService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class CourierEarningsController extends Controller
{
    public function __construct(private readonly CourierEarningsService $earnings) {}

    public function summary(Request $request): JsonResponse
    {
        return response()->json(['data' => $this->earnings->summary((int) $request->user()->id)]);
    }

    public function index(Request $request): JsonResponse
    {
        $rows = CourierEarning::query()
            ->with(['assignment.order:id,order_number', 'order:id,order_number'])
            ->where('courier_id', $request->user()->id)
            ->latest()
            ->paginate(min((int) $request->input('per_page', 15), 50));
        return response()->json(['data' => $rows]);
    }

    public function payments(Request $request): JsonResponse
    {
        return response()->json(['data' => $request->user()->courierPayments()->latest()->paginate(15)]);
    }
}
