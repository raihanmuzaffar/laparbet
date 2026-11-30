<?php

namespace App\Services;

use App\Models\DevicePushToken;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class FcmSender
{
    public function send(DevicePushToken $device, array $notification): void
    {
        $path = config('services.firebase.credentials');
        if (! $path || ! is_file($path)) return;
        $credentials = json_decode((string) file_get_contents($path), true, flags: JSON_THROW_ON_ERROR);
        $project = config('services.firebase.project_id') ?: ($credentials['project_id'] ?? null);
        if (! $project || empty($credentials['client_email']) || empty($credentials['private_key'])) {
            throw new RuntimeException('Firebase service account configuration is incomplete.');
        }
        $now = time();
        $encode = static fn (array $data): string => rtrim(strtr(base64_encode(json_encode($data, JSON_THROW_ON_ERROR)), '+/', '-_'), '=');
        $unsigned = $encode(['alg' => 'RS256', 'typ' => 'JWT']).'.'.$encode([
            'iss' => $credentials['client_email'], 'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
            'aud' => 'https://oauth2.googleapis.com/token', 'iat' => $now, 'exp' => $now + 3600,
        ]);
        if (! openssl_sign($unsigned, $signature, $credentials['private_key'], OPENSSL_ALGO_SHA256)) {
            throw new RuntimeException('Unable to sign Firebase access token.');
        }
        $jwt = $unsigned.'.'.rtrim(strtr(base64_encode($signature), '+/', '-_'), '=');
        $access = Http::asForm()->post('https://oauth2.googleapis.com/token', [
            'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer', 'assertion' => $jwt,
        ])->throw()->json('access_token');
        if (! $access) throw new RuntimeException('Firebase OAuth did not return an access token.');
        $response = Http::withToken($access)->post("https://fcm.googleapis.com/v1/projects/{$project}/messages:send", [
            'message' => [
                'token' => $device->token,
                'notification' => ['title' => $notification['title'] ?? 'LAPARBET', 'body' => $notification['message'] ?? ''],
                'android' => ['notification' => ['tag' => (string) ($notification['notification_id'] ?? '')]],
                'data' => array_map(static fn ($value): string => (string) ($value ?? ''), [
                    'type' => $notification['type'] ?? '', 'resource_type' => $notification['resource_type'] ?? '',
                    'resource_id' => $notification['resource_id'] ?? '', 'notification_id' => $notification['notification_id'] ?? '',
                ]),
            ],
        ]);
        if ($response->status() === 404 || str_contains((string) $response->json('error.details.0.errorCode'), 'UNREGISTERED')) {
            $device->delete();
            return;
        }
        $response->throw();
    }
}
