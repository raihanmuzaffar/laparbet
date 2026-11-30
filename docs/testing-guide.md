# Testing guide

## Backend

SQLite in-memory cepat untuk test dasar:

```bash
cd backend
php artisan test
```

Untuk parity produksi, jalankan seluruh suite dari container PHPUnit dengan `phpunit.pg-testing.xml` dan PostgreSQL testing terisolasi. Test mencakup auth, catalog, cart, checkout, Midtrans webhook/initialization, COD, order lifecycle, payout, reconciliation, chat, notification, courier, customization, address, dan order modification.

## Flutter

```bash
cd mobile
flutter analyze
flutter test
```

Uji manual Firebase/Reverb tetap diperlukan untuk push notification, background/terminated app, dan realtime chat karena provider eksternal tidak dapat direplikasi sepenuhnya oleh widget test.
