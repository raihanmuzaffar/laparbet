<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CustomerAddress;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CustomerAddressController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        return response()->json(['data' => $request->user()->customerAddresses()->orderByDesc('is_primary')->latest()->get()]);
    }

    public function store(Request $request): JsonResponse
    {
        $data = $this->validated($request);
        $address = DB::transaction(function () use ($request, $data) {
            if (($data['is_primary'] ?? false) || ! $request->user()->customerAddresses()->exists()) {
                $request->user()->customerAddresses()->update(['is_primary' => false]);
                $data['is_primary'] = true;
            }
            return $request->user()->customerAddresses()->create($data);
        });
        return response()->json(['data' => $address], 201);
    }

    public function update(Request $request, CustomerAddress $address): JsonResponse
    {
        abort_unless($address->user_id === $request->user()->id, 404);
        $data = $this->validated($request, true);
        DB::transaction(function () use ($request, $address, &$data): void {
            if (($data['is_primary'] ?? false) === true) $request->user()->customerAddresses()->whereKeyNot($address->id)->update(['is_primary' => false]);
            $address->update($data);
        });
        return response()->json(['data' => $address->fresh()]);
    }

    public function destroy(Request $request, CustomerAddress $address): JsonResponse
    {
        abort_unless($address->user_id === $request->user()->id, 404);
        DB::transaction(function () use ($request, $address): void {
            $wasPrimary = $address->is_primary;
            $address->delete();
            if ($wasPrimary) $request->user()->customerAddresses()->oldest()->first()?->update(['is_primary' => true]);
        });
        return response()->json(['message' => 'Alamat dihapus.']);
    }

    private function validated(Request $request, bool $partial = false): array
    {
        $required = $partial ? ['sometimes', 'required'] : ['required'];
        $data = $request->validate([
            'label' => [...$required, 'string', 'max:60'],
            'recipient_name' => [...$required, 'string', 'max:150'],
            'phone' => [...$required, 'string', 'max:30'],
            'address' => [...$required, 'string', 'max:2000'],
            'latitude' => [...$required, 'numeric', 'between:-90,90'],
            'longitude' => [...$required, 'numeric', 'between:-180,180'],
            'is_primary' => ['sometimes', 'boolean'],
        ]);
        if ($partial && array_key_exists('latitude', $data) !== array_key_exists('longitude', $data)) {
            throw ValidationException::withMessages(['coordinates' => 'Latitude dan longitude harus diperbarui bersamaan.']);
        }
        return $data;
    }
}
