<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('roles', function (Blueprint $table): void {
            $table->id();
            $table->string('name', 50);
            $table->string('slug', 50)->unique();
            $table->timestamps();
        });

        Schema::create('role_user', function (Blueprint $table): void {
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('role_id')->constrained()->cascadeOnDelete();

            $table->primary(['user_id', 'role_id']);
        });

        $roleNames = ['customer', 'restaurant', 'courier', 'admin'];

        if (Schema::hasColumn('users', 'role')) {
            $existingRoles = DB::table('users')
                ->whereNotNull('role')
                ->distinct()
                ->pluck('role')
                ->all();

            $roleNames = array_unique(array_merge($roleNames, $existingRoles));
        }

        foreach ($roleNames as $roleName) {
            DB::table('roles')->insertOrIgnore([
                'name' => ucfirst($roleName),
                'slug' => $roleName,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        if (Schema::hasColumn('users', 'role')) {
            $users = DB::table('users')
                ->select(['id', 'role'])
                ->whereNotNull('role')
                ->get();

            foreach ($users as $user) {
                $roleId = DB::table('roles')
                    ->where('slug', $user->role)
                    ->value('id');

                if ($roleId) {
                    DB::table('role_user')->insertOrIgnore([
                        'user_id' => $user->id,
                        'role_id' => $roleId,
                    ]);
                }
            }

            Schema::table('users', function (Blueprint $table): void {
                $table->dropIndex(['role']);
                $table->dropColumn('role');
            });
        }
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table): void {
            $table->string('role', 20)->default('customer')->index();
        });

        $assignments = DB::table('role_user')
            ->join('roles', 'roles.id', '=', 'role_user.role_id')
            ->select('role_user.user_id', 'roles.slug')
            ->orderBy('role_user.user_id')
            ->orderBy('roles.slug')
            ->get();

        foreach ($assignments as $assignment) {
            DB::table('users')
                ->where('id', $assignment->user_id)
                ->update(['role' => $assignment->slug]);
        }

        Schema::dropIfExists('role_user');
        Schema::dropIfExists('roles');
    }
};
