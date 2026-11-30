# Environment configuration

## Backend

Konfigurasi utama berada di `backend/.env` berdasarkan placeholder `backend/.env.example`:

- `APP_KEY`, `APP_URL`, dan mode aplikasi.
- `DB_*` untuk PostgreSQL pada Docker.
- `REDIS_*` untuk cache, session, dan queue.
- `MIDTRANS_SERVER_KEY`, `MIDTRANS_CLIENT_KEY`, serta `MIDTRANS_IS_PRODUCTION=false`.
- AWS/S3-compatible storage jika media tidak memakai local disk.
- Firebase project/service-account melalui secret management, bukan file Git.

## Mobile

API memakai compile-time defines:

- `API_BASE_URL`, default `http://10.0.2.2:8000/api/v1`.
- `API_STORAGE_BASE_URL`, default endpoint media lokal.
- `REVERB_HOST`, `REVERB_PORT`, dan `REVERB_APP_KEY` untuk chat realtime.

Contoh AWS testing: `--dart-define=API_BASE_URL=http://16.176.28.213/api/v1`. Jangan mengirim secret melalui define atau memasukkannya ke source.
