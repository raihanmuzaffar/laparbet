# Courier testing

Backend tests use the isolated PostgreSQL testing container and cover courier role authorization, profile verification, availability, assignment ownership, status transitions, location validation, and summary/history filtering. Run the full backend suite with the PostgreSQL PHPUnit configuration described in `docs/testing-guide.md`.

Flutter checks:

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
```

Automated UI/API tests cover the courier empty state, notification center, API request contracts, and location/tracking response parsing. A physical Android device is still required to verify GPS permission prompts, background foreground-service tracking, battery behavior, Google Maps handoff, FCM tap navigation, and realtime/polling chat under network loss.

Fase 10D terakhir tidak menemukan perangkat dari `adb devices -l`, sehingga pengujian fisik tersebut berstatus BLOCKED/NOT TESTED. Lihat `docs/courier-device-testing.md` untuk prosedur pengujian manual.

Fase 10E/10F menambahkan test backend POD dan earning: proof wajib sebelum completion, file invalid/foreign access ditolak, customer hanya dapat membaca proof order sendiri, dan delivered assignment dengan rate aktif menghasilkan satu ledger earning. Automated Flutter tests juga mencakup contract/state untuk POD dan earnings setelah ditambahkan.
