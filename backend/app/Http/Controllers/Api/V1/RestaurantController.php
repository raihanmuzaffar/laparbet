<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Restaurant;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class RestaurantController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $restaurants = $request->user()
            ->restaurants()
            ->latest()
            ->paginate(15);

        return response()->json([
            'data' => $restaurants,
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:150'],
            'description' => ['nullable', 'string', 'max:5000'],
            'phone' => ['required', 'string', 'max:30'],
            'email' => ['nullable', 'email', 'max:255'],
            'address' => ['required', 'string', 'max:2000'],
            'province' => ['required', 'string', 'max:100'],
            'city' => ['required', 'string', 'max:100'],
            'district' => ['nullable', 'string', 'max:100'],
            'postal_code' => ['nullable', 'string', 'max:10'],
            'latitude' => ['nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['nullable', 'numeric', 'between:-180,180'],
            'opening_hours' => ['nullable', 'array'],
        ]);

        $restaurant = $request->user()->restaurants()->create([
            ...$validated,
            'slug' => Str::slug($validated['name']).'-'.Str::lower(Str::random(8)),
            'status' => 'pending',
            'is_open' => false,
        ]);

        return response()->json([
            'message' => 'Pengajuan restoran berhasil dikirim dan menunggu verifikasi admin.',
            'data' => [
                'restaurant' => $restaurant,
            ],
        ], 201);
    }

    public function show(Request $request, Restaurant $restaurant): JsonResponse
    {
        $restaurant = $request->user()
            ->restaurants()
            ->findOrFail($restaurant->id);

        return response()->json([
            'data' => [
                'restaurant' => $restaurant,
            ],
        ]);
    }

    public function update(
        Request $request,
        Restaurant $restaurant
    ): JsonResponse {
        $restaurant = $request->user()
            ->restaurants()
            ->findOrFail($restaurant->id);

        if (is_string($request->input('opening_hours'))) {
            $decodedHours = json_decode($request->input('opening_hours'), true);
            if (is_array($decodedHours)) {
                $request->merge(['opening_hours' => $decodedHours]);
            }
        }

        $validated = $request->validate([
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'description' => ['sometimes', 'nullable', 'string', 'max:5000'],
            'phone' => ['sometimes', 'required', 'string', 'max:30'],
            'email' => ['sometimes', 'nullable', 'email', 'max:255'],
            'address' => ['sometimes', 'required', 'string', 'max:2000'],
            'province' => ['sometimes', 'required', 'string', 'max:100'],
            'city' => ['sometimes', 'required', 'string', 'max:100'],
            'district' => ['sometimes', 'nullable', 'string', 'max:100'],
            'postal_code' => ['sometimes', 'nullable', 'string', 'max:10'],
            'latitude' => ['sometimes', 'nullable', 'numeric', 'between:-90,90'],
            'longitude' => ['sometimes', 'nullable', 'numeric', 'between:-180,180'],
            'is_open' => ['sometimes', 'boolean'],
            'auto_accept_orders' => ['sometimes', 'boolean'],
            'accept_pickup' => ['sometimes', 'boolean'],
            'prep_time_minutes' => ['sometimes', 'integer', 'min:5', 'max:180'],
            'opening_hours' => ['sometimes', 'nullable', 'array', 'max:7'],
            'opening_hours.*.day' => ['required_with:opening_hours', 'string', 'max:20'],
            'opening_hours.*.open' => ['required_with:opening_hours', 'boolean'],
            'opening_hours.*.from' => ['nullable', 'integer', 'between:0,1439'],
            'opening_hours.*.to' => ['nullable', 'integer', 'between:0,1439'],
            'logo' => ['sometimes', 'nullable', 'image', 'mimes:jpg,jpeg,png,webp', 'max:3072'],
            'cover_image' => ['sometimes', 'nullable', 'image', 'mimes:jpg,jpeg,png,webp', 'max:5120'],
        ]);

        $logo = $validated['logo'] ?? null;
        $cover = $validated['cover_image'] ?? null;
        unset($validated['logo'], $validated['cover_image']);

        if (($validated['is_open'] ?? false) === true && $restaurant->status !== 'active') {
            abort(409, 'Restoran harus berstatus aktif sebelum dibuka.');
        }

        $oldLogo = $restaurant->logo_path;
        $oldCover = $restaurant->cover_image_path;
        $newPaths = [];

        try {
            if ($logo) {
                $validated['logo_path'] = $logo->store("restaurants/{$restaurant->id}/profile", 's3');
                abort_if($validated['logo_path'] === false, 500, 'Gagal menyimpan logo restoran.');
                $newPaths[] = $validated['logo_path'];
            }

            if ($cover) {
                $validated['cover_image_path'] = $cover->store("restaurants/{$restaurant->id}/profile", 's3');
                abort_if($validated['cover_image_path'] === false, 500, 'Gagal menyimpan foto sampul.');
                $newPaths[] = $validated['cover_image_path'];
            }

            DB::transaction(fn () => $restaurant->update($validated));
        } catch (\Throwable $exception) {
            foreach ($newPaths as $path) {
                Storage::disk('s3')->delete($path);
            }

            throw $exception;
        }

        if ($logo && $oldLogo) {
            Storage::disk('s3')->delete($oldLogo);
        }

        if ($cover && $oldCover) {
            Storage::disk('s3')->delete($oldCover);
        }

        return response()->json([
            'message' => 'Profil restoran berhasil diperbarui.',
            'data' => [
                'restaurant' => $restaurant->fresh(),
            ],
        ]);
    }
}
