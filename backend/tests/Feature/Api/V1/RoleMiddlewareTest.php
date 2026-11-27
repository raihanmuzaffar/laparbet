<?php

namespace Tests\Feature\Api\V1;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Route;
use Tests\TestCase;

class RoleMiddlewareTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        Route::middleware(['auth:sanctum', 'role:customer'])
            ->get('/_testing/roles/customer', fn () => response()->json(['success' => true]));

        Route::middleware(['auth:sanctum', 'role:restaurant'])
            ->get('/_testing/roles/restaurant', fn () => response()->json(['success' => true]));

        Route::middleware(['auth:sanctum', 'role:courier'])
            ->get('/_testing/roles/courier', fn () => response()->json(['success' => true]));

        Route::middleware(['auth:sanctum', 'role:admin'])
            ->get('/_testing/roles/admin', fn () => response()->json(['success' => true]));

        Route::middleware(['auth:sanctum', 'role:admin,restaurant'])
            ->get('/_testing/roles/admin-restaurant', fn () => response()->json(['success' => true]));
    }

    public function test_customer_can_access_customer_route(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('test-token')->plainTextToken;

        $this->withToken($token)
            ->getJson('/_testing/roles/customer')
            ->assertOk();
    }

    public function test_customer_cannot_access_restaurant_route(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('test-token')->plainTextToken;

        $this->withToken($token)
            ->getJson('/_testing/roles/restaurant')
            ->assertForbidden();
    }

    public function test_restaurant_can_access_multi_role_route(): void
    {
        $user = User::factory()->restaurant()->create();

        $this->assertTrue($user->hasRole('customer'));
        $this->assertTrue($user->hasRole('restaurant'));

        $token = $user->createToken('test-token')->plainTextToken;

        $this->withToken($token)
            ->getJson('/_testing/roles/customer')
            ->assertOk();

        $this->withToken($token)
            ->getJson('/_testing/roles/restaurant')
            ->assertOk();

        $this->withToken($token)
            ->getJson('/_testing/roles/admin-restaurant')
            ->assertOk();
    }

    public function test_customer_cannot_access_multi_role_route(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('test-token')->plainTextToken;

        $this->withToken($token)
            ->getJson('/_testing/roles/admin-restaurant')
            ->assertForbidden();
    }

    public function test_role_route_requires_authentication(): void
    {
        $this->getJson('/_testing/roles/admin')
            ->assertUnauthorized();
    }
}
