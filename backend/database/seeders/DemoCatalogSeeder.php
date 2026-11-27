<?php

namespace Database\Seeders;

use App\Models\MenuCategory;
use App\Models\MenuItem;
use App\Models\Restaurant;
use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

class DemoCatalogSeeder extends Seeder
{
    public function run(): void
    {
        // Pemilik demo. Jika email sudah ada, akun tidak diubah.
        $owner = User::firstOrCreate(
            ['email' => 'demo.restaurant@laparbet.test'],
            [
                'name' => 'Pemilik Warung Demo',
                'password' => Hash::make('DemoLaparbet123!'),
            ],
        );

        $owner->assignRole('restaurant');

        $categories = [
            ['name' => 'Makanan Berat', 'slug' => 'makanan-berat'],
            ['name' => 'Makanan Ringan', 'slug' => 'makanan-ringan'],
            ['name' => 'Minuman', 'slug' => 'minuman'],
        ];

        foreach ($categories as $index => $category) {
            MenuCategory::firstOrCreate(
                ['slug' => $category['slug']],
                [
                    'name' => $category['name'],
                    'is_active' => true,
                    'sort_order' => $index + 1,
                ],
            );
        }

        $restaurant = Restaurant::firstOrCreate(
            ['slug' => 'warung-demo-laparbet'],
            [
                'user_id' => $owner->id,
                'name' => 'Warung Demo LAPARBET',
                'description' => 'Restoran contoh untuk pengujian aplikasi LAPARBET.',
                'phone' => '081234567890',
                'email' => 'demo.restaurant@laparbet.test',
                'address' => 'Jalan Demo, Banda Aceh',
                'province' => 'Aceh',
                'city' => 'Banda Aceh',
                'district' => 'Baiturrahman',
                'postal_code' => '23116',
                'latitude' => 5.5483,
                'longitude' => 95.3238,
                'status' => 'active',
                'is_open' => true,
                'verified_at' => now(),
            ],
        );

        // Pastikan restoran demo dapat muncul di katalog publik.
        $restaurant->update([
            'status' => 'active',
            'is_open' => true,
        ]);

        $items = [
            [
                'category' => 'makanan-berat',
                'name' => 'Nasi Goreng Spesial',
                'description' => 'Nasi goreng dengan telur dan pelengkap.',
                'price' => 25000,
                'preparation_time_minutes' => 15,
            ],
            [
                'category' => 'makanan-berat',
                'name' => 'Mie Aceh',
                'description' => 'Mie Aceh berbumbu rempah.',
                'price' => 28000,
                'preparation_time_minutes' => 20,
            ],
            [
                'category' => 'makanan-ringan',
                'name' => 'Pisang Goreng',
                'description' => 'Pisang goreng hangat.',
                'price' => 12000,
                'preparation_time_minutes' => 10,
            ],
            [
                'category' => 'minuman',
                'name' => 'Es Teh Manis',
                'description' => 'Teh manis dingin.',
                'price' => 7000,
                'preparation_time_minutes' => 5,
            ],
        ];

        foreach ($items as $index => $item) {
            $category = MenuCategory::where('slug', $item['category'])->firstOrFail();

            MenuItem::firstOrCreate(
                [
                    'restaurant_id' => $restaurant->id,
                    'name' => $item['name'],
                ],
                [
                    'menu_category_id' => $category->id,
                    'description' => $item['description'],
                    'price' => $item['price'],
                    'is_available' => true,
                    'preparation_time_minutes' => $item['preparation_time_minutes'],
                    'sort_order' => $index + 1,
                ],
            );
        }

        $this->command?->info('Katalog demo LAPARBET berhasil disiapkan.');
    }
}
