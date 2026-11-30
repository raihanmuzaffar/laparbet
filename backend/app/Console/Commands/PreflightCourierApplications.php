<?php

namespace App\Console\Commands;

use App\Services\CourierApplicationService;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

class PreflightCourierApplications extends Command
{
    protected $signature = 'courier:preflight {--json : Emit machine-readable output}';

    protected $description = 'Read-only checks for courier application production migration';

    public function handle(): int
    {
        $checks = [
            'duplicate_users_phone' => DB::table('users')
                ->select('phone', DB::raw('COUNT(*) as total'))
                ->whereNotNull('phone')
                ->groupBy('phone')
                ->having('total', '>', 1)
                ->get()
                ->map(fn ($row): array => ['phone' => $row->phone, 'total' => (int) $row->total])
                ->all(),
            'empty_or_non_normalized_users_phone' => DB::table('users')
                ->whereNotNull('phone')
                ->get(['id', 'phone'])
                ->filter(function ($row): bool {
                    $normalized = CourierApplicationService::normalizePhone((string) $row->phone);
                    return $normalized === '' || $normalized !== $row->phone;
                })
                ->map(fn ($row): array => ['id' => $row->id, 'phone' => $row->phone])
                ->values()
                ->all(),
            'duplicate_active_applications' => DB::table('courier_applications')
                ->select('restaurant_id', 'phone', DB::raw('COUNT(*) as total'))
                ->whereIn('status', ['pending', 'approved'])
                ->groupBy('restaurant_id', 'phone')
                ->havingRaw('COUNT(*) > 1')
                ->get()
                ->map(fn ($row): array => [
                    'restaurant_id' => $row->restaurant_id,
                    'phone' => $row->phone,
                    'total' => (int) $row->total,
                ])
                ->all(),
            'expired_unrevoked_tokens' => DB::table('courier_applications')
                ->whereNotNull('invitation_token_hash')
                ->whereNotNull('expires_at')
                ->where('expires_at', '<=', now())
                ->whereNull('revoked_at')
                ->count(),
        ];

        if ($this->option('json')) {
            $this->line(json_encode($checks, JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR));
        } else {
            foreach ($checks as $name => $value) {
                $this->line($name.': '.(is_array($value) ? count($value) : $value));
            }
        }

        return 0;
    }
}
