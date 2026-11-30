<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('payouts', function (Blueprint $table): void {
            $table->foreignId('processed_by')->nullable()->after('processed_at')->constrained('users')->nullOnDelete();
            $table->text('rejection_reason')->nullable()->after('processed_by');
            $table->timestamp('rejected_at')->nullable()->after('rejection_reason');
            $table->string('transfer_reference', 120)->nullable()->after('rejected_at');
            $table->text('admin_note')->nullable()->after('transfer_reference');
        });

        Schema::create('payout_audit_logs', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('payout_id')->constrained()->restrictOnDelete();
            $table->foreignId('actor_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('action', 40);
            $table->string('status_before', 30)->nullable();
            $table->string('status_after', 30)->nullable();
            $table->text('note')->nullable();
            $table->timestamps();
            $table->index(['payout_id', 'created_at']);
        });

        Schema::create('courier_locations', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('delivery_assignment_id')->unique()->constrained()->cascadeOnDelete();
            $table->foreignId('courier_id')->constrained('users')->cascadeOnDelete();
            $table->decimal('latitude', 10, 7);
            $table->decimal('longitude', 10, 7);
            $table->timestamp('reported_at');
            $table->timestamps();
            $table->index(['courier_id', 'reported_at']);
        });

        Schema::create('reconciliation_reviews', function (Blueprint $table): void {
            $table->id();
            $table->string('finding_key', 190)->unique();
            $table->string('finding_type', 60);
            $table->string('subject_type', 100)->nullable();
            $table->unsignedBigInteger('subject_id')->nullable();
            $table->foreignId('reviewed_by')->nullable()->constrained('users')->nullOnDelete();
            $table->text('note')->nullable();
            $table->timestamp('reviewed_at')->nullable();
            $table->timestamps();
            $table->index(['finding_type', 'reviewed_at']);
        });

        Schema::create('reconciliation_review_events', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('reconciliation_review_id')->constrained()->cascadeOnDelete();
            $table->foreignId('actor_id')->nullable()->constrained('users')->nullOnDelete();
            $table->text('note');
            $table->timestamp('created_at')->useCurrent();
            $table->index(['reconciliation_review_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('reconciliation_review_events');
        Schema::dropIfExists('reconciliation_reviews');
        Schema::dropIfExists('courier_locations');
        Schema::dropIfExists('payout_audit_logs');
        Schema::table('payouts', function (Blueprint $table): void {
            $table->dropConstrainedForeignId('processed_by');
            $table->dropColumn(['rejection_reason', 'rejected_at', 'transfer_reference', 'admin_note']);
        });
    }
};
