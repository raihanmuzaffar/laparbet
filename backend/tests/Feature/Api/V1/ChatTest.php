<?php

namespace Tests\Feature\Api\V1;

use App\Events\ChatMessageSent;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\User;
use App\Services\ChatRoomService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Queue;
use Tests\TestCase;

class ChatTest extends TestCase
{
    use RefreshDatabase;

    private function createOrder(): array
    {
        $customer = User::factory()->create();
        $restaurant = Restaurant::factory()->create();

        $order = Order::create([
            'order_number' => 'CHAT-'.fake()->unique()->numerify('######'),
            'user_id' => $customer->id,
            'restaurant_id' => $restaurant->id,
            'status' => 'confirmed',
            'delivery_method' => 'pickup',
        ]);

        $room = app(ChatRoomService::class)->ensureForOrder($order);

        return compact('customer', 'restaurant', 'order', 'room');
    }

    public function test_order_chat_automatically_adds_customer_and_restaurant_owner(): void
    {
        $data = $this->createOrder();

        $this->assertDatabaseHas('chat_participants', [
            'chat_room_id' => $data['room']->id,
            'user_id' => $data['customer']->id,
            'role' => 'customer',
            'left_at' => null,
        ]);

        $this->assertDatabaseHas('chat_participants', [
            'chat_room_id' => $data['room']->id,
            'user_id' => $data['restaurant']->user_id,
            'role' => 'restaurant',
            'left_at' => null,
        ]);
    }

    public function test_chat_participant_can_read_message_history(): void
    {
        $data = $this->createOrder();

        $data['room']->messages()->create([
            'sender_id' => $data['customer']->id,
            'type' => 'text',
            'body' => 'Halo, apakah pesanan saya sudah diproses?',
        ]);

        $this->actingAs($data['customer'], 'sanctum')
            ->getJson("/api/v1/orders/{$data['order']->id}/chat")
            ->assertOk()
            ->assertJsonPath('data.room.order_id', $data['order']->id)
            ->assertJsonPath(
                'data.messages.data.0.body',
                'Halo, apakah pesanan saya sudah diproses?'
            );
    }

    public function test_chat_participant_can_send_message(): void
    {
        $data = $this->createOrder();

        Queue::fake();

        $this->actingAs($data['customer'], 'sanctum')
            ->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", [
                'body' => 'Halo, saya ingin menanyakan pesanan.',
            ])
            ->assertCreated()
            ->assertJsonPath(
                'data.message.body',
                'Halo, saya ingin menanyakan pesanan.'
            )
            ->assertJsonPath('data.message.sender.id', $data['customer']->id);

        $this->assertDatabaseHas('chat_messages', [
            'chat_room_id' => $data['room']->id,
            'sender_id' => $data['customer']->id,
            'type' => 'text',
            'body' => 'Halo, saya ingin menanyakan pesanan.',
        ]);
    }

    public function test_non_participant_cannot_read_or_send_chat_messages(): void
    {
        $data = $this->createOrder();
        $outsider = User::factory()->create();

        $this->actingAs($outsider, 'sanctum')
            ->getJson("/api/v1/orders/{$data['order']->id}/chat")
            ->assertForbidden();

        $this->actingAs($outsider, 'sanctum')
            ->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", [
                'body' => 'Saya bukan peserta pesanan ini.',
            ])
            ->assertForbidden();

        $this->assertDatabaseCount('chat_messages', 0);
    }

    public function test_guest_cannot_access_order_chat(): void
    {
        $data = $this->createOrder();

        $this->getJson("/api/v1/orders/{$data['order']->id}/chat")
            ->assertUnauthorized();

        $this->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", [
            'body' => 'Pesan dari guest.',
        ])->assertUnauthorized();
    }


    public function test_message_containing_only_whitespace_is_rejected(): void
    {
        $data = $this->createOrder();

        $this->actingAs($data['customer'], 'sanctum')
            ->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", [
                'body' => '     ',
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors('body');

        $this->assertDatabaseCount('chat_messages', 0);
    }

    public function test_broadcast_channel_uses_order_id(): void
    {
        $data = $this->createOrder();

        $message = $data['room']->messages()->create([
            'sender_id' => $data['customer']->id,
            'type' => 'text',
            'body' => 'Tes channel.',
        ]);

        $event = new ChatMessageSent($message);
        $channels = $event->broadcastOn();

        $this->assertCount(1, $channels);
        $this->assertSame(
            'private-orders.'.$data['order']->id,
            $channels[0]->name
        );
    }

    public function test_closed_chat_room_rejects_new_messages(): void
    {
        $data = $this->createOrder();

        $data['room']->update([
            'status' => 'closed',
            'closed_at' => now(),
        ]);

        $this->actingAs($data['customer'], 'sanctum')
            ->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", [
                'body' => 'Apakah masih bisa mengirim pesan?',
            ])
            ->assertStatus(409);

        $this->assertDatabaseCount('chat_messages', 0);
    }

    private function configureBroadcastAuthForTest(): void
    {
        Config::set('broadcasting.default', 'reverb');
        Config::set('broadcasting.connections.reverb.key', 'laparbet-test-key');
        Config::set('broadcasting.connections.reverb.secret', 'laparbet-test-secret');
        Config::set('broadcasting.connections.reverb.app_id', 'laparbet-test-app');
    }

    public function test_active_chat_participant_can_authenticate_private_order_channel(): void
    {
        $data = $this->createOrder();

        $this->configureBroadcastAuthForTest();

        $this->actingAs($data['customer'], 'sanctum')
            ->postJson('/broadcasting/auth', [
                'socket_id' => '1234.5678',
                'channel_name' => 'private-orders.'.$data['order']->id,
            ])
            ->assertOk()
            ->assertJsonStructure(['auth']);
    }

    public function test_non_participant_cannot_authenticate_private_order_channel(): void
    {
        $data = $this->createOrder();
        $outsider = User::factory()->create();

        $this->configureBroadcastAuthForTest();

        $this->actingAs($outsider, 'sanctum')
            ->postJson('/broadcasting/auth', [
                'socket_id' => '1234.5678',
                'channel_name' => 'private-orders.'.$data['order']->id,
            ])
            ->assertForbidden();
    }

    public function test_user_who_left_chat_cannot_authenticate_private_order_channel(): void
    {
        $data = $this->createOrder();

        $data['room']->participants()
            ->where('user_id', $data['customer']->id)
            ->update(['left_at' => now()]);

        $this->configureBroadcastAuthForTest();

        $this->actingAs($data['customer'], 'sanctum')
            ->postJson('/broadcasting/auth', [
                'socket_id' => '1234.5678',
                'channel_name' => 'private-orders.'.$data['order']->id,
            ])
            ->assertForbidden();
    }

    public function test_closed_chat_room_rejects_private_channel_authentication(): void
    {
        $data = $this->createOrder();

        $data['room']->update([
            'status' => 'closed',
            'closed_at' => now(),
        ]);

        $this->configureBroadcastAuthForTest();

        $this->actingAs($data['customer'], 'sanctum')
            ->postJson('/broadcasting/auth', [
                'socket_id' => '1234.5678',
                'channel_name' => 'private-orders.'.$data['order']->id,
            ])
            ->assertForbidden();
    }

}
