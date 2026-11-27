<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('courier_profiles', function (Blueprint $table): void {
            $table->id();

            $table->foreignId('user_id')
                ->unique()
                ->constrained()
                ->restrictOnDelete();

            $table->string('vehicle_type', 30);
            $table->string('vehicle_plate', 20)->nullable();

            $table->string('availability_status', 20)->default('offline');

            $table->boolean('is_verified')->default(false);
            $table->timestamp('verified_at')->nullable();

            $table->timestamps();

            $table->index(['availability_status', 'is_verified']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('courier_profiles');
    }
};
