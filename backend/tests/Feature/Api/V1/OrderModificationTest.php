<?php

namespace Tests\Feature\Api\V1;

use App\Models\MenuCategory;
use App\Models\MenuItem;
use App\Models\Order;
use App\Models\Payment;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class OrderModificationTest extends TestCase
{
    use RefreshDatabase;

    public function test_cod_item_removal_is_applied_once_only_after_customer_approval(): void
    {
        $seller = User::factory()->create();
        $seller->assignRole('restaurant');
        $customer = User::factory()->create();
        $restaurant = Restaurant::factory()->create(['user_id' => $seller->id, 'status' => 'active']);
        $category = MenuCategory::create(['name' => 'Utama', 'slug' => 'utama-'.Str::lower(Str::random(6)), 'is_active' => true, 'sort_order' => 1]);
        $keep = $restaurant->menuItems()->create(['menu_category_id' => $category->id, 'name' => 'Nasi', 'price' => 10000, 'is_available' => true]);
        $remove = $restaurant->menuItems()->create(['menu_category_id' => $category->id, 'name' => 'Teh', 'price' => 5000, 'is_available' => true]);
        $order = $customer->orders()->create(['order_number' => 'LB-'.Str::ulid(), 'restaurant_id' => $restaurant->id, 'status' => 'confirmed', 'delivery_method' => 'pickup', 'subtotal' => 15000, 'delivery_fee' => 0, 'service_fee' => 0, 'discount' => 0, 'total' => 15000]);
        $order->items()->create(['menu_item_id' => $keep->id, 'menu_name' => 'Nasi', 'unit_price' => 10000, 'quantity' => 1, 'subtotal' => 10000]);
        $changedItem = $order->items()->create(['menu_item_id' => $remove->id, 'menu_name' => 'Teh', 'unit_price' => 5000, 'quantity' => 1, 'subtotal' => 5000]);
        $payment = $customer->payments()->create(['payment_number' => 'LPAY-'.Str::ulid(), 'payment_method' => 'cod', 'provider' => null, 'status' => 'unpaid', 'amount' => 15000, 'currency' => 'IDR']);
        $payment->orders()->attach($order->id);

        $this->actingAs($seller, 'sanctum')->postJson("/api/v1/restaurants/{$restaurant->id}/orders/{$order->id}/modifications", [
            'reason' => 'Teh sedang habis',
            'changes' => [['order_item_id' => $changedItem->id, 'menu_item_id' => null, 'quantity' => 0]],
        ])->assertCreated()->assertJsonPath('data.price_delta', -5000);

        $this->assertDatabaseHas('order_items', ['id' => $changedItem->id, 'menu_name' => 'Teh']);
        $this->assertSame(15000, (int) $order->fresh()->total);

        $modificationId = $order->modificationRequests()->firstOrFail()->id;
        $this->actingAs($customer, 'sanctum')->postJson("/api/v1/orders/{$order->id}/modifications/{$modificationId}/respond", ['decision' => 'approve'])->assertOk()->assertJsonPath('data.status', 'approved');
        $this->assertDatabaseMissing('order_items', ['id' => $changedItem->id]);
        $this->assertSame(10000, (int) $order->fresh()->total);
        $this->assertSame(10000, (int) $payment->fresh()->amount);
        $this->assertSame(1, $order->items()->count());

        $this->actingAs($customer, 'sanctum')->postJson("/api/v1/orders/{$order->id}/modifications/{$modificationId}/respond", ['decision' => 'approve'])->assertStatus(409);
        $this->assertSame(10000, (int) $order->fresh()->total);
        $this->assertSame(1, $order->items()->count());
    }
}
