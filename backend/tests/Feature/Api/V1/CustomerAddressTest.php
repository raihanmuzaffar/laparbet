<?php

namespace Tests\Feature\Api\V1;

use App\Models\CustomerAddress;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class CustomerAddressTest extends TestCase
{
    use RefreshDatabase;

    private function payload(array $overrides = []): array
    {
        return ['label' => 'Rumah', 'recipient_name' => 'Raihan', 'phone' => '081234567890', 'address' => 'Jalan Merdeka 1', 'latitude' => -6.2, 'longitude' => 106.8, 'is_primary' => true, ...$overrides];
    }

    public function test_customer_can_create_and_update_owned_address(): void
    {
        $customer = User::factory()->create();
        $this->actingAs($customer, 'sanctum')->postJson('/api/v1/addresses', $this->payload())->assertCreated()->assertJsonPath('data.is_primary', true);
        $address = $customer->customerAddresses()->firstOrFail();
        $this->patchJson('/api/v1/addresses/'.$address->id, $this->payload(['address' => 'Jalan Baru 2']))->assertOk()->assertJsonPath('data.address', 'Jalan Baru 2');
    }

    public function test_customer_cannot_edit_another_customers_address(): void
    {
        $owner = User::factory()->create();
        $other = User::factory()->create();
        $address = CustomerAddress::query()->create(['user_id' => $owner->id, ...$this->payload()]);
        $this->actingAs($other, 'sanctum')->patchJson('/api/v1/addresses/'.$address->id, $this->payload())->assertNotFound();
    }

    public function test_address_coordinates_are_range_checked(): void
    {
        $customer = User::factory()->create();
        $this->actingAs($customer, 'sanctum')->postJson('/api/v1/addresses', $this->payload(['latitude' => 91]))->assertUnprocessable();
        $this->postJson('/api/v1/addresses', $this->payload(['longitude' => 181]))->assertUnprocessable();
    }
}
