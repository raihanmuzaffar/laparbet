<?php

namespace Tests\Feature\Api\V1;

use App\Events\ChatMessageSent;
use App\Events\ChatTyping;
use App\Models\Order;
use App\Models\Restaurant;
use App\Models\DeliveryAssignment;
use App\Models\User;
use App\Services\ChatRoomService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Config;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Str;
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

    public function test_conversation_list_contains_only_rooms_for_active_participants(): void
    {
        $data = $this->createOrder();
        $other = $this->createOrder();
        $data['room']->messages()->create(['sender_id' => $data['restaurant']->user_id, 'type' => 'text', 'body' => 'Preview terbaru']);
        $this->actingAs($data['customer'], 'sanctum')->getJson('/api/v1/chat/conversations')
            ->assertOk()->assertJsonPath('data.data.0.order_id', $data['order']->id)
            ->assertJsonPath('data.data.0.last_message.body', 'Preview terbaru')
            ->assertJsonPath('data.data.0.unread_count', 1);
        $this->actingAs($other['customer'], 'sanctum')->getJson('/api/v1/chat/conversations')
            ->assertOk()->assertJsonPath('data.data.0.order_id', $other['order']->id)
            ->assertJsonMissing(['order_id' => $data['order']->id]);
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

    public function test_client_message_id_retry_returns_the_same_message_without_duplicating_notification(): void
    {
        $data = $this->createOrder();
        Queue::fake();
        $notificationsBefore = $data['restaurant']->user->notifications()->count();
        $clientId = (string) Str::uuid();
        $payload = ['body' => 'Pesan idempoten', 'client_message_id' => $clientId];

        $first = $this->actingAs($data['customer'], 'sanctum')->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", $payload)
            ->assertCreated()->json('data.message.id');
        $this->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", $payload)
            ->assertOk()->assertJsonPath('data.message.id', $first);
        $this->postJson("/api/v1/orders/{$data['order']->id}/chat/messages", ['body' => 'Isi lain', 'client_message_id' => $clientId])->assertStatus(409);

        $this->assertDatabaseCount('chat_messages', 1);
        $this->assertSame($notificationsBefore + 1, $data['restaurant']->user->notifications()->count());
    }

    public function test_participant_can_mark_messages_delivered_and_read_and_emit_typing(): void
    {
        $data = $this->createOrder();
        Queue::fake();
        $message = $data['room']->messages()->create(['sender_id' => $data['restaurant']->user_id, 'type' => 'text', 'body' => 'Siap']);

        $this->actingAs($data['customer'], 'sanctum')->postJson("/api/v1/orders/{$data['order']->id}/chat/delivered")->assertOk();
        $this->postJson("/api/v1/orders/{$data['order']->id}/chat/read")->assertOk();
        $this->postJson("/api/v1/orders/{$data['order']->id}/chat/typing", ['typing' => true])->assertOk();
        $this->assertNotNull($message->fresh()->delivered_at);
        $this->assertNotNull($message->fresh()->read_at);
        Queue::assertPushed(\Illuminate\Broadcasting\BroadcastEvent::class, fn ($event) => $event->event instanceof ChatTyping);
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

        // The test suite disables broadcasting globally. Laravel has already
        // loaded channels.php against its null driver before this test switches
        // to Reverb, so register the same authorization callbacks on Reverb.
        require base_path('routes/channels.php');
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

    public function test_restaurant_participant_can_authenticate_private_order_channel(): void
    {
        $data = $this->createOrder();
        $this->configureBroadcastAuthForTest();

        $this->actingAs($data['restaurant']->user, 'sanctum')
            ->postJson('/broadcasting/auth', [
                'socket_id' => '1234.5678',
                'channel_name' => 'private-orders.'.$data['order']->id,
            ])
            ->assertOk()
            ->assertJsonStructure(['auth']);
    }

    public function test_assigned_courier_chat_participant_can_authenticate_private_order_channel(): void
    {
        $data = $this->createOrder();
        $courier = User::factory()->courier()->create();
        DeliveryAssignment::create([
            'order_id' => $data['order']->id,
            'courier_id' => $courier->id,
            'status' => 'accepted',
            'assigned_at' => now(),
            'accepted_at' => now(),
        ]);
        app(ChatRoomService::class)->addParticipant($data['room'], $courier, 'courier');
        $this->configureBroadcastAuthForTest();

        $this->actingAs($courier, 'sanctum')
            ->postJson('/broadcasting/auth', [
                'socket_id' => '1234.5678',
                'channel_name' => 'private-orders.'.$data['order']->id,
            ])
            ->assertOk()
            ->assertJsonStructure(['auth']);
    }

    public function test_guest_cannot_authenticate_private_order_channel(): void
    {
        $data = $this->createOrder();
        $this->configureBroadcastAuthForTest();

        $this->postJson('/broadcasting/auth', [
            'socket_id' => '1234.5678',
            'channel_name' => 'private-orders.'.$data['order']->id,
        ])->assertUnauthorized();
    }

    public function test_active_participant_cannot_authenticate_another_orders_channel(): void
    {
        $data = $this->createOrder();
        $other = $this->createOrder();
        $this->configureBroadcastAuthForTest();

        $this->actingAs($data['customer'], 'sanctum')
            ->postJson('/broadcasting/auth', [
                'socket_id' => '1234.5678',
                'channel_name' => 'private-orders.'.$other['order']->id,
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
