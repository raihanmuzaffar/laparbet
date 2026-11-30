<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('restaurants', function (Blueprint $table): void {
            $table->boolean('auto_accept_orders')->default(false)->after('is_open');
            $table->boolean('accept_pickup')->default(true)->after('auto_accept_orders');
            $table->unsignedSmallInteger('prep_time_minutes')->default(20)->after('accept_pickup');
        });

        Schema::table('orders', function (Blueprint $table): void {
            $table->string('rejection_reason', 500)->nullable()->after('notes');
        });

        Schema::create('reviews', function (Blueprint $table): void {
            $table->id();

            $table->foreignId('restaurant_id')
                ->constrained()
                ->cascadeOnDelete();

            $table->foreignId('order_id')
                ->nullable()
                ->unique()
                ->constrained()
                ->nullOnDelete();

            $table->foreignId('user_id')
                ->nullable()
                ->constrained()
                ->nullOnDelete();

            $table->unsignedTinyInteger('rating');
            $table->text('comment')->nullable();
            $table->text('reply')->nullable();
            $table->timestamp('replied_at')->nullable();

            $table->timestamps();

            $table->index(['restaurant_id', 'created_at']);
        });

        Schema::create('payouts', function (Blueprint $table): void {
            $table->id();

            $table->foreignId('restaurant_id')
                ->constrained()
                ->cascadeOnDelete();

            $table->unsignedBigInteger('amount');
            $table->string('status', 20)->default('pending')->index();
            $table->timestamp('requested_at');
            $table->timestamp('processed_at')->nullable();

            $table->timestamps();

            $table->index(['restaurant_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('payouts');
        Schema::dropIfExists('reviews');

        Schema::table('orders', function (Blueprint $table): void {
            $table->dropColumn('rejection_reason');
        });

        Schema::table('restaurants', function (Blueprint $table): void {
            $table->dropColumn([
                'auto_accept_orders',
                'accept_pickup',
                'prep_time_minutes',
            ]);
        });
    }
};
