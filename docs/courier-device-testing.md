# Courier device testing — Fase 10D

## Hasil sesi terakhir

Tanggal: 2026-11-30

`adb devices -l` tidak menemukan perangkat Android fisik. Karena itu tidak ada APK yang dipasang ke perangkat dan tidak ada klaim PASS untuk GPS, background tracking, baterai, FCM terminated-state, atau Google Maps handoff.

Automated validation yang berhasil:

- `flutter pub get`
- `flutter analyze`
- `flutter test`: 38 test lulus
- APK debug split ABI berhasil dibangun

## Skenario perangkat fisik

Gunakan akun courier testing dan assignment testing yang aman. Jangan memakai akun production.

1. Jalankan `adb devices -l` dan pastikan status device `device`, bukan `unauthorized`.
2. Pasang universal APK atau APK sesuai ABI.
3. Uji login, session restore, lima tab, logout, dan role isolation.
4. Uji online/offline dengan jaringan aktif dan terputus.
5. Uji flow `offered → accepted → picked_up → on_the_way → delivered`.
6. Uji permission lokasi: allow, deny, deny permanently, precise off, dan GPS off.
7. Saat `on_the_way`, uji foreground, background, lock screen, network loss, dan delivery completion.
8. Catat `adb logcat` tanpa membagikan token atau credential.

## Bug yang diperbaiki pada Fase 10D

Pada detail assignment, layar sebelumnya selalu ditutup setelah tombol aksi ditekan, termasuk ketika API mengembalikan error. Callback kini mengembalikan `bool` dan detail hanya ditutup jika aksi berhasil. Regression diverifikasi melalui `flutter analyze` dan seluruh Flutter test.

## Batasan

Android dapat menghentikan service setelah force-stop aplikasi. Perilaku ini harus didokumentasikan berdasarkan hasil device test, bukan diasumsikan selalu dapat dipulihkan. Proof-of-delivery dan courier earnings ledger belum tersedia pada backend.
