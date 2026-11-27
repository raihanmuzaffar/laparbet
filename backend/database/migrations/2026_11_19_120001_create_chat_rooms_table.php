<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('chat_rooms', function (Blueprint $table): void {
            $table->foreignId('order_id')
                ->unique()
                ->constrained()
                ->restrictOnDelete();

            $table->string('status', 20)->default('active');
            $table->timestamp('closed_at')->nullable();

            $table->index('status');
        });
    }

    public function down(): void
    {
        Schema::table('chat_rooms', function (Blueprint $table): void {
            $table->dropUnique(['order_id']);
            $table->dropIndex(['status']);
            $table->dropConstrainedForeignId('order_id');
            $table->dropColumn(['status', 'closed_at']);
        });
    }
};
