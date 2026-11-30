<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('delivery_proofs', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('delivery_assignment_id')->unique()->constrained('delivery_assignments')->restrictOnDelete();
            $table->foreignId('order_id')->constrained()->restrictOnDelete();
            $table->foreignId('courier_id')->constrained('users')->restrictOnDelete();
            $table->string('storage_path', 500);
            $table->string('mime_type', 100);
            $table->unsignedBigInteger('file_size');
            $table->timestamp('uploaded_at');
            $table->timestamp('confirmed_at')->nullable();
            $table->timestamps();
            $table->index(['order_id', 'courier_id']);
        });

        Schema::create('courier_earning_rates', function (Blueprint $table): void {
            $table->id();
            $table->string('name', 120);
            $table->unsignedInteger('base_amount');
            $table->unsignedInteger('per_km_amount')->default(0);
            $table->unsignedInteger('minimum_amount')->nullable();
            $table->unsignedInteger('maximum_amount')->nullable();
            $table->boolean('active')->default(false);
            $table->timestamp('effective_from')->nullable();
            $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamps();
            $table->index(['active', 'effective_from']);
        });

        Schema::create('courier_payments', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('courier_id')->constrained('users')->restrictOnDelete();
            $table->unsignedInteger('amount');
            $table->string('status', 30)->default('pending');
            $table->string('idempotency_key', 120)->nullable()->unique();
            $table->string('transfer_reference', 160)->nullable();
            $table->text('rejection_reason')->nullable();
            $table->text('admin_note')->nullable();
            $table->foreignId('processed_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamp('processed_at')->nullable();
            $table->timestamps();
            $table->index(['courier_id', 'status']);
        });

        Schema::create('courier_earnings', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('courier_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('delivery_assignment_id')->nullable()->unique()->constrained('delivery_assignments')->restrictOnDelete();
            $table->foreignId('order_id')->nullable()->constrained()->restrictOnDelete();
            $table->foreignId('courier_earning_rate_id')->nullable()->constrained()->nullOnDelete();
            $table->foreignId('payment_id')->nullable()->constrained('courier_payments')->nullOnDelete();
            $table->string('kind', 40)->default('delivery');
            $table->string('status', 30)->default('available');
            $table->integer('amount');
            $table->unsignedInteger('base_amount')->nullable();
            $table->decimal('distance_km', 8, 2)->nullable();
            $table->json('rate_snapshot')->nullable();
            $table->text('reason')->nullable();
            $table->foreignId('created_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamp('paid_at')->nullable();
            $table->timestamps();
            $table->index(['courier_id', 'status', 'created_at']);
            $table->index(['order_id', 'kind']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('courier_earnings');
        Schema::dropIfExists('courier_payments');
        Schema::dropIfExists('courier_earning_rates');
        Schema::dropIfExists('delivery_proofs');
    }
};
