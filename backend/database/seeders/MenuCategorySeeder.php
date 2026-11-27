<?php

namespace Database\Seeders;

use App\Models\MenuCategory;
use Illuminate\Database\Seeder;

class MenuCategorySeeder extends Seeder
{
    public function run(): void
    {
        $categories = [
            ['name' => 'Makanan Berat', 'slug' => 'makanan-berat'],
            ['name' => 'Makanan Ringan', 'slug' => 'makanan-ringan'],
            ['name' => 'Ayam dan Bebek', 'slug' => 'ayam-dan-bebek'],
            ['name' => 'Seafood', 'slug' => 'seafood'],
            ['name' => 'Mie dan Pasta', 'slug' => 'mie-dan-pasta'],
            ['name' => 'Fast Food', 'slug' => 'fast-food'],
            ['name' => 'Minuman', 'slug' => 'minuman'],
            ['name' => 'Kopi dan Teh', 'slug' => 'kopi-dan-teh'],
            ['name' => 'Roti dan Kue', 'slug' => 'roti-dan-kue'],
            ['name' => 'Dessert', 'slug' => 'dessert'],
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
    }
}
