# Fase 10 — Peta, alamat, dan perubahan order

## Peta dan routing

Mobile memakai `flutter_map` 8 dan `latlong2` dengan tile OpenStreetMap (`tile.openstreetmap.org`) dan atribusi kontributor OSM. `OsmRouteMap` dipakai pada form alamat dan ringkasan checkout. Peta menunjukkan marker customer dan restoran, serta geometry OSRM. Jika routing gagal, garis penghubung ditampilkan sebagai garis lurus berwarna abu-abu dan jarak diberi label **Jarak garis lurus (perkiraan)**. Garis tersebut bukan rute jalan. Tidak ada ETA. Informasi jarak tidak mengubah delivery fee.

Endpoint publik tetap `GET /api/v1/public/restaurants/{restaurant}/distance?latitude=...&longitude=...`. `data.restaurant` dan `data.customer` berisi koordinat. Rute OSRM memiliki `route.type=road`, `provider=osrm`, `available=true`, `distance_meters`, `distance_km`, dan GeoJSON geometry dalam urutan `[longitude, latitude]`. Timeout tiga detik, error provider, atau geometry tidak valid menghasilkan `route.type=straight_line_fallback`, `provider=null`, `available=false`, `data.fallback=true`, dan geometry dua titik yang hanya untuk visualisasi garis lurus. Cache enam jam menggunakan koordinat yang dibulatkan lima angka desimal dan menyimpan hasil gagal untuk mencegah request berulang.

Koordinat restoran memakai kolom `restaurants.latitude/longitude` yang telah ada. Seller mengatur titik tersebut pada profil restoran; API memvalidasi rentang koordinat. Customer tidak diminta memakai GPS saat aplikasi dibuka. Di form alamat, tombol lokasi perangkat meminta izin secara eksplisit; penolakan izin tidak menonaktifkan peta manual. Customer mengetuk peta untuk memilih titik, melihat koordinat, dapat mengedit alamat hasil reverse geocoding, lalu mengonfirmasi penyimpanan. Nominatim dipanggil setelah pemilihan titik dengan jeda minimal satu detik dan timeout; kegagalan tidak mencegah input alamat manual. Tile OSM, OSRM, dan Nominatim publik tidak memiliki SLA dan tunduk pada kebijakan penggunaan masing-masing.

## Alamat tersimpan dan snapshot

Migration `2026_11_30_120000_create_customer_addresses_and_order_modification_requests.php` membuat tabel `customer_addresses`; tidak ada tabel alamat duplikat sebelumnya. CRUD berautentikasi tersedia di:

- `GET /api/v1/addresses`
- `POST /api/v1/addresses`
- `PATCH /api/v1/addresses/{address}`
- `DELETE /api/v1/addresses/{address}`

Semua endpoint dibatasi role customer dan ownership. Latitude dan longitude wajib, dipasangkan, dan divalidasi pada rentang `-90..90` serta `-180..180`. Alamat utama dipertahankan saat alamat utama diganti atau dihapus. Checkout Flutter mengirim `address_id`; backend mengambil alamat tersebut dari koleksi pemilik sesi, lalu menyalin nama, telepon, alamat, dan koordinat ke kolom snapshot order yang sudah tersedia. Mengedit alamat tersimpan tidak mengedit order terdahulu. Checkout lama tanpa `address_id` tetap diterima untuk kompatibilitas, tetapi koordinatnya tetap tervalidasi. Cache secure storage lama masih dipakai untuk sesi tanpa token.

## Permintaan perubahan item

Seller pemilik restoran membuat permintaan di `POST /api/v1/restaurants/{restaurant}/orders/{order}/modifications`. Isi `changes` merujuk `order_item_id` yang benar-benar ada di order, dan opsi pengganti dinilai dari katalog serta `MenuCustomizationPricing` backend. Harga dari client tidak diterima. Status order dan pembayaran diperiksa; hanya satu request `pending` dapat dibuat per order.

Customer dan seller dapat membaca request lewat `GET /api/v1/orders/{order}/modifications` (hanya peserta order). Customer pemilik order merespons melalui `POST /api/v1/orders/{order}/modifications/{modification}/respond` dengan `decision=approve|reject` dan catatan opsional. Status yang digunakan: `pending`, `approved`, `rejected`, `expired`; kolom juga mendukung `cancelled`. Permintaan kedaluwarsa sesudah 24 jam. Snapshot sebelum/sesudah, alasan, pembuat, harga, delta, waktu, status finansial, dan catatan tersimpan untuk audit.

Persetujuan mengunci order, request, dan payment; memvalidasi kembali status, snapshot, katalog, harga, availability, dan stok; lalu menerapkan item dan nominal secara atomik. Snapshot yang berubah membuat request `expired`. Double tap atau retry tidak dapat menerapkan request yang sudah terminal. COD mengubah amount pembayaran COD yang masih belum dibayar hanya setelah persetujuan berhasil. Payment Midtrans tanpa selisih dapat diterapkan setelah status `paid` terverifikasi.

**Pembatasan finansial:** integrasi Midtrans saat ini tidak membuat pembayaran tambahan untuk perubahan order dan belum memiliki alur refund otomatis serta konfirmasi refund. Maka perubahan Midtrans dengan harga lebih tinggi atau lebih rendah tetap `pending`, mencatat `additional_payment_unavailable` atau `refund_review_required`, dan endpoint approval menolak penerapan item dengan HTTP 409. Nilai order/payment tidak diubah. Admin harus menindaklanjuti refund secara terpisah; status payment tidak pernah ditandai `refunded` oleh workflow ini. COD dan permintaan tanpa selisih tidak membuat transaksi Midtrans. Tidak ada perubahan aturan payout atau saldo withdrawable.

## Chat dan notifikasi

Seller dapat membuka form dari detail order untuk mengusulkan penghapusan satu item. Endpoint backend juga menerima penggantian menu, quantity, catatan, dan ID kustomisasi, tetapi editor Flutter fase ini belum menyediakan pemilih menu pengganti atau opsi kustomisasi. Notifikasi database dikirim kepada customer dan seller melalui `DomainUserNotification`; observer yang ada menjadwalkan pengiriman FCM setelah commit, sehingga kegagalan FCM tidak menghapus notifikasi database. Chat order menyertakan daftar request terstruktur (ID, status, alasan, snapshot dan nominal) pada konteks room. Kartu tersebut membuka detail order untuk melihat perbandingan dan merespons. Alur ini tidak menulis pesan teks palsu ke riwayat chat.

## Verifikasi

Gunakan PostgreSQL testing terisolasi dan konfigurasi `backend/phpunit.pg-testing.xml`; konfigurasi default menunjuk database testing bernama `laparbet_phase5b_test`. Jangan menjalankan test terhadap database aktif. Filter fase ini: `CustomerAddressTest`, `RestaurantDistanceTest`, dan `OrderModificationTest`. Flutter: dari `mobile`, jalankan `flutter test` dan `flutter analyze`. APK fase ini dibangun dengan build directory terpisah agar APK lokal yang telah ada tidak tertimpa.
