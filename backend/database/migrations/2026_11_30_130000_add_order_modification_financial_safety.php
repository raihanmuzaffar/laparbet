<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('order_modification_payments', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('order_modification_request_id')->unique()->constrained()->restrictOnDelete();
            $table->foreignId('payment_id')->unique()->constrained()->restrictOnDelete();
            $table->unsignedBigInteger('amount');
            $table->timestamp('applied_at')->nullable();
            $table->timestamps();
        });

        Schema::create('order_modification_refunds', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('order_modification_request_id')->unique()->constrained()->restrictOnDelete();
            $table->foreignId('payment_id')->constrained()->restrictOnDelete();
            $table->unsignedBigInteger('amount');
            $table->string('status', 30)->default('manual_review')->index();
            $table->string('provider_reference', 150)->nullable()->unique();
            $table->text('provider_status')->nullable();
            $table->text('evidence_reference')->nullable();
            $table->foreignId('processed_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamp('processed_at')->nullable();
            $table->timestamp('succeeded_at')->nullable();
            $table->text('failure_reason')->nullable();
            $table->json('metadata')->nullable();
            $table->timestamps();
            $table->index(['payment_id', 'status']);
        });

        Schema::create('order_modification_refund_audits', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('order_modification_refund_id')->constrained()->cascadeOnDelete();
            $table->foreignId('actor_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('from_status', 30)->nullable();
            $table->string('to_status', 30);
            $table->text('note')->nullable();
            $table->string('reference', 150)->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('order_modification_refund_audits');
        Schema::dropIfExists('order_modification_refunds');
        Schema::dropIfExists('order_modification_payments');
    }
};
