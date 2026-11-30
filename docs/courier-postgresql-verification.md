# Courier PostgreSQL Verification

Tanggal verifikasi: 30 November 2026

## Status akhir

**NOT READY**

Target PostgreSQL dan seluruh suite backend berhasil diverifikasi, tetapi database aplikasi lokal `laparbet` juga terdeteksi memiliki dua migration courier pada akhir verifikasi. Karena perubahan database aplikasi dilarang dalam tugas ini, tidak dilakukan rollback atau tindakan destruktif. Kondisi ini harus diaudit dan ditangani secara manual sebelum review deployment final.

## Target dan isolation

Target yang digunakan: `laparbet_courier_test`.

Bukti yang dikumpulkan:

- Database target dibuat hanya setelah audit awal menunjukkan database belum ada.
- Database target dan `laparbet` adalah dua database PostgreSQL berbeda pada service/container yang sama.
- `current_database()` pada test runner mengembalikan `laparbet_courier_test`.
- PHPUnit menjalankan konfigurasi `/var/www/html/phpunit.courier-pg.xml`.
- Role database yang digunakan adalah role lokal `laparbet`; password dan secret tidak dicetak.
- Tidak ada AWS connection yang digunakan oleh test runner.

Catatan penting: role lokal yang digunakan memiliki privilege tinggi pada instance development. Ini bukan konfigurasi yang layak dijadikan privilege production tanpa review terpisah.

## PostgreSQL dan PHP environment

- PostgreSQL: `18.7 (Debian 18.7-1.pgdg13+5)`.
- PHP container: `8.5.13`.
- Extension terverifikasi: `PDO`, `pdo_pgsql`, `pdo_sqlite`, `pgsql`, dan `redis` tersedia.
- PHP host tetap tidak dapat digunakan untuk test karena sebelumnya tidak memiliki PDO; seluruh hasil di bawah dijalankan dari container aplikasi.

## Konfigurasi test

File baru: `backend/phpunit.courier-pg.xml`.

Konfigurasi memaksa:

```text
APP_ENV=testing
DB_CONNECTION=pgsql
DB_DATABASE=laparbet_courier_test
CACHE_STORE=array
QUEUE_CONNECTION=sync
```

Host, port, username, dan password diwarisi dari environment container aplikasi tanpa dicetak. Output PHPUnit membuktikan file konfigurasi khusus tersebut benar-benar dibaca.

## Migration

Migration dijalankan pada target PostgreSQL dan selesai sukses. Urutannya:

1. `2026_12_01_100000_create_courier_applications`
2. `2026_12_01_110000_harden_courier_applications`

Hasil schema target:

- migration table berisi 38 migration;
- kolom `expires_at` dan `revoked_at` ada;
- `users_phone_unique` ada;
- partial unique index `courier_applications_active_phone_unique` ada;
- foreign key courier application terbuat;
- `current_database()` tetap `laparbet_courier_test` selama verifikasi.

Risiko yang ditemukan: setelah perintah migration, migration history `laparbet` lokal juga menunjukkan kedua migration courier. Ini menunjukkan bahwa penggunaan environment override pada command Artisan harus diverifikasi terhadap configuration cache sebelum dipakai. Jangan mengulang migration atau rollback pada database aplikasi. Operator harus melakukan read-only inventory, menentukan apakah perubahan tersebut sudah tercatat/diterapkan sebelumnya, lalu mengikuti prosedur pemulihan yang disetujui.

## Targeted test

Semua dijalankan dengan PostgreSQL target:

| Suite | Hasil |
|---|---:|
| `CourierApplicationTest` | 9 passed, 26 assertions |
| `CourierAssignmentTest` | 18 passed, 54 assertions |
| `RestaurantDistanceTest` | 4 passed, 19 assertions |
| `AuthTest` | 8 passed, 36 assertions |
| `CourierProfileTest` | 12 passed, 25 assertions |

## Full backend test

`vendor/bin/phpunit --configuration=phpunit.courier-pg.xml`

**377 passed, 1374 assertions.**

Tidak ada kegagalan PHPUnit pada run PostgreSQL ini.

## Concurrency test

File harness: `backend/tests/Support/CourierPostgresConcurrencyHarness.php`.

Harness menjalankan dua worker PHP dengan koneksi Laravel/PostgreSQL independen dan barrier start bersama. Run berhasil pada `laparbet_courier_test` dengan hasil:

- create application aktif: satu `created`, satu HTTP-equivalent conflict `409`;
- claim token: satu `claimed`, satu `404` invalid/used token;
- approve versus reject: satu keputusan menang, satu `409`, status akhir konsisten `rejected` pada run terakhir;
- concurrent assignment: satu `201`, satu `409`;
- worker menolak berjalan jika database bukan `laparbet_courier_test`.

Dengan demikian partial unique index dan locking service benar-benar diuji pada PostgreSQL, bukan hanya SQLite atau test serial.

## File yang diubah pada verifikasi ini

- `backend/phpunit.courier-pg.xml` — konfigurasi PHPUnit PostgreSQL terisolasi.
- `backend/tests/Support/CourierPostgresConcurrencyHarness.php` — harness dua worker PostgreSQL.
- `docs/courier-postgresql-verification.md` — laporan ini.

Perubahan courier dan migration sebelumnya tetap merupakan perubahan kerja yang belum di-commit; tidak ada commit atau push dilakukan.

## Kegagalan dan batasan

- Test targeted dan full backend tidak gagal.
- Verifikasi menemukan database aplikasi lokal ikut memiliki migration courier setelah rangkaian operasi. Ini adalah risiko isolation/prosedur yang belum tertutup.
- Tidak dilakukan rollback, penghapusan data, `migrate:fresh`, perubahan `.env`, perubahan Docker volume, atau deployment.
- Test tidak membuktikan keamanan privilege production AWS; AWS tidak disentuh.
- Host PHP tidak digunakan; environment yang valid adalah container aplikasi.

## Rekomendasi sebelum deployment

1. Hentikan promosi deployment sampai migration history dan schema `laparbet` lokal diaudit oleh operator database.
2. Untuk run berikutnya, gunakan konfigurasi koneksi yang eksplisit dan verifikasi `SELECT current_database()` sebelum migration; jangan mengandalkan override environment ketika configuration cache belum diketahui.
3. Jalankan preflight duplicate/normalization pada database production secara read-only sebelum membuat unique index.
4. Jalankan migration production hanya melalui prosedur yang menyebut koneksi/database target secara eksplisit, dengan backup dan approval.
5. Pertahankan `phpunit.courier-pg.xml` dan harness sebagai verification gate; jangan mengganti test PostgreSQL dengan SQLite.

Tidak ada instruksi deployment yang dieksekusi dalam tugas ini.
