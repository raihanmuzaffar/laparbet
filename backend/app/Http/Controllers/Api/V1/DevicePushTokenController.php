<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\DevicePushToken;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class DevicePushTokenController extends Controller
{
    public function store(Request $request): JsonResponse
    {
        $data = $request->validate([
            'token' => ['required', 'string', 'max:4096'],
            'installation_id' => ['required', 'uuid'],
            'platform' => ['required', 'in:android,ios'],
        ]);
        $userId = $request->user()->getKey();
        $owned = DevicePushToken::query()->where('token', $data['token'])->first();
        if ($owned && (int) $owned->user_id !== (int) $userId) {
            return response()->json(['message' => 'Token perangkat sudah terdaftar pada akun lain.'], 409);
        }
        DevicePushToken::query()->updateOrCreate(
            ['user_id' => $userId, 'installation_id' => $data['installation_id']],
            ['token' => $data['token'], 'platform' => $data['platform']],
        );
        return response()->json(['message' => 'Token push terdaftar.']);
    }

    public function destroy(Request $request): JsonResponse
    {
        $data = $request->validate(['installation_id' => ['required', 'uuid']]);
        DevicePushToken::query()->where('user_id', $request->user()->getKey())
            ->where('installation_id', $data['installation_id'])->delete();
        return response()->json(['message' => 'Token perangkat dihapus.']);
    }
}
