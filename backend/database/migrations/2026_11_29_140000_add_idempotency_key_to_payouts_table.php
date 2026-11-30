<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::table('payouts', function (Blueprint $table): void {
            $table->string('idempotency_key', 128)
                ->nullable()
                ->after('restaurant_id');

            // Unique composite index: (restaurant_id, idempotency_key)
            // NULL values are considered distinct in PostgreSQL and SQLite,
            // allowing multiple payouts with idempotency_key = NULL
            $table->unique(
                ['restaurant_id', 'idempotency_key'],
                'idx_payouts_restaurant_idempotency'
            );
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('payouts', function (Blueprint $table): void {
            $table->dropUnique('idx_payouts_restaurant_idempotency');
            $table->dropColumn('idempotency_key');
        });
    }
};
