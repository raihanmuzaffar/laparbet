<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('menu_customization_groups', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('menu_item_id')->constrained()->cascadeOnDelete();
            $table->string('name', 100);
            $table->boolean('is_required')->default(false);
            $table->unsignedSmallInteger('min_selections')->default(0);
            $table->unsignedSmallInteger('max_selections')->default(1);
            $table->unsignedInteger('sort_order')->default(0);
            $table->timestamps();
            $table->index(['menu_item_id', 'sort_order']);
        });

        Schema::create('menu_customization_options', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('group_id')->constrained('menu_customization_groups')->cascadeOnDelete();
            $table->string('name', 100);
            $table->unsignedBigInteger('price')->default(0);
            $table->boolean('is_available')->default(true);
            $table->unsignedInteger('sort_order')->default(0);
            $table->timestamps();
            $table->index(['group_id', 'is_available', 'sort_order']);
        });

        Schema::table('cart_items', function (Blueprint $table): void {
            $table->jsonb('customizations')->nullable();
            $table->string('customization_hash', 64)->default('')->after('menu_item_id');
            $table->dropUnique('cart_items_cart_id_menu_item_id_unique');
            $table->unique(['cart_id', 'menu_item_id', 'customization_hash'], 'cart_items_customization_unique');
        });

        Schema::table('order_items', function (Blueprint $table): void {
            $table->jsonb('customization_snapshot')->nullable();
        });
    }

    public function down(): void
    {
        Schema::table('order_items', fn (Blueprint $table) => $table->dropColumn('customization_snapshot'));
        Schema::table('cart_items', function (Blueprint $table): void {
            $table->dropUnique('cart_items_customization_unique');
            $table->dropColumn(['customizations', 'customization_hash']);
            $table->unique(['cart_id', 'menu_item_id']);
        });
        Schema::dropIfExists('menu_customization_options');
        Schema::dropIfExists('menu_customization_groups');
    }
};
