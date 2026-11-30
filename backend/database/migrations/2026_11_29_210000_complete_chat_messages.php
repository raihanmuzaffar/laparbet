<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('chat_messages', function (Blueprint $table): void {
            $table->uuid('client_message_id')->nullable();
            $table->timestamp('delivered_at')->nullable();
            $table->timestamp('read_at')->nullable();
            $table->unique(['chat_room_id', 'sender_id', 'client_message_id'], 'chat_messages_client_id_unique');
        });
        Schema::table('chat_participants', function (Blueprint $table): void {
            $table->unsignedBigInteger('last_read_message_id')->nullable();
            $table->unsignedBigInteger('last_delivered_message_id')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('chat_participants', function (Blueprint $table): void {
            $table->dropColumn(['last_read_message_id', 'last_delivered_message_id']);
        });
        Schema::table('chat_messages', function (Blueprint $table): void {
            $table->dropUnique('chat_messages_client_id_unique');
            $table->dropColumn(['client_message_id', 'delivered_at', 'read_at']);
        });
    }
};
