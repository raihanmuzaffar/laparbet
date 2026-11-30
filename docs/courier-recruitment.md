# Sistem Pendaftaran Kurir Melalui Toko

## Alur akhir

1. Seller membuka `Manajemen Kurir` dari tab Toko.
2. Seller mengisi nama, telepon, email opsional, alamat, kendaraan, nomor polisi, dan catatan.
3. Sistem memvalidasi ownership restoran, menormalisasi telepon, mencegah pengajuan aktif ganda, lalu menyimpan status `pending` dalam transaksi.
4. Jika calon belum memiliki akun, sistem menghasilkan token onboarding satu kali. Token dibagikan seller kepada calon melalui kanal aman; password tidak pernah dibuat default atau dikembalikan API.
5. Calon membuka pilihan `Kurir`, memasukkan token, data telepon/email/password, lalu akun dibuat sebagai customer sementara. Pengajuan terhubung ke akun dan data dikonfirmasi.
6. Admin memverifikasi pengajuan melalui endpoint admin. Approval mengubah status menjadi `approved`, memberikan role `courier`, membuat/memperbarui `courier_profile`, dan mengaktifkan verifikasi.
7. Assignment `platform_courier` hanya boleh diberikan kepada kurir yang memiliki pengajuan `approved` untuk restoran pesanan tersebut.

Status yang digunakan: `pending`, `approved`, `rejected`, `cancelled`. Seller hanya dapat membatalkan `pending`; admin hanya dapat approve/reject `pending`.

## Database

Migration baru:

 - `2026_12_01_100000_create_courier_applications.php`

Migration menambahkan `users.phone` (nullable unique) dan tabel `courier_applications`. Satu user dapat memiliki beberapa pengajuan approved untuk beberapa restoran. Riwayat tetap tersimpan saat pengajuan ditolak atau dibatalkan.

## Endpoint

Seller, dengan role `restaurant` dan ownership restoran:

- `GET /api/v1/restaurants/{restaurant}/couriers`
- `POST /api/v1/restaurants/{restaurant}/couriers`
- `GET /api/v1/restaurants/{restaurant}/couriers/{application}`
- `POST /api/v1/restaurants/{restaurant}/couriers/{application}/cancel`

Calon kurir:

- `POST /api/v1/courier/applications/claim` — public, memakai token satu kali dan membuat akun dengan password calon sendiri.
- `GET /api/v1/courier/applications` — role `customer` atau `courier`, hanya pengajuan milik akun.
- `PATCH /api/v1/courier/applications/{application}/confirm` — hanya applicant terkait.

Admin:

- `GET /api/v1/admin/courier-applications`
- `PATCH /api/v1/admin/courier-applications/{application}/approve`
- `PATCH /api/v1/admin/courier-applications/{application}/reject`

## File utama

- Backend model/service/controller: `CourierApplication.php`, `CourierApplicationService.php`, `CourierApplicationController.php`.
- Integrasi dispatch: `AdminCourierController.php`.
- Flutter seller management: `seller_courier_screen.dart` dan `seller_store_tab.dart`.
- Flutter onboarding/status: `courier_onboarding_screen.dart`, `courier_applications_screen.dart`, dan `role_screen.dart`.
- API Flutter: `mobile/lib/services/api_client.dart`.
- Test API: `backend/tests/Feature/Api/V1/CourierApplicationTest.php` dan fixture assignment yang diperbarui.

## Deployment checklist

- Jalankan migration baru pada environment target dengan backup dan prosedur deployment standar.
- Pastikan kanal pengiriman token onboarding ke calon kurir aman; token tidak boleh dicatat di log.
- Pastikan admin memiliki akses ke endpoint verifikasi aplikasi.
- Setelah approval, calon perlu login ulang atau refresh sesi agar role `courier` terbaru terbaca dan dashboard courier tampil.
- Build ulang APK Flutter setelah deploy API.

## Catatan remediasi keamanan

Token onboarding berlaku 24 jam, disimpan hanya sebagai hash, dapat direvoke saat cancel, dan hanya dapat digunakan sekali. Token plaintext hanya muncul pada response pembuatan application untuk one-time display; endpoint list/detail tidak mengembalikannya. Belum ada integrasi SMS, email, atau WhatsApp, sehingga seller wajib membagikannya secara manual melalui kanal pribadi dan sistem tidak mengklaim token telah terkirim.

Jika email calon sudah menjadi akun, claim wajib memakai password akun dan nomor telepon yang cocok. Nama dan email akun existing tidak ditimpa. Pending dan approved tidak boleh memiliki nomor telepon sama pada toko yang sama; rejected/cancelled dapat diajukan kembali.

Migration hardening tambahan adalah 2026_12_01_110000_harden_courier_applications.php. Sebelum migration production, jalankan command read-only courier:preflight --json dan review duplicate phone, phone tidak ternormalisasi, duplicate active application, expiry token, serta lock/index PostgreSQL.
