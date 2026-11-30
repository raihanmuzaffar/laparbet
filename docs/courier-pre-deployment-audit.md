# Audit Pre-Deployment Sistem Pendaftaran Kurir

Tanggal audit: 2026-11-30  
Status akhir: **NOT READY**

Audit ini read-only. Migration tidak dijalankan, database tidak diubah, Docker Compose tidak dihentikan, .env tidak diubah, dan deployment tidak dilakukan. Perubahan fitur yang sudah ada di worktree diaudit apa adanya.

## Ringkasan

Alur dasar sudah terhubung: seller membuat application, calon melakukan claim, calon mengonfirmasi data, admin approve/reject, lalu dispatch memeriksa relasi approved antara kurir dan restoran. Sistem belum layak production karena token onboarding tidak memiliki expiry, token dikembalikan melalui response seller, duplicate submission belum aman terhadap race, migrasi production belum dipreflight, dan dua test distance terpengaruh cache.

## 1. Temuan keamanan

### Kritis: token onboarding bocor dan tidak expiry

Bukti:

- backend/app/Http/Controllers/Api/V1/CourierApplicationController.php:34-38 mengembalikan onboarding_token pada response seller.
- mobile/lib/features/seller/screens/seller_courier_screen.dart:82-91 menampilkan token plaintext di dialog.
- backend/app/Services/CourierApplicationService.php:19-20,45,124-130 membuat token acak dan menyimpan SHA-256 hash, tetapi tidak memiliki expires_at.
- backend/app/Services/CourierApplicationService.php:70-76 menghapus hash setelah claim, sehingga single-use sudah diterapkan.
- backend/app/Models/CourierApplication.php:16 menyembunyikan hash dari serialisasi.

Hash dan single-use sudah benar secara arah, tetapi plaintext berada di JSON/UI dan berisiko masuk ke client/proxy/access log atau screenshot. Tidak ada expiry, revocation khusus, atau throttle claim. Route public di backend/routes/api.php:125 tidak memakai throttle; validasi token hanya dilakukan di controller:79-87.

### Tinggi: race condition duplicate application

CourierApplicationService.php:22-46 memakai lockForUpdate()->exists(). Jika dua transaksi paralel mencari baris yang belum ada, tidak ada row yang dapat dikunci; keduanya dapat insert. Migration hanya membuat indeks biasa di 2026_12_01_100000_create_courier_applications.php:37-39, bukan unique constraint untuk kombinasi restaurant/phone aktif. Test CourierApplicationTest.php:57-62 hanya menguji request serial.

### Tinggi: self-approval belum ditutup eksplisit

Ownership seller diperiksa di CourierApplicationController.php:115-118. Approval memakai middleware role:admin di routes/api.php:329-336, dan service hanya menerima application pending yang sudah claimed/confirmed (CourierApplicationService.php:83-90).

Namun tidak ada guard bahwa admin bukan owner restoran. User dengan role restaurant dan admin dapat menyetujui application restorannya sendiri. Seller juga dapat mendaftarkan nomor telepon akun yang sudah ada (CourierApplicationService.php:31-46), termasuk dirinya sendiri; application langsung terhubung tanpa token. Kebijakan ini harus ditegakkan di service.

### Sedang: identitas claim

CourierApplicationService.php:58-68 memverifikasi token + nomor telepon, tetapi nama dan email berasal dari input claim. Ini adalah bearer invitation, bukan verifikasi kepemilikan nomor. Tanpa expiry/OTP, pemegang token dan nomor dapat membuat identitas/email baru.

Approval/rejection menggunakan transaksi dan row lock (CourierApplicationService.php:85-121), dan claim menghapus token dalam transaksi (:54-80). Sebaliknya cancel seller tidak memakai transaksi/row lock (CourierApplicationController.php:48-54), sehingga dapat berlomba dengan confirm/approve.

## 2. Temuan integritas database

### Foreign key, indeks, cascade, dan relasi

Migration backend/database/migrations/2026_12_01_100000_create_courier_applications.php:15-40 memiliki:

- restaurant -> restaurants dengan restrictOnDelete;
- applicant dan actor -> users dengan nullOnDelete;
- unique hash token;
- indeks restaurant/status, phone/status, dan applicant/status.

Relasi sesuai:

- Restaurant::courierApplications(): backend/app/Models/Restaurant.php:80-83;
- User::courierApplications(): backend/app/Models/User.php:67-70;
- application relations: backend/app/Models/CourierApplication.php:21-23;
- approval membuat role/profile: CourierApplicationService.php:97-107;
- profile user unique + restrict: 2026_11_19_100000_create_courier_profiles_table.php:14-17.

restrictOnDelete menjaga history application dan mencegah penghapusan toko yang masih punya riwayat. Restaurant memakai soft delete (2026_11_18_133836_create_restaurants_table.php:45-46), sehingga delete biasa tidak menghapus history. nullOnDelete mempertahankan history tetapi menghilangkan FK actor/applicant jika user dihapus.

### Nomor telepon dan duplikasi

Migration menambah users.phone nullable unique (:11-13), sedangkan application menyimpan phone biasa (:20). Normalisasi di CourierApplicationService.php:124-130 tidak memastikan hasil non-empty atau format valid. Validasi unique:users,phone di AuthController.php:16-28 dilakukan sebelum normalisasi; proteksi akhirnya bergantung pada pengecekan kedua dan unique index.

Aturan saat ini menolak nomor sama pada restoran yang sama hanya untuk status pending/approved; rejected/cancelled dapat diajukan ulang. Aturan ini belum atomik dan tidak dijamin database. Unique global users.phone konsisten hanya bila phone adalah identity global; seorang user tetap boleh memiliki approved application di banyak restoran.

### Production safety dan tanggal migration

- Migration bernama 2026_12_01_100000... lebih maju satu hari dari tanggal audit. File dibuat 2026-11-30; status batch deployment tanggal ini perlu diputuskan eksplisit.
- Penambahan unique index pada users.phone memerlukan preflight duplicate/non-normalized phone, estimasi lock/index build, dan rencana deployment production.
- Tidak ada backfill/cleanup existing data.
- down() di migration:43-49 menghapus kolom phone dari seluruh users; rollback dapat kehilangan data.
- Status, vehicle type, dan lifecycle timestamp belum punya database constraint; validasi hanya HTTP/service.

## 3. Temuan dispatch

AdminCourierController::assignCourier() mengunci order dan memvalidasi role courier, profile, verified, available, lalu approved application untuk pasangan restoran-kurir (backend/app/Http/Controllers/Api/V1/AdminCourierController.php:199-261). Manipulasi order/courier ID tidak dapat melewati pemeriksaan tersebut melalui endpoint admin normal.

Courier assignment actions memeriksa ownership assignment dan status dengan row lock (backend/app/Http/Controllers/Api/V1/CourierAssignmentController.php:88-105,135-163,177-193,216-232,254-277). Availability juga mensyaratkan verified dan menolak offline saat ada assignment aktif (CourierProfileController.php:95-125). Pickup/start/complete tetap membatasi platform_courier (CourierAssignmentController.php:192-193,231-232,269-270), sehingga pickup dan restaurant_delivery tidak terlihat terubah oleh fitur ini.

Risiko:

- approved application tidak otomatis dicabut saat restoran suspended/soft-deleted;
- relasi assignment tidak memiliki FK ke application; konsistensi bergantung query service;
- belum ada test eksplisit untuk suspended/deleted restaurant, revoked relationship, dan concurrent assignment.

## 4. Temuan Flutter

Alur yang sudah ada:

- role kurir membuka onboarding: mobile/lib/features/auth/screens/role_screen.dart:21-30,93-102;
- onboarding validasi dan claim: courier_onboarding_screen.dart:55-89,168-228;
- Sanctum token hasil claim disimpan: mobile/lib/services/api_client.dart:530-555;
- status application dimuat dan confirm pending ditampilkan: courier_applications_screen.dart:27-47,134-140;
- dashboard seller memakai restaurant ID: seller_courier_screen.dart:63-106.

Risiko:

- Setelah claim, user masih role customer (CourierApplicationService.php:63-70). AuthGate memilih dashboard berdasarkan roles_list saat ini (mobile/lib/features/auth/auth_gate.dart:105-131), sehingga approval baru tampak setelah refresh / auth/me / login ulang. Dokumentasi mengakui ini di docs/courier-recruitment.md:58.
- Backend melindungi dashboard dan assignment dengan role:courier (backend/routes/api.php:81-107), jadi customer tidak dapat membuka API melalui ID/deep link. Namun belum ada Flutter integration test untuk deep link/route langsung.
- Seller form hanya required/non-empty (seller_courier_screen.dart:330-345), sementara server tidak menolak phone yang setelah normalisasi menjadi kosong.
- seller_courier_screen.dart:34-38 melakukan setState sebelum pemeriksaan mounted, berisiko error bila screen ditutup saat loading.
- Status screen hanya confirm data yang sudah diterima response (courier_applications_screen.dart:57-73); perubahan admin memerlukan reload manual.

## 5. Analisis dua test gagal

Test:

- backend/tests/Feature/Api/V1/RestaurantDistanceTest.php:28-41 — distance returns explicit straight line fallback when osrm fails;
- backend/tests/Feature/Api/V1/RestaurantDistanceTest.php:43-51 — distance discards invalid osrm geometry and uses fallback.

### Penyebab

Controller menyimpan hasil selama enam jam (backend/app/Http/Controllers/Api/V1/RestaurantDistanceController.php:27-29). Cache key hanya empat koordinat yang dibulatkan lima desimal, tanpa namespace test/fake response. Ketiga test memakai koordinat sama (RestaurantDistanceTest.php:16-19,30-33,45-48).

Test pertama menyimpan route OSRM sukses. Test kedua/ketiga dapat membaca route sukses dari cache sebelum response 503/geometry invalid dari Http::fake() dipakai. Dengan demikian fallback gagal bukan karena assertion salah; test tidak terisolasi dari cache.

### Environment Docker vs test

- backend/phpunit.xml:26-28: CACHE_STORE=array, SQLite in-memory.
- backend/phpunit.pg-testing.xml:26-29: CACHE_STORE=array, PostgreSQL laparbet_phase5b_test.
- infrastructure/docker-compose.yml:22-36: app memakai PostgreSQL dan Redis (CACHE_STORE=redis), yang persisten lintas request/test process.
- OSRM hardcoded public HTTPS dengan timeout 3 detik (RestaurantDistanceController.php:30), sehingga production memerlukan outbound egress.

Test tidak saya rerun karena memakai RefreshDatabase dan batas audit melarang perubahan database. Inspeksi Docker juga terhenti karena daemon menolak akses socket (permission denied). Bukti kode sudah menjelaskan dua kegagalan.

## 6. Risiko deployment

- Migration memerlukan backup, preflight duplicate phone, rencana index/lock, dan keputusan tanggal.
- Tidak ada environment variable baru khusus courier, tetapi OSRM memerlukan outbound HTTPS.
- Kanal SMS/email/WhatsApp untuk token belum tersedia; token saat ini hanya ditampilkan seller.
- PHP image perlu dibangun ulang untuk app, queue, scheduler, dan Reverb karena memakai image yang sama (infrastructure/docker-compose.yml:4-8,53-58,215-220,270-275).
- Client Flutter perlu build/distribusi yang memuat alur baru; release build tidak dilakukan sesuai batasan audit.
- Logging/proxy/monitoring harus meredact response token.
- Rollback migration tidak aman karena down() menghapus phone dari users.

## 7. Perbaikan wajib

1. Jangan mengembalikan token onboarding di response umum; gunakan kanal aman/one-time display, redaction log, dan audit akses.
2. Tambahkan expires_at, revocation, throttle/rate limit, dan error anti-enumeration pada claim.
3. Tambahkan constraint/index database-safe untuk application aktif serta test concurrency/idempotency.
4. Jadikan create/confirm/cancel/approve state transition atomik dengan lock konsisten.
5. Tolak self-approval secara eksplisit, termasuk user multi-role; tetapkan aturan seller mendaftarkan dirinya sendiri.
6. Preflight existing phone, pilih tanggal migration yang benar, rancang index production, dan jangan mengandalkan rollback yang menghapus data.
7. Isolasi/clear cache pada test atau namespace cache key; jangan mengubah assertion fallback.
8. Tambahkan test dispatch untuk manipulasi ID, suspended/deleted restaurant, revoked relationship, dan concurrent assignment.
9. Tambahkan Flutter regression/integration test untuk approval refresh, rejection, expiry, error/offline, dan deep link customer.
10. Verifikasi OSRM egress, token channel, redaction, image rebuild worker, dan mobile release distribution.

## 8. Status akhir

**NOT READY.** Risiko keamanan token/expiry, race condition integritas, migration production, dan test cache belum ditutup. Deployment tidak boleh dilanjutkan sebelum perbaikan wajib dibuktikan dengan test PostgreSQL terisolasi dan regression test Flutter.

## Follow-up remediation

Remediasi dikerjakan setelah audit ini: expiry/revocation token, rate limit claim, partial unique index application aktif, transaksi state transition, identity proof untuk akun existing, guard self-approval/nonaktif restaurant, cache isolation test, dispatch regression coverage, dan refresh role Flutter telah ditambahkan. Status tetap NOT READY sampai backend PostgreSQL tests dan full regression dapat dijalankan di environment dengan PDO/PostgreSQL.

