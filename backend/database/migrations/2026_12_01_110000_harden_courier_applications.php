<?php

use Carbon\Carbon;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        $driver = Schema::getConnection()->getDriverName();
        if (! in_array($driver, ['pgsql', 'sqlite'], true)) {
            throw new RuntimeException('Courier application hardening requires PostgreSQL or SQLite.');
        }

        DB::statement('CREATE UNIQUE INDEX IF NOT EXISTS users_phone_unique ON users (phone)');

        if (! Schema::hasColumn('courier_applications', 'expires_at')) {
            Schema::table('courier_applications', function (Blueprint $table): void {
                $table->timestamp('expires_at')->nullable();
            });
        }
        if (! Schema::hasColumn('courier_applications', 'revoked_at')) {
            Schema::table('courier_applications', function (Blueprint $table): void {
                $table->timestamp('revoked_at')->nullable();
            });
        }
        if (! $this->hasIndex('courier_applications', 'courier_applications_expires_at_revoked_at_index')) {
            Schema::table('courier_applications', function (Blueprint $table): void {
                $table->index(['expires_at', 'revoked_at']);
            });
        }

        DB::table('courier_applications')
            ->whereNotNull('invitation_token_hash')
            ->whereNull('expires_at')
            ->orderBy('id')
            ->get(['id', 'created_at'])
            ->each(function (object $application): void {
                DB::table('courier_applications')
                    ->where('id', $application->id)
                    ->update(['expires_at' => Carbon::parse($application->created_at)->addDay()]);
            });

        DB::statement(
            "CREATE UNIQUE INDEX IF NOT EXISTS courier_applications_active_phone_unique
             ON courier_applications (restaurant_id, phone)
             WHERE status IN ('pending', 'approved')"
        );
    }

    public function down(): void
    {
        DB::statement('DROP INDEX IF EXISTS courier_applications_active_phone_unique');

        // Intentionally retain hardening columns on rollback: they may contain
        // audit state or have been created by an earlier compatible migration.
    }

    private function hasIndex(string $table, string $index): bool
    {
        return collect(Schema::getIndexes($table))->contains(
            fn (array $definition): bool => ($definition['name'] ?? null) === $index
        );
    }
};
