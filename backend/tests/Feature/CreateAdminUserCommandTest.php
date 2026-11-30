<?php

namespace Tests\Feature;

use App\Models\Role;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class CreateAdminUserCommandTest extends TestCase
{
    use RefreshDatabase;

    public function test_command_creates_admin_user_with_hashed_password_and_role(): void
    {
        $this->artisan('laparbet:admin:create')
            ->expectsQuestion('Nama administrator', 'Admin LAPARBET')
            ->expectsQuestion('Email administrator', 'admin@example.com')
            ->expectsQuestion('Password administrator', 'Password123!')
            ->expectsConfirmation('Buat akun administrator dengan data tersebut?', 'yes')
            ->assertSuccessful();

        $user = User::where('email', 'admin@example.com')->firstOrFail();

        $this->assertTrue($user->hasRole('admin'));
        $this->assertNotSame('Password123!', $user->password);
        $this->assertTrue(Hash::check('Password123!', $user->password));
        $this->assertDatabaseHas('roles', ['slug' => 'admin']);
    }

    public function test_command_creates_admin_role_only_once_for_multiple_admins(): void
    {
        foreach (['first-admin@example.com', 'second-admin@example.com'] as $email) {
            $this->artisan('laparbet:admin:create')
                ->expectsQuestion('Nama administrator', 'Admin LAPARBET')
                ->expectsQuestion('Email administrator', $email)
                ->expectsQuestion('Password administrator', 'Password123!')
                ->expectsConfirmation('Buat akun administrator dengan data tersebut?', 'yes')
                ->assertSuccessful();
        }

        $this->assertSame(1, Role::where('slug', 'admin')->count());
        $this->assertSame(2, User::whereHas('roles', fn ($query) => $query->where('slug', 'admin'))->count());
    }

    public function test_command_does_not_create_duplicate_account_or_change_existing_roles(): void
    {
        $existingUser = User::factory()->create([
            'email' => 'existing@example.com',
        ]);

        $this->artisan('laparbet:admin:create')
            ->expectsQuestion('Nama administrator', 'Admin LAPARBET')
            ->expectsQuestion('Email administrator', 'existing@example.com')
            ->expectsQuestion('Password administrator', 'Password123!')
            ->assertFailed();

        $this->assertSame(1, User::where('email', 'existing@example.com')->count());
        $this->assertFalse($existingUser->fresh()->hasRole('admin'));
        $this->assertTrue($existingUser->fresh()->hasRole('customer'));
    }

    public function test_command_does_not_create_account_when_cancelled(): void
    {
        $this->artisan('laparbet:admin:create')
            ->expectsQuestion('Nama administrator', 'Admin LAPARBET')
            ->expectsQuestion('Email administrator', 'cancelled@example.com')
            ->expectsQuestion('Password administrator', 'Password123!')
            ->expectsConfirmation('Buat akun administrator dengan data tersebut?', 'no')
            ->assertSuccessful();

        $this->assertDatabaseMissing('users', ['email' => 'cancelled@example.com']);
    }
}
