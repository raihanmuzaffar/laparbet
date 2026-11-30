# LAPARBET

LAPARBET adalah platform pemesanan makanan dengan backend Laravel/PostgreSQL dan aplikasi Flutter untuk customer, seller, dan courier.

## Quick start

Prasyarat: Docker Compose, Flutter SDK, Android SDK/emulator, dan Git.

```bash
cp .env.example .env
cp backend/.env.example backend/.env
# Isi password development dan APP_KEY pada file lokal; jangan commit file .env.
docker compose -f infrastructure/docker-compose.yml up -d --build
docker compose -f infrastructure/docker-compose.yml exec app php artisan migrate --force
cd mobile
flutter pub get
flutter run
```

Gunakan `docker compose -f infrastructure/docker-compose.yml logs -f app queue nginx` untuk diagnosis. Jangan menjalankan migration destruktif pada database yang berisi data.

## Testing

Backend test default memakai SQLite in-memory. Untuk parity PostgreSQL gunakan `backend/phpunit.pg-testing.xml` pada container PostgreSQL testing terisolasi. Flutter:

```bash
cd mobile
flutter analyze
flutter test
```

Panduan lengkap ada di [docs/development-setup.md](docs/development-setup.md), [docs/testing-guide.md](docs/testing-guide.md), dan [docs/environment-configuration.md](docs/environment-configuration.md).

## Fitur dan batasan

Fitur yang tersedia mencakup catalog, cart, checkout Midtrans Sandbox/COD, order lifecycle, seller earnings/payout manual, reconciliation, chat, FCM notification, courier tracking, customization, address picker, routing OSRM fallback, dan order modification dengan financial safety.

Refund perubahan order menggunakan workflow manual admin sampai kontrak refund provider Midtrans diverifikasi. Firebase, Midtrans credentials, OSRM/Nominatim publik, dan storage S3-compatible memerlukan konfigurasi eksternal.
