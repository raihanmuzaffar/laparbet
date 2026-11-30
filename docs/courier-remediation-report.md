# Courier Remediation Report

Tanggal: 2026-11-30  
Status: **NOT READY**

## Temuan awal

Audit awal menemukan token onboarding tanpa expiry dan tanpa throttle, token plaintext di response seller, race condition duplicate application, self-approval, migration production yang belum safe, cache contamination pada dua distance test, serta coverage dispatch/Flutter yang kurang.

## Perbaikan diterapkan

- Token application memiliki masa berlaku 24 jam, revoked_at, hash-only storage, single-use atomic claim, dan rate limit berbasis IP/token.
- Token plaintext hanya dikembalikan pada response create untuk one-time display; list/detail tidak mengandung token atau hash.
- Existing account tidak lagi diambil alih. Claim dengan email existing wajib memakai password akun dan phone yang cocok; nama/email existing tidak ditimpa.
- Nomor telepon dinormalisasi dan divalidasi sebelum pengecekan unique; nomor kosong/format invalid ditolak.
- Partial unique index mencegah restaurant_id/phone duplikat pada pending/approved. Unique violation diterjemahkan menjadi HTTP 409.
- Claim, confirm, cancel, approve, dan reject memakai transaksi/row lock yang relevan. Cancel merevoke token.
- Admin tidak dapat approve application dari restorannya sendiri atau restoran nonaktif. Seller tidak dapat mendaftarkan nomor teleponnya sendiri.
- Assignment baru menolak restaurant suspended/soft-deleted/nonaktif; lifecycle assignment existing tidak dihapus.
- Distance test membersihkan cache array pada setiap setup tanpa mengubah cache/fallback production.
- AuthGate me-refresh user saat aplikasi resumed agar role courier setelah approval terlihat tanpa reinstall/re-register. Flutter form memvalidasi phone dan mounted checks diperbaiki.

## File utama yang diubah

- Backend: CourierApplicationService, CourierApplicationController, AuthController, AdminCourierController, AppServiceProvider, CourierApplication model, routes/api.php.
- Database: migration hardening baru dan command read-only preflight.
- Tests: CourierApplicationTest, CourierAssignmentTest, RestaurantDistanceTest.
- Flutter: AuthGate, courier onboarding/status, seller courier screen, ApiClient.
- Dokumentasi: courier-recruitment.md dan audit follow-up.

## Migration baru

backend/database/migrations/2026_12_01_110000_harden_courier_applications.php

Migration menambah expires_at/revoked_at, indeks expiry/revocation, dan partial unique index PostgreSQL/SQLite untuk pending/approved. Migration melakukan backfill expiry berdasarkan created_at untuk token existing, tetapi tidak menghapus atau mengubah users.phone. Rollback hanya membuang kolom hardening/index tersebut.

Preflight read-only: php artisan courier:preflight --json

Pemeriksaan mencakup duplicate users.phone, phone kosong/tidak ternormalisasi, duplicate active application, dan expired token yang belum direvoke. Hasil non-zero data harus diselesaikan sebelum migration production.

## Strategi keamanan token

Token dibuat acak, hanya SHA-256 hash disimpan, berlaku 24 jam, dapat direvoke saat cancel, dan di-null-kan setelah claim. Claim invalid/expired/revoked/phone mismatch memakai pesan generik. Belum ada SMS/email/WhatsApp provider; sistem tidak mengklaim token telah dikirim. Seller menerima one-time display dan harus mengirimkannya secara pribadi. Logging token plaintext tidak ditambahkan.

## Aturan nomor telepon

Representasi canonical adalah format Indonesia 0 diikuti 9–14 digit. Prefix 62/+62 dinormalisasi ke 0. Pending dan approved tidak boleh memiliki phone yang sama pada restaurant yang sama; rejected/cancelled dapat diajukan lagi. users.phone tetap unique global. Existing account harus membuktikan kepemilikan melalui password dan phone yang cocok.

## Strategi concurrency

Partial unique index menjadi enforcement database karena row yang belum ada tidak dapat dikunci oleh lockForUpdate(). Service tetap memakai transaksi, row lock untuk state transitions, dan menangani SQLSTATE 23505/23000 sebagai 409. Test concurrency penuh memerlukan PostgreSQL terisolasi.

## Hasil testing

- flutter test: PASS, 43 tests.
- flutter analyze: PASS, no issues found.
- php -l pada service/controller/provider/migration/command: PASS.
- git diff --check: PASS.
- Backend targeted test command php artisan test --filter='CourierApplicationTest|RestaurantDistanceTest': NOT RUN, berhenti sebelum test karena environment PHP tidak memiliki ekstensi PDO (Class PDO not found).
- Backend full test, PostgreSQL integrity/concurrency tests, dan dispatch regression belum dapat dijalankan karena blocker environment tersebut.
- Docker daemon juga tidak dapat diinspeksi karena permission denied pada Docker socket.

Tidak ada klaim bahwa seluruh backend test berhasil.

## Risiko tersisa

- Backend PostgreSQL tests dan concurrency proof belum terverifikasi runtime.
- Migration production belum dijalankan dan belum diverifikasi pada snapshot production; perlu backup, preflight, review lock/index, dan approval operasional.
- Token masih harus dipindahkan manual oleh seller sampai provider SMS/email/WhatsApp resmi tersedia.
- Belum ada Flutter integration test khusus deep-link unauthorized dan status approval end-to-end.

## Instruksi deployment manual

1. Backup database dan review migration order; jangan menjalankan migration dari session ini.
2. Jalankan php artisan courier:preflight --json pada database target dalam mode read-only.
3. Selesaikan duplicate/non-normalized phone dan active application duplicate sebelum migration.
4. Review lock/index plan PostgreSQL; partial unique index tidak boleh dibangun saat data conflict.
5. Jalankan migration melalui prosedur deployment terkontrol, bukan migrate:fresh/drop/truncate.
6. Rebuild/restart image PHP app, queue, scheduler, dan Reverb sesuai prosedur; jangan menjalankan compose down -v.
7. Pastikan OSRM outbound HTTPS, logging redaction, secret management, dan kanal token manual tersedia.
8. Jalankan PostgreSQL backend suite, Flutter tests/analyze, lalu smoke test create -> claim -> confirm -> approve -> assignment.

## Status

**NOT READY** — remediasi kode sudah diterapkan, tetapi verifikasi backend PostgreSQL dan concurrency belum bisa dilakukan karena ekstensi PDO/environment test tidak tersedia.
