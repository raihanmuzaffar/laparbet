# Courier earnings

Courier earnings terpisah dari seller earnings dan seller payout. Delivery fee customer, COD cash, dan saldo seller tidak pernah dipakai langsung sebagai sumber earning courier.

## Sumber dan tarif

Admin mengelola `CourierEarningRate` melalui halaman Filament `Tarif Courier`. Tarif memiliki:

- Tarif dasar.
- Tarif per km untuk pengembangan berikutnya.
- Batas minimum/maksimum opsional.
- Status aktif dan waktu mulai berlaku.

Earning delivery dibuat setelah assignment menjadi `delivered` dan POD dikonfirmasi. Rate snapshot disimpan pada ledger. Jika belum ada rate aktif, delivery tetap dapat selesai tetapi earning belum terbentuk dan dashboard courier menampilkan bahwa konfigurasi belum tersedia.

## Ledger dan saldo

`courier_earnings` adalah ledger terpisah dengan unique assignment earning. Adjustment credit/debit admin dibuat sebagai baris baru dan tidak mengubah baris lama. Saldo tersedia hanya menjumlahkan baris `available`; saldo paid ditandai melalui `courier_payments`.

Pembayaran courier masih manual oleh admin. Service mengunci earning available, membuat satu payment paid dengan referensi transfer, lalu menandai baris earning yang dibayar. Idempotency key mencegah pembayaran ulang.

Endpoint courier:

- `GET /api/v1/courier/earnings/summary`
- `GET /api/v1/courier/earnings`
- `GET /api/v1/courier/earnings/payments`

Endpoint admin:

- `GET /api/v1/admin/courier-earnings`
- `POST /api/v1/admin/courier-earnings/{courier}/adjustment`
- `POST /api/v1/admin/courier-earnings/{courier}/pay`

Belum ada automatic payout atau minimum payout courier. Kebijakan nominal minimum harus ditetapkan admin sebelum operasional.
