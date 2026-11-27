<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('payment_attempts', function (Blueprint $table): void {
            $table->id();

            $table->foreignId('payment_id')
                ->constrained()
                ->cascadeOnDelete();

            $table->unsignedInteger('attempt_number');

            $table->string('provider', 30)->default('midtrans');
            $table->string('provider_order_id', 100)->unique();
            $table->string('provider_transaction_id', 100)->nullable()->unique();

            $table->string('status', 30)->default('pending');

            $table->text('snap_token')->nullable();
            $table->text('redirect_url')->nullable();

            $table->string('gateway_response_code', 20)->nullable();

            $table->timestamp('expires_at')->nullable();
            $table->timestamp('paid_at')->nullable();
            $table->timestamp('failed_at')->nullable();
            $table->timestamp('expired_at')->nullable();

            $table->json('gateway_response')->nullable();

            $table->timestamps();

            $table->unique(['payment_id', 'attempt_number']);
            $table->index(['payment_id', 'status']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('payment_attempts');
    }
};
