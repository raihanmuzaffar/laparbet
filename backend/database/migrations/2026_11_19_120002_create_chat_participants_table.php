<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('chat_participants', function (Blueprint $table): void {
            $table->foreignId('chat_room_id')
                ->constrained()
                ->cascadeOnDelete();

            $table->foreignId('user_id')
                ->constrained()
                ->restrictOnDelete();

            $table->string('role', 30);

            $table->timestamp('joined_at')->nullable();
            $table->timestamp('left_at')->nullable();

            $table->unique(['chat_room_id', 'user_id']);
            $table->index(['user_id', 'left_at']);
        });
    }

    public function down(): void
    {
        Schema::table('chat_participants', function (Blueprint $table): void {
            $table->dropUnique(['chat_room_id', 'user_id']);
            $table->dropIndex(['user_id', 'left_at']);
            $table->dropConstrainedForeignId('user_id');
            $table->dropConstrainedForeignId('chat_room_id');
            $table->dropColumn(['role', 'joined_at', 'left_at']);
        });
    }
};
