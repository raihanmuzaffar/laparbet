# Fase 10B — Order Modification dan Financial Safety

## Alur seller dan customer

Seller pemilik restoran dapat membuka detail order dan memilih satu item untuk:

- menghapus item;
- mengganti menu aktif dari restoran yang sama; atau
- mengganti kustomisasi pada menu yang sama.

Form menampilkan item lama, quantity, kustomisasi, alasan wajib, dan preview harga. Harga preview hanya indikatif. Backend selalu memuat ulang menu, stok, kustomisasi, ownership restoran, snapshot order, quantity, dan harga melalui `MenuCustomizationPricing`; nominal dari Flutter tidak dipercaya.

Endpoint seller: `POST /api/v1/restaurants/{restaurant}/orders/{order}/modifications`.
Customer membaca request melalui `GET /api/v1/orders/{order}/modifications`, lalu merespons dengan `POST /api/v1/orders/{order}/modifications/{modification}/respond` (`decision=approve|reject`). Request dikunci dengan row lock, snapshot sebelum harus cocok, dan request terminal tidak dapat diproses ulang.

## Pembayaran tambahan Midtrans

Untuk order Midtrans yang sudah `paid` dan delta positif, approval customer membuat `Payment` baru bertanda `order_modification_additional`, `OrderModificationPayment`, reference unik `LADD-*`, dan status `awaiting_additional_payment`. Customer menekan tombol bayar tambahan pada detail order; aplikasi memanggil endpoint payment yang sama dengan checkout:

`POST /api/v1/payments/{payment}/initialize`

Endpoint tersebut membuat Snap transaction melalui `MidtransService` yang sama, dengan idempotency key per attempt dan nominal/item detail yang dibuat backend. Redirect hanya membuka halaman pembayaran; redirect sukses bukan bukti settlement. Perubahan order baru diterapkan oleh webhook Midtrans setelah signature SHA-512, reference attempt, nominal, status `settlement`/capture accepted, dan payment ownership tervalidasi. Webhook duplikat aman karena row lock dan `applied_at`.

Status pending, failed, dan expired tidak menerapkan item baru. Webhook terlambat tetap melewati guard status dan reconciliation yang sudah dipakai payment utama.

## Refund

Untuk delta negatif, integrasi provider yang tersedia di repository belum menyediakan client refund Midtrans yang telah diverifikasi dan diuji sandbox. Sistem tidak membuat refund palsu: approval membuat `OrderModificationRefund` berstatus `manual_review`, request menjadi `awaiting_refund`, dan item/order/payment utama belum diubah.

Admin memprosesnya melalui Filament `Refund Perubahan Order`:

1. `manual_review` → `processing` dengan referensi proses dan catatan.
2. `processing` → `succeeded` hanya dengan referensi transfer/provider, referensi bukti, dan catatan verifikasi.
3. `manual_review|processing` → `failed` dengan alasan.

Semua transisi memakai row lock dan audit trail. Refund duplikat atau terminal tidak dapat diproses ulang. Payment utama tetap `paid` karena refund parsial manual tidak boleh disamakan dengan refund penuh Midtrans. Status refund yang tersedia: `pending`, `processing`, `succeeded`, `failed`, `manual_review`.

## COD, payout, dan reconciliation

Approval COD menerapkan item dan total baru secara atomik serta memperbarui amount payment COD. Penolakan tidak mengubah item, total, atau payment. Delivery fee tetap tidak masuk earnings. COD tetap terpisah dari withdrawable seller balance.

`SellerEarningsService` hanya menghitung order delivered dengan payment Midtrans `paid`; payout pending/processing/paid mengurangi saldo, rejected tidak. Refund `pending`, `processing`, dan `manual_review` mengurangi saldo tersedia sebagai `refund_liability`. Payment reconciliation menampilkan refund yang gagal atau membutuhkan tindak lanjut.

## Notifikasi dan chat

Notification Center/FCM menggunakan `DomainUserNotification` dan observer existing. Notifikasi database tetap tersimpan bila FCM gagal. Status perubahan, pembayaran tambahan, dan refund memakai `resource_type=order_modification` sehingga navigasi dapat membuka order detail setelah session restoration. Chat order tetap memakai room, pagination, receipts, typing, polling fallback, authorization, dan `client_message_id`; konteks perubahan disimpan terstruktur, bukan mengganti message history.

## Testing dan batasan provider

Backend dijalankan pada container PostgreSQL testing terisolasi `laparbet-phase10-test-db`; suite saat verifikasi: **360 tests, 1314 assertions passed**. Flutter suite: **36 tests passed**. `flutter analyze` tidak memiliki error, tetapi masih melaporkan 8 lint level info pada seller sheet (context async/braces).

APK universal existing tetap ada: `mobile/build/app/outputs/flutter-apk/app-debug.apk` berukuran 79,835,439 byte. Flutter versi yang tersedia mengabaikan `FLUTTER_BUILD_DIR` untuk output APK dan menulis split ABI ke direktori default; build verifikasi menghasilkan `app-arm64-v8a-debug.apk` 120,122,273 byte, `app-armeabi-v7a-debug.apk` 99,149,271 byte, dan `app-x86_64-debug.apk` 106,145,796 byte. Karena itu split output harus dipindahkan/di-backup manual sebelum build berikutnya.

Provider refund otomatis belum diklaim selesai karena kontrak refund Midtrans belum terverifikasi dari SDK/service proyek. Workflow manual admin di atas adalah fallback operasional yang aman dan sengaja tidak mengubah status payment utama secara keliru.
