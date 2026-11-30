# Courier Proof of Delivery

POD disimpan sebagai satu foto privat per delivery assignment. File menggunakan Laravel `local` disk di bawah `private/courier-proofs/YYYY/MM`; tidak ada URL bucket publik atau path storage yang dikirim ke client.

## Flow

1. Assignment harus dimiliki courier dan berada pada `on_the_way`.
2. Courier mengunggah foto melalui `POST /api/v1/courier/assignments/{assignment}/proof`.
3. Backend memvalidasi image MIME/content, format JPEG/PNG/WebP, file valid, dan ukuran maksimal 10 MB.
4. Assignment hanya dapat memiliki satu proof. Upload ulang mengembalikan proof lama dan tidak menggantinya diam-diam.
5. Endpoint complete menolak assignment tanpa proof.
6. Setelah complete berhasil, `confirmed_at`, assignment, order, dan earning diproses dalam transaksi yang sama.

## Akses

- Courier hanya dapat mengunggah dan membaca proof assignment miliknya.
- Customer hanya dapat membaca proof assignment dari order miliknya melalui endpoint terotorisasi.
- Seller/admin tidak menerima URL storage mentah dari API mobile.

Endpoint file mengirim stream privat setelah authorization. Client tidak menyimpan signed URL atau credential storage.

Flutter menggunakan kamera/galeri, preview lokal, validasi ukuran 10 MB, retry upload, dan hanya mengaktifkan tombol complete setelah proof berhasil tersimpan.
