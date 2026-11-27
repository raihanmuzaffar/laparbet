<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('payment_orders', function (Blueprint $table): void {
            $table->id();

            $table->foreignId('payment_id')
                ->constrained()
                ->restrictOnDelete();

            $table->foreignId('order_id')
                ->unique()
                ->constrained()
                ->restrictOnDelete();

            $table->timestamps();

            $table->index('payment_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('payment_orders');
    }
};
