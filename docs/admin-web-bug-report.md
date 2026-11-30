# Laporan Audit Bug Admin Web

Tanggal audit: 30 November 2026  
Area: Filament Admin Panel (`/admin`) dan service yang dipanggil oleh aksi admin

## Ringkasan

Ditemukan 4 temuan:

| ID | Keparahan | Temuan |
|---|---|---|
| ADM-001 | Tinggi | Konfigurasi tarif per km di panel admin tidak memengaruhi earning courier |
| ADM-002 | Sedang | Form tarif menerima minimum amount lebih besar dari maximum amount |
| ADM-003 | Tinggi | Refund yang ditandai gagal meninggalkan permintaan perubahan order dalam status menggantung |
| ADM-004 | Sedang | Halaman rekonsiliasi memuat seluruh data dan menjalankan query berulang pada setiap render |

## ADM-001 — Tarif per km tidak digunakan

**Lokasi:**

- `backend/app/Filament/Resources/CourierEarningRates/CourierEarningRateResource.php:30`
- `backend/app/Services/CourierEarningsService.php:50-67`

**Bukti:** Panel menyediakan field `per_km_amount`, tetapi `createForDelivered()` menghitung nominal hanya dari `base_amount`. Nilai `per_km_amount` hanya disimpan ke snapshot, bukan ditambahkan berdasarkan jarak. Field `distance_km` pada tabel earning juga tidak diisi.

**Dampak:** Admin dapat mengatur tarif per kilometer, tetapi courier tetap menerima tarif dasar yang sama untuk jarak pendek maupun jauh. Nilai pada panel menyesatkan dan pembayaran earning bisa salah.

**Prioritas:** Tinggi

**Saran perbaikan:** Pastikan jarak delivery tersedia saat earning dibuat, hitung `base_amount + (distance_km * per_km_amount)`, lalu terapkan minimum dan maksimum. Simpan jarak serta formula/rate snapshot yang digunakan.

## ADM-002 — Batas minimum dan maksimum tidak divalidasi silang

**Lokasi:**

- `backend/app/Filament/Resources/CourierEarningRates/CourierEarningRateResource.php:31-32`
- `backend/app/Services/CourierEarningsService.php:50-55`

**Bukti:** Kedua input hanya divalidasi `minValue(0)` secara terpisah. Tidak ada aturan `maximum_amount >= minimum_amount`. Perhitungan service menerapkan minimum lalu maksimum, sehingga konfigurasi seperti minimum `20.000` dan maksimum `15.000` menghasilkan nominal `15.000`, yang melanggar minimum.

**Dampak:** Admin dapat menyimpan konfigurasi tarif yang kontradiktif dan nominal earning tidak sesuai ekspektasi bisnis.

**Prioritas:** Sedang

**Saran perbaikan:** Tambahkan validasi silang pada form dan service/domain layer. Tolak konfigurasi ketika kedua nilai terisi dan maksimum lebih kecil dari minimum.

## ADM-003 — Refund gagal membuat perubahan order tidak dapat dipulihkan dari panel

**Lokasi:**

- `backend/app/Filament/Resources/Refunds/RefundResource.php:45`
- `backend/app/Services/OrderModificationFinancialService.php:95-108`

**Bukti:** Aksi admin “Tandai gagal” mengubah refund menjadi `failed`. Namun `transitionRefund()` hanya mengubah record refund dan audit log; status `OrderModificationRequest` tetap `awaiting_refund` dengan status finansial `refund_manual_review`. Setelah status refund menjadi `failed`, aksi “Mulai manual” tidak lagi tampil karena hanya visible untuk `manual_review`, dan aksi “Refund selesai” juga tidak tampil untuk `failed`.

**Dampak:** Permintaan perubahan order bisa tertahan permanen tanpa jalur retry atau penyelesaian dari UI admin. Temuan tersebut hanya muncul lagi di rekonsiliasi sebagai pekerjaan lanjutan.

**Prioritas:** Tinggi

**Saran perbaikan:** Tentukan state machine yang jelas. Setelah refund gagal, sediakan aksi retry/manual review atau ubah permintaan menjadi status gagal/rejected yang dapat diberitahukan ke customer. Tambahkan test untuk transisi `manual_review -> failed`.

## ADM-004 — Rekonsiliasi tidak scalable

**Lokasi:** `backend/app/Filament/Pages/PaymentReconciliation.php:24-44`

**Bukti:** Setiap pemanggilan `findings()` mengambil seluruh payment, order delivered, payout, dan refund ke memory. Selain itu, setiap payment menjalankan query `attempts()` dan setiap finding menjalankan query `ReconciliationReview`. Halaman Blade memanggil `findings()` saat render, dan `markReviewed()` memanggilnya lagi.

**Dampak:** Waktu buka halaman dan penggunaan memory/query meningkat seiring pertumbuhan transaksi. Pada data besar halaman dapat lambat, timeout, atau membebani database.

**Prioritas:** Sedang

**Saran perbaikan:** Pindahkan pemeriksaan ke query teragregasi/pagination atau job berkala, eager-load review berdasarkan kumpulan key, dan cache hasil sampai ada perubahan data. Jangan mengambil semua transaksi ke memory pada request halaman.

## Verifikasi

- Pemeriksaan sintaks PHP untuk file yang terkait: lulus.
- Test `AdminPanelAccessTest`, `OperationsFeaturesTest`, dan `CreateAdminUserCommandTest` tidak dapat dijalankan sampai selesai karena runtime PHP tidak memiliki class/extension `PDO` (`Class "PDO" not found`). Ini adalah keterbatasan environment, bukan hasil test gagal pada logic aplikasi.
- Kontrol akses dasar panel terlihat benar: `User::canAccessPanel()` hanya mengizinkan user dengan role `admin`, dan sudah terdapat test untuk guest serta role non-admin.
