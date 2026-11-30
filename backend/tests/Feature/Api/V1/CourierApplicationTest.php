<?php

namespace Tests\Feature\Api\V1;

use App\Models\CourierApplication;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class CourierApplicationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        // Production throttling stays enabled. Clearing only the test cache
        // prevents one test's limiter counters leaking into the next.
        Cache::flush();
    }

    private function payload(array $overrides = []): array
    {
        return [
            'candidate_name' => 'Budi Kurir', 'phone' => '081234567890', 'email' => 'budi@example.com',
            'address' => 'Jalan Merdeka 1', 'vehicle_type' => 'motorcycle', 'vehicle_plate' => 'BL 1234 AB',
            ...$overrides,
        ];
    }

    private function sellerAndRestaurant(): array
    {
        $seller = User::factory()->restaurant()->create();
        return [$seller, Restaurant::factory()->create(['user_id' => $seller->id, 'status' => 'active'])];
    }

    private function asUser(User $user): self
    {
        $this->app['auth']->forgetGuards();
        $this->actingAs($user, 'sanctum');

        return $this;
    }

    private function asToken(string $token): self
    {
        $this->app['auth']->forgetGuards();
        $this->withToken($token);

        return $this;
    }

    private function asGuest(): self
    {
        $this->app['auth']->forgetGuards();
        $this->flushHeaders();

        return $this;
    }

    private function invitation(User $seller, Restaurant $restaurant, array $payload = []): array
    {
        $response = $this->asUser($seller)->postJson("/api/v1/restaurants/{$restaurant->id}/couriers", $this->payload($payload))->assertCreated()->json('data');
        $this->asGuest();

        return $response;
    }

    private function claim(array $invitation, string $phone = '081234567890', string $email = 'budi@example.com'): array
    {
        return $this->postJson('/api/v1/courier/applications/claim', [
            'token' => $invitation['onboarding_token'], 'phone' => $phone,
            'candidate_name' => 'Budi Kurir', 'email' => $email,
        ])->assertCreated()->json('data');
    }

    private function approval(CourierApplication $application): array
    {
        $admin = User::factory()->admin()->create();
        $approved = $this->asUser($admin)->patchJson("/api/v1/admin/courier-applications/{$application->id}/approve")->assertOk()->json('data');
        $this->asGuest();

        return $approved;
    }

    public function test_new_claimant_recovers_status_activates_and_logs_in(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $claimed = $this->claim($this->invitation($seller, $restaurant));
        $application = CourierApplication::firstOrFail();

        $this->assertArrayNotHasKey('password', $claimed['user']);
        $this->assertSame('Budi Kurir', $claimed['user']['name']);
        $this->assertDatabaseMissing('users', ['email' => 'budi@example.com', 'password' => '']);
        $this->assertSame(64, strlen($claimed['recovery_token']));

        $this->asToken($claimed['token'])->getJson('/api/v1/courier/applications')->assertOk()->assertJsonPath('data.0.id', $application->id);
        $this->asGuest();

        $approved = $this->approval($application);
        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", [
            'activation_token' => $approved['activation_token'], 'password' => 'New-password-123', 'password_confirmation' => 'New-password-123',
        ])->assertCreated()->assertJsonPath('data.user.roles_list', ['courier']);

        $this->postJson('/api/v1/auth/login', ['email' => 'budi@example.com', 'password' => 'New-password-123'])->assertOk();
    }

    public function test_claim_does_not_return_or_store_a_plaintext_password(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $this->claim($this->invitation($seller, $restaurant));

        $user = User::where('email', 'budi@example.com')->firstOrFail();
        $this->assertNotSame('', $user->password);
        $this->assertTrue(Hash::needsRehash($user->password) === false);
        $this->assertStringNotContainsString('password', json_encode($user->toArray()));
    }

    public function test_existing_customer_keeps_identity_password_and_customer_role(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $customer = User::factory()->create(['name' => 'Existing', 'email' => 'existing@example.com', 'phone' => '081234567891', 'password' => 'Existing-password-123']);
        $invite = $this->invitation($seller, $restaurant, ['phone' => '+6281234567891', 'email' => $customer->email]);
        $this->asUser($customer)->postJson('/api/v1/courier/applications/claim-existing', ['token' => $invite['onboarding_token'], 'phone' => '081234567891'])->assertOk();
        $application = CourierApplication::firstOrFail();
        $this->asGuest();

        $approved = $this->approval($application);
        $this->asToken($customer->createToken('existing')->plainTextToken)->postJson("/api/v1/courier/applications/{$application->id}/activate", ['activation_token' => $approved['activation_token']])->assertCreated();
        $this->asGuest();
        $customer->refresh();
        $this->assertTrue($customer->hasRole('customer'));
        $this->assertTrue($customer->hasRole('courier'));
        $this->assertSame('Existing', $customer->name);
        $this->assertSame('existing@example.com', $customer->email);
        $this->assertSame('081234567891', $customer->phone);
        $this->postJson('/api/v1/auth/login', ['email' => $customer->email, 'password' => 'Existing-password-123'])->assertOk();
    }

    public function test_activation_before_approval_is_rejected(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $this->claim($this->invitation($seller, $restaurant));
        $application = CourierApplication::firstOrFail();

        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", [
            'activation_token' => str_repeat('A', 64), 'password' => 'New-password-123', 'password_confirmation' => 'New-password-123',
        ])->assertStatus(409);
    }

    public function test_activation_rejects_invalid_expired_and_used_token(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $this->claim($this->invitation($seller, $restaurant));
        $application = CourierApplication::firstOrFail();
        $approved = $this->approval($application);
        $payload = ['activation_token' => str_repeat('B', 64), 'password' => 'New-password-123', 'password_confirmation' => 'New-password-123'];

        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", $payload)->assertNotFound();

        $application->update(['activation_expires_at' => now()->subMinute()]);
        $payload['activation_token'] = $approved['activation_token'];
        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", $payload)->assertNotFound();

        $application->update(['activation_expires_at' => now()->addDay(), 'activation_token_hash' => hash('sha256', $approved['activation_token'])]);
        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", $payload)->assertCreated();
        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", $payload)->assertNotFound();
    }

    public function test_rejected_and_cancelled_application_cannot_activate(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $this->claim($this->invitation($seller, $restaurant));
        $application = CourierApplication::firstOrFail();
        $admin = User::factory()->admin()->create();
        $this->asUser($admin)->patchJson("/api/v1/admin/courier-applications/{$application->id}/reject", ['reason' => 'Data belum lengkap'])->assertOk();
        $this->asGuest();
        $payload = ['activation_token' => str_repeat('A', 64), 'password' => 'New-password-123', 'password_confirmation' => 'New-password-123'];
        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", $payload)->assertStatus(409);
        $this->claim($this->invitation($seller, $restaurant, ['phone' => '081234567899', 'email' => 'other@example.com']), '081234567899', 'other@example.com');
        $second = CourierApplication::latest('id')->firstOrFail();
        $this->asUser($seller)->postJson("/api/v1/restaurants/{$restaurant->id}/couriers/{$second->id}/cancel")->assertOk();
        $this->asGuest();
        $this->asGuest()->postJson("/api/v1/courier/applications/{$second->id}/activate", $payload)->assertStatus(409);
    }

    public function test_claim_cannot_take_over_existing_email_or_phone(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        User::factory()->create(['email' => 'taken@example.com', 'phone' => '081234567892', 'password' => 'Existing-password-123']);

        $byPhone = $this->invitation($seller, $restaurant, ['phone' => '+6281234567892', 'email' => 'fresh@example.com']);
        $this->postJson('/api/v1/courier/applications/claim', [
            'token' => $byPhone['onboarding_token'], 'phone' => '081234567892',
            'candidate_name' => 'Attacker', 'email' => 'fresh@example.com',
        ])->assertStatus(409);

        $byEmail = $this->invitation($seller, $restaurant, ['phone' => '081234567893', 'email' => 'taken@example.com']);
        $this->postJson('/api/v1/courier/applications/claim', [
            'token' => $byEmail['onboarding_token'], 'phone' => '081234567893',
            'candidate_name' => 'Attacker', 'email' => 'taken@example.com',
        ])->assertStatus(409);

        $this->assertSame(1, User::where('phone', '081234567892')->count());
        $this->assertSame(0, User::where('email', 'fresh@example.com')->count());
    }

    public function test_existing_account_activation_requires_the_owner_session(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $customer = User::factory()->create(['email' => 'owner@example.com', 'phone' => '081234567894', 'password' => 'Existing-password-123']);
        $other = User::factory()->create(['email' => 'other@example.com', 'phone' => '081234567895']);
        $invite = $this->invitation($seller, $restaurant, ['phone' => '081234567894', 'email' => $customer->email]);
        $this->asUser($customer)->postJson('/api/v1/courier/applications/claim-existing', ['token' => $invite['onboarding_token'], 'phone' => '081234567894'])->assertOk();
        $application = CourierApplication::firstOrFail();
        $this->asGuest();
        $approved = $this->approval($application);

        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", ['activation_token' => $approved['activation_token']])->assertNotFound();
        $this->asToken($other->createToken('other')->plainTextToken)->postJson("/api/v1/courier/applications/{$application->id}/activate", ['activation_token' => $approved['activation_token']])->assertNotFound();
        $this->asToken($customer->createToken('owner')->plainTextToken)->postJson("/api/v1/courier/applications/{$application->id}/activate", ['activation_token' => $approved['activation_token']])->assertCreated();
    }

    public function test_session_recovery_uses_recovery_token_without_creating_another_account(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $invite = $this->invitation($seller, $restaurant);
        $claimed = $this->claim($invite);
        $application = CourierApplication::firstOrFail();
        $user = User::where('email', 'budi@example.com')->firstOrFail();
        $user->tokens()->delete();

        $this->asToken($claimed['token'])->getJson('/api/v1/auth/me')->assertUnauthorized();
        $this->asGuest();

        $resumed = $this->postJson('/api/v1/courier/applications/resume', ['recovery_token' => $claimed['recovery_token']])
            ->assertOk()
            ->json('data');

        $this->assertSame($user->id, $resumed['user']['id']);
        $this->assertSame($application->id, $resumed['application']['id']);
        $this->assertSame(1, User::where('phone', '081234567890')->count());

        $this->asToken($resumed['token'])->getJson('/api/v1/courier/applications')
            ->assertOk()
            ->assertJsonPath('data.0.id', $application->id);
        $this->asGuest();

        // The original invitation was consumed by the claim and cannot create a
        // second account; recovery is the safe path.
        $this->postJson('/api/v1/courier/applications/claim', [
            'token' => $invite['onboarding_token'], 'phone' => '081234567890',
            'candidate_name' => 'Budi Kurir', 'email' => 'budi@example.com',
        ])->assertNotFound();
    }

    public function test_recovery_token_expires_and_stops_working_after_activation(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $claimed = $this->claim($this->invitation($seller, $restaurant));
        $application = CourierApplication::firstOrFail();

        $application->update(['recovery_expires_at' => now()->subMinute()]);
        $this->postJson('/api/v1/courier/applications/resume', ['recovery_token' => $claimed['recovery_token']])->assertNotFound();
        $application->update(['recovery_expires_at' => now()->addDay()]);

        $approved = $this->approval($application);
        $this->asGuest()->postJson("/api/v1/courier/applications/{$application->id}/activate", [
            'activation_token' => $approved['activation_token'], 'password' => 'New-password-123', 'password_confirmation' => 'New-password-123',
        ])->assertCreated();

        $this->postJson('/api/v1/courier/applications/resume', ['recovery_token' => $claimed['recovery_token']])->assertNotFound();
    }

    public function test_unclaimed_application_cannot_be_activated(): void
    {
        [$seller, $restaurant] = $this->sellerAndRestaurant();
        $this->asUser($seller)->postJson("/api/v1/restaurants/{$restaurant->id}/couriers", $this->payload())->assertCreated();
        $application = CourierApplication::firstOrFail();
        $this->asGuest();

        $this->postJson("/api/v1/courier/applications/{$application->id}/activate", [
            'activation_token' => str_repeat('C', 64), 'password' => 'New-password-123', 'password_confirmation' => 'New-password-123',
        ])->assertStatus(409);
    }
}
