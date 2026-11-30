# Courier Migration and Backend Test Verification

Tanggal verifikasi: 2026-11-30  
Status akhir: **NOT READY**

Verifikasi ini read-only untuk migration/database. Tidak ada migration, rollback, migrate:fresh, perubahan production, perubahan .env, deploy, commit, atau push.

## 1. Urutan migration

Urutan repository yang relevan:

1. 2026_11_18_133836_create_restaurants_table.php
2. 2026_11_19_100000_create_courier_profiles_table.php
3. 2026_11_19_100001_create_delivery_assignments_table.php
4. 2026_11_30_100000_create_courier_proofs_and_earnings_tables.php
5. 2026_12_01_100000_create_courier_applications.php
6. 2026_12_01_110000_harden_courier_applications.php

Nama final courier adalah:

- backend/database/migrations/2026_12_01_100000_create_courier_applications.php
- backend/database/migrations/2026_12_01_110000_harden_courier_applications.php

Migration create dijalankan sebelum hardening. Nama create asli 2026_12_01_100000 dipertahankan agar environment yang pernah mencatat nama tersebut tidak menganggapnya migration baru akibat rename timestamp.

Dependensi database sesuai:

- users dibuat pada 0001_01_01_000000.
- restaurants dibuat sebelum courier applications dan memiliki FK owner ke users.
- courier_profiles dibuat sebelum approval service menggunakan profile.
- courier_applications memiliki FK ke restaurants dan users.
- delivery_assignments tetap memakai users/order dan tidak mengubah lifecycle assignment.

## 2. Riwayat migration yang diverifikasi

Perintah read-only yang dijalankan dari container app:

php artisan migrate:status

Database container terdeteksi sebagai:

- APP_ENV=local
- DB_CONNECTION=pgsql
- DB_DATABASE=laparbet
- DB_HOST=db
- CACHE_STORE=redis

Status migration pada database tersebut:

- seluruh migration sampai 2026_11_30_130000 berstatus Ran;
- 2026_12_01_100000_create_courier_applications berstatus Pending;
- 2026_12_01_110000_harden_courier_applications berstatus Pending.

Kesimpulan: database lokal/app belum menjalankan migration courier. Database testing terpisah tidak ditemukan; daftar PostgreSQL hanya berisi laparbet dan postgres. Database laparbet tidak dipakai untuk menjalankan test.

Riwayat migration AWS atau environment lain tidak tersedia dari session ini. Karena itu migration create mempertahankan nama original. Hardening dibuat idempotent terhadap kolom/index yang mungkin sudah ada akibat versi remediasi sebelumnya.

## 3. Idempotency, data safety, dan rollback

Migration create:

- menambah users.phone nullable tanpa membuat unique index sebelum preflight;
- membuat courier_applications dengan FK restaurant restrictOnDelete, applicant/actor nullOnDelete, unique token hash, dan indeks query utama;
- rollback hanya drop courier_applications;
- users.phone sengaja dipertahankan agar rollback tidak menghapus data autentikasi.

Migration hardening:

- mendukung PostgreSQL dan SQLite; driver lain ditolak eksplisit;
- membuat users_phone_unique dengan IF NOT EXISTS;
- menambah expires_at dan revoked_at hanya bila kolom belum ada;
- membuat indeks expiry/revocation hanya bila belum ada;
- backfill expires_at untuk token existing berdasarkan created_at + 24 jam;
- membuat partial unique index IF NOT EXISTS untuk restaurant_id/phone pada status pending/approved;
- rollback hanya menghapus partial unique index; kolom hardening dipertahankan untuk menghindari kehilangan audit state.

Partial unique index PostgreSQL dan SQLite menggunakan predicate status IN ('pending','approved'). Rejected/cancelled dapat diajukan kembali. Jika data existing memiliki duplicate active application atau duplicate normalized users.phone, migration harus dihentikan dan data diperbaiki melalui prosedur operasional; migration tidak menghapus data.

Preflight read-only:

php artisan courier:preflight --json

Preflight memeriksa duplicate users.phone, phone kosong/tidak ternormalisasi, duplicate active application, dan expired token yang belum direvoke.

Risiko PostgreSQL:

- unique index tetap dapat menunggu lock dan gagal bila duplicate data ada;
- migration hardening melakukan backfill row-by-row di dalam migration dan perlu diuji terhadap volume production;
- partial unique index perlu direncanakan pada window/lock policy production;
- jalankan preflight dan backup sebelum migration, tanpa migrate:fresh atau rollback production.

## 4. PHP/container environment

Host:

- PHP 8.5.13.
- PDO tidak tersedia.
- pdo_pgsql tidak tersedia.
- pdo_sqlite tidak tersedia.
- Host tidak dapat menjalankan Laravel backend test.

Container app:

- PDO=yes
- pdo_pgsql=yes
- pdo_sqlite=yes
- pgsql=yes
- sqlite3=yes
- mbstring=yes
- openssl=yes
- intl=yes
- bcmath=yes
- redis=yes

Dockerfile backend/docker/php/Dockerfile:20-30 memasang pdo_pgsql, pgsql, bcmath, exif, gd, intl, pcntl, dan zip. pdo_sqlite tidak dipasang di image, tetapi container runtime yang tersedia melaporkan pdo_sqlite=yes; suite yang dijalankan menggunakan SQLite in-memory.

Docker context desktop-linux dan daemon berhasil diakses setelah pemeriksaan read-only. Container yang tersedia adalah app, queue, scheduler, nginx, reverb, PostgreSQL db, Redis, dan storage services.

## 5. Hasil test bertahap

Semua hasil berikut dijalankan di container PHP dengan SQLite in-memory melalui phpunit.xml. Tidak ada test yang memakai database PostgreSQL aplikasi.

Targeted:

- CourierApplicationTest: PASS — 9 tests, 26 assertions.
- CourierAssignmentTest: PASS — 18 tests, 54 assertions.
- RestaurantDistanceTest: PASS — 4 tests, 19 assertions.
- AuthTest: PASS — 8 tests, 36 assertions.
- CourierProfileTest: PASS — 12 tests, 25 assertions.

Full backend:

- PASS — 377 tests, 1,374 assertions, 26.50 seconds.
- Tidak ada failure pada SQLite suite.
- Suite mencakup courier application, dispatch/lifecycle, authentication, courier profile, distance, dan regression fitur pembayaran lainnya. Tidak ada perubahan fitur pembayaran yang dilakukan.

Static verification:

- PHP lint migration/service/controller/test terkait: PASS.
- git diff --check: PASS.

## 6. Test yang belum dapat dijalankan

- PostgreSQL CourierApplicationTest: belum dijalankan karena tidak ada database testing terisolasi.
- PostgreSQL CourierAssignmentTest: belum dijalankan.
- PostgreSQL RestaurantDistanceTest: belum dijalankan.
- PostgreSQL concurrency/unique-index test: belum dijalankan.
- Migration runtime test pada PostgreSQL: belum dijalankan.
- Migration status PostgreSQL yang diverifikasi adalah database local/app laparbet, bukan database testing dan bukan production.

SQLite tidak membuktikan seluruh perilaku PostgreSQL, khususnya locking, SQLSTATE 23505, partial index production, dan concurrency antar koneksi. Karena itu hasil full suite tidak boleh disebut sebagai verifikasi PostgreSQL.

## 7. Rekomendasi deployment

1. Siapkan database PostgreSQL testing terisolasi, berbeda dari laparbet dan production.
2. Jalankan migration status read-only pada database testing; pastikan create tercatat sebelum hardening.
3. Jalankan courier:preflight --json pada snapshot data target.
4. Review duplicate phone/application dan lock/index plan sebelum migration.
5. Jalankan migration melalui prosedur terkontrol setelah backup; jangan menjalankan migration dari session ini.
6. Jalankan targeted dan full backend suite dengan phpunit.pg-testing.xml terhadap database testing PostgreSQL.
7. Tambahkan/eksekusi concurrency test pada dua koneksi PostgreSQL untuk duplicate submission dan concurrent assignment.
8. Pastikan container test memakai image dengan PDO/pdo_pgsql yang sama seperti hasil audit.
9. Setelah PostgreSQL suite lulus, lakukan final smoke test create → claim → confirm → approve → assignment.
10. Jangan memakai database laparbet yang terdeteksi sebagai target testing.

## Status akhir

**NOT READY** — urutan migration final sudah benar dan full backend SQLite suite lulus, tetapi PostgreSQL migration/integrity/concurrency verification belum dapat dilakukan karena belum ada database testing terisolasi.

