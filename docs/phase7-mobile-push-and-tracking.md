# Fase 7: push notification dan lokasi courier

## Firebase setup

1. Buat Firebase project milik LAPARBET dan daftarkan Android application ID `id.laparbet.laparbet`.
2. Jalankan `flutterfire configure` pada folder `mobile` untuk project tersebut. Simpan `google-services.json` dan file `firebase_options.dart` hasil konfigurasi di lokasi yang diminta Firebase; jangan commit credential tanpa kebijakan repository yang sesuai.
3. Konfigurasikan plugin Google Services Android sesuai instruksi FlutterFire yang dihasilkan untuk versi Gradle proyek ini. Jangan membuat file Firebase placeholder.
4. Buat service account yang hanya memiliki izin Firebase Cloud Messaging API. Simpan JSON di secret storage backend, bukan di repository.
5. Atur `FIREBASE_PROJECT_ID` dan `FIREBASE_CREDENTIALS` (path ke JSON service account) pada environment backend. Jangan masukkan private key ke `.env` yang dilacak Git.
6. Jalankan migration `device_push_tokens` hanya melalui deployment/database change process yang disetujui.

Backend menyediakan `PUT /api/v1/device-tokens/fcm` dengan `token`, `installation_id` UUID, dan `platform`, serta `DELETE /api/v1/device-tokens/fcm` dengan `installation_id`. Pemilik token ditentukan dari Sanctum principal. Token diperbarui saat refresh dan dicabut sebelum logout. Riwayat Laravel database notification tetap tersedia jika Firebase belum dikonfigurasi atau push gagal. Jalankan worker queue Laravel pada deployment agar job pengiriman setelah transaksi commit diproses.

## Android notifications

Flutter meminta izin notifikasi saat Firebase siap. Android 13+ menampilkan izin sistem. Uji notifikasi foreground, background, app-killed, token refresh, logout, dan tap pada perangkat dengan Firebase project aktif. Tap untuk resource order membuka halaman order sesudah sesi berhasil dipulihkan.

## Courier location

Izin lokasi foreground harus diberikan terlebih dulu. Untuk update saat app di background, Android 10+ juga memerlukan akses “Allow all the time”; berikan hanya setelah menjelaskan tujuan kepada courier dari UI aplikasi. Nyalakan GPS. Saat status assignment `on_the_way`, geolocator memakai Android location foreground service dengan notifikasi tetap sekitar interval 25 detik. Status di luar delivery aktif atau logout menghentikan stream. Uji di perangkat Android nyata karena emulator dan kebijakan vendor dapat mengubah perilaku background.

Geolocator service ini berjalan selama proses Flutter masih hidup; Android dapat menghentikan proses aplikasi. Pengiriman lokasi setelah proses dimatikan paksa perlu diuji dan mungkin memerlukan service isolate khusus/native yang mendukung restart. Jangan menganggap Android mempertahankan layanan sesudah force-stop.

## Verifikasi perangkat

- Jalankan `flutter run` pada emulator/perangkat dengan Firebase config dan backend yang dapat dijangkau.
- Terima assignment, mulai delivery, verifikasi notifikasi foreground tracking, lalu pindahkan app ke background dan amati lokasi customer.
- Matikan GPS/putuskan jaringan/cabut izin, lalu pastikan indikator courier menjelaskan kondisi dan tidak mengirim koordinat palsu.
- Selesaikan/cancel assignment dan pastikan notifikasi foreground berhenti.
- Kirim push dari backend menggunakan database notification event, tap order notification, dan pastikan API memeriksa authorization order seperti biasa.
