<?php

namespace App\Console\Commands;

use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Validator;

class CreateAdminUser extends Command
{
    protected $signature = 'laparbet:admin:create';

    protected $description = 'Membuat akun administrator LAPARBET secara interaktif';

    public function handle(): int
    {
        $name = trim((string) $this->ask('Nama administrator'));
        $email = strtolower(trim((string) $this->ask('Email administrator')));
        $password = (string) $this->secret('Password administrator');

        $validator = Validator::make([
            'name' => $name,
            'email' => $email,
            'password' => $password,
        ], [
            'name' => ['required', 'string', 'max:120'],
            'email' => ['required', 'email:rfc', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', 'min:12'],
        ]);

        if ($validator->fails()) {
            foreach ($validator->errors()->all() as $error) {
                $this->error($error);
            }

            return self::FAILURE;
        }

        if (! $this->confirm('Buat akun administrator dengan data tersebut?')) {
            $this->warn('Pembuatan administrator dibatalkan.');

            return self::SUCCESS;
        }

        try {
            $user = DB::transaction(function () use ($name, $email, $password): User {
                $user = User::create([
                    'name' => $name,
                    'email' => $email,
                    'password' => Hash::make($password),
                ]);

                $user->assignRole('admin');

                return $user;
            });
        } catch (UniqueConstraintViolationException) {
            $this->error('Email sudah terdaftar. Akun tidak dibuat dan role akun lama tidak diubah.');

            return self::FAILURE;
        }

        $this->info('Akun administrator berhasil dibuat.');
        $this->line('Email: '.$user->email);
        $this->line('Role: admin');

        return self::SUCCESS;
    }
}
