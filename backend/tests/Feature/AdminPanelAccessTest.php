<?php

namespace Tests\Feature;

use App\Models\User;
use Filament\Auth\Pages\Login;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Livewire\Livewire;
use Tests\TestCase;

class AdminPanelAccessTest extends TestCase
{
    use RefreshDatabase;

    public function test_admin_can_access_filament_panel(): void
    {
        $admin = User::factory()->admin()->create();

        $this->actingAs($admin)
            ->get('/admin')
            ->assertOk();
    }

    public function test_customer_cannot_access_filament_panel(): void
    {
        $customer = User::factory()->create();

        $this->actingAs($customer)
            ->get('/admin')
            ->assertForbidden();
    }

    public function test_other_roles_cannot_access_filament_panel(): void
    {
        foreach (['restaurant', 'courier'] as $role) {
            $user = User::factory()->{$role}()->create();

            $this->actingAs($user)
                ->get('/admin')
                ->assertForbidden();
        }
    }

    public function test_guest_is_redirected_to_filament_login(): void
    {
        $this->get('/admin')
            ->assertRedirect('/admin/login');
    }

    public function test_admin_can_login_through_filament_login_form(): void
    {
        $admin = User::factory()->admin()->create([
            'email' => 'admin-login@example.com',
            'password' => 'Password123!',
        ]);

        Livewire::test(Login::class)
            ->set('data.email', 'admin-login@example.com')
            ->set('data.password', 'Password123!')
            ->call('authenticate')
            ->assertHasNoFormErrors();

        $this->assertAuthenticatedAs($admin);
    }

    public function test_non_admin_cannot_login_through_filament_login_form(): void
    {
        foreach (['customer', 'restaurant', 'courier'] as $role) {
            $factory = $role === 'customer'
                ? User::factory()
                : User::factory()->{$role}();

            $user = $factory->create(['password' => 'Password123!']);

            Livewire::test(Login::class)
                ->set('data.email', $user->email)
                ->set('data.password', 'Password123!')
                ->call('authenticate');

            $this->assertGuest();
        }
    }
}
