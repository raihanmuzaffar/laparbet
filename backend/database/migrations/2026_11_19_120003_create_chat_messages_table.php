<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('chat_messages', function (Blueprint $table): void {
            $table->foreignId('chat_room_id')
                ->constrained()
                ->cascadeOnDelete();

            $table->foreignId('sender_id')
                ->nullable()
                ->constrained('users')
                ->nullOnDelete();

            $table->string('type', 20)->default('text');
            $table->text('body')->nullable();
            $table->string('attachment_path')->nullable();
            $table->json('metadata')->nullable();

            $table->index(['chat_room_id', 'created_at']);
            $table->index(['sender_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::table('chat_messages', function (Blueprint $table): void {
            $table->dropIndex(['chat_room_id', 'created_at']);
            $table->dropIndex(['sender_id', 'created_at']);
            $table->dropConstrainedForeignId('sender_id');
            $table->dropConstrainedForeignId('chat_room_id');
            $table->dropColumn(['type', 'body', 'attachment_path', 'metadata']);
        });
    }
};
