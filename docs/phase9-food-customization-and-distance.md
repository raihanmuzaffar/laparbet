# Fase 9: customization dan jarak

## Data

PostgreSQL tetap menjadi sumber data transaksi. `menu_customization_groups` menyimpan grup pilihan per menu; `menu_customization_options` menyimpan opsi, tambahan harga, urutan, dan availability. Cart menyimpan pilihan option ID, hash pilihan, dan catatan. Order item menyimpan `customization_snapshot` JSON supaya riwayat tidak bergantung pada katalog yang nanti berubah.

Harga client hanya untuk preview. `MenuCustomizationPricing` memvalidasi bahwa semua opsi termasuk menu yang sama, tersedia, dan memenuhi min/max grup; harga cart dan checkout selalu dihitung dari record database. Checkout menyalin label/harga opsi ke snapshot dan memasukkan harga pilihan ke subtotal. COD dan Midtrans menerima nilai order yang sama melalui alur pembayaran yang telah ada.

## API

- `GET /api/v1/public/menu-items/{menuItem}/customizations`: grup dan pilihan publik.
- `POST /api/v1/cart/items`: menerima `customization_option_ids` dan `notes` selain menu dan quantity.
- `GET /api/v1/cart`: mengembalikan preview pilihan dan harga cart.
- `GET /api/v1/restaurants/{restaurant}/menu-items/{menuItem}`: seller mengambil grup dan opsi yang telah disimpan.
- `PUT /api/v1/restaurants/{restaurant}/menu-items/{menuItem}/customization-groups`: seller mengelola grup dan opsi; principal seller harus memiliki restaurant/menu.
- `GET /api/v1/public/restaurants/{restaurant}/distance?latitude=...&longitude=...`: routing jalan OSRM publik; response membedakan `route.type=road` dan `straight_line_fallback`.

## Availability dan ketersediaan

Seller mengubah availability opsi melalui endpoint group tersebut (`is_available=false` untuk habis sementara). Catalog mengembalikan ketersediaan opsi. Cart tetap dapat dibaca dengan pilihan yang kemudian habis, tetapi checkout menolak opsi yang tidak lagi tersedia. Menu sendiri menggunakan status `is_available` yang sudah ada.

## Jarak

Restaurant coordinates sudah berada di tabel restaurant; delivery coordinates masuk ke order snapshot yang ada. Endpoint mencoba OSRM `router.project-osrm.org` dan cache hasilnya enam jam. Jika provider timeout/tidak tersedia, hanya garis lurus haversine yang dikembalikan sebagai fallback. Jarak tersebut informasi; delivery fee saat ini tetap aturan nol yang sudah digunakan checkout dan tidak dihitung ulang dari rute.

## Batas implementasi fase ini

Flutter customer menampilkan kustomisasi pada detail menu, item cart menampilkan pilihan, chat menampilkan konteks item order dan quick actions. Seller dapat mengatur grup dan opsi melalui editor pada form menu. Peta rute restaurant-ke-customer dan peta untuk memilih titik alamat belum dibuat; checkout menampilkan ringkasan jarak/rute saja. Routing memakai layanan OSRM publik tanpa SLA; fallback tidak menampilkan estimasi waktu jalan. Belum ada workflow perubahan item berbayar atau refund; harga order tidak diubah setelah order dibuat.

Untuk test backend gunakan hanya PostgreSQL yang secara eksplisit disiapkan untuk testing, bukan koneksi `.env` proyek.
