<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table): void {
            $table->string('phone', 30)->nullable()->after('email');
        });

        Schema::create('courier_applications', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('restaurant_id')->constrained()->restrictOnDelete();
            $table->foreignId('applicant_user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('candidate_name', 150);
            $table->string('phone', 30);
            $table->string('email')->nullable();
            $table->text('address');
            $table->string('vehicle_type', 30);
            $table->string('vehicle_plate', 20)->nullable();
            $table->text('notes')->nullable();
            $table->string('status', 20)->default('pending');
            $table->text('rejection_reason')->nullable();
            $table->string('invitation_token_hash', 64)->nullable()->unique();
            $table->timestamp('claimed_at')->nullable();
            $table->timestamp('candidate_confirmed_at')->nullable();
            $table->timestamp('approved_at')->nullable();
            $table->timestamp('rejected_at')->nullable();
            $table->timestamp('cancelled_at')->nullable();
            $table->foreignId('acted_by')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamps();

            $table->index(['restaurant_id', 'status']);
            $table->index(['phone', 'status']);
            $table->index(['applicant_user_id', 'status']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('courier_applications');
        // users.phone may be used by authentication after this migration.
        // It is intentionally retained on rollback to avoid data loss.
    }
};
