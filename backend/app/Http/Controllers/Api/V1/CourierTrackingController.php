<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CourierLocation;
use App\Models\DeliveryAssignment;
use App\Models\Order;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CourierTrackingController extends Controller
{
    public function update(Request $request, DeliveryAssignment $assignment): JsonResponse
    {
        abort_unless((int) $assignment->courier_id === (int) $request->user()->id, 404);
        abort_unless($assignment->status === 'on_the_way' && $assignment->order?->status === 'on_the_way', 409, 'Lokasi hanya dapat dikirim selama pengantaran berlangsung.');
        $data = $request->validate(['latitude' => ['required', 'numeric', 'between:-90,90'], 'longitude' => ['required', 'numeric', 'between:-180,180'], 'reported_at' => ['required', 'date', 'before_or_equal:now', 'after:'.now()->subMinutes(5)->toISOString()]]);
        $location = DB::transaction(function () use ($assignment, $request, $data): CourierLocation {
            DeliveryAssignment::query()->whereKey($assignment->id)->lockForUpdate()->firstOrFail();
            $location = CourierLocation::query()->where('delivery_assignment_id', $assignment->id)->lockForUpdate()->first();
            if ($location && $location->reported_at->greaterThanOrEqualTo($data['reported_at'])) {
                abort(409, 'Pembaruan lokasi lebih lama dari lokasi yang sudah tersimpan.');
            }
            if ($location) {
                $location->fill(['courier_id' => $request->user()->id, ...$data]);
                $location->save();
                return $location;
            }
            return CourierLocation::query()->create(['delivery_assignment_id' => $assignment->id, 'courier_id' => $request->user()->id, ...$data]);
        });
        return response()->json(['message' => 'Lokasi diperbarui.', 'data' => $location], 200);
    }

    public function show(Request $request, Order $order): JsonResponse
    {
        abort_unless((int) $order->user_id === (int) $request->user()->id, 404);
        $assignment = $order->deliveryAssignments()->whereIn('status', ['accepted', 'picked_up', 'on_the_way', 'delivered'])->latest()->first();
        $location = $assignment?->status === 'on_the_way' ? CourierLocation::query()->where('delivery_assignment_id', $assignment->id)->first() : null;
        return response()->json(['data' => ['order_id' => $order->id, 'order_status' => $order->status, 'assignment_status' => $assignment?->status, 'delivery_address' => $order->delivery_address, 'destination' => ['latitude' => $order->delivery_latitude, 'longitude' => $order->delivery_longitude], 'restaurant' => $order->restaurant?->only(['name', 'latitude', 'longitude']), 'courier' => $assignment?->courier()->select('id', 'name')->first(), 'location' => $location]]);
    }
}
