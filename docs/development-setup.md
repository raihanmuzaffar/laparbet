# Development setup

## Backend dan Docker

1. Salin `.env.example` ke `.env` dan `backend/.env.example` ke `backend/.env`.
2. Isi password lokal, jalankan `php artisan key:generate` di container app, dan jangan commit `.env`.
3. Jalankan:

```bash
docker compose -f infrastructure/docker-compose.yml up -d --build
docker compose -f infrastructure/docker-compose.yml exec app php artisan migrate --force
```

Compose menyediakan Laravel app, Nginx pada port 8000, PostgreSQL/PostGIS, Redis, queue worker, scheduler, Reverb, dan storage service. Database dan Redis memakai volume persisten. Queue worker menjalankan Redis queue; scheduler menjalankan task Laravel sesuai konfigurasi.

## Flutter

```bash
cd mobile
flutter pub get
flutter run
```

Default emulator Android menggunakan `http://10.0.2.2:8000/api/v1`. Override tanpa mengubah source:

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
flutter run --dart-define=API_BASE_URL=http://16.176.28.213/api/v1
```

HTTP AWS hanya untuk environment testing saat ini; gunakan TLS sebelum production.

## External services

Midtrans harus Sandbox (`MIDTRANS_IS_PRODUCTION=false`), Firebase Android config/service account harus disediakan di secret storage, dan OSRM/Nominatim publik tunduk pada rate limit/provider policy. Tidak ada credential eksternal yang disimpan di repository.
