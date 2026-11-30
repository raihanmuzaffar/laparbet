<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('courier_applications', function (Blueprint $table): void {
            $table->string('recovery_token_hash', 64)->nullable()->unique();
            $table->timestamp('recovery_expires_at')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('courier_applications', function (Blueprint $table): void {
            $table->dropUnique(['recovery_token_hash']);
            $table->dropColumn(['recovery_token_hash', 'recovery_expires_at']);
        });
    }
};
