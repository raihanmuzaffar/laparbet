# Database migrations

PostgreSQL/PostGIS adalah database utama. Migration baru harus ditambahkan sebagai file timestamp baru; migration yang sudah pernah dipakai tidak boleh diedit.

Development:

```bash
docker compose -f infrastructure/docker-compose.yml exec app php artisan migrate --force
docker compose -f infrastructure/docker-compose.yml exec app php artisan migrate:status
```

Testing wajib memakai database PostgreSQL testing terisolasi dan konfigurasi `backend/phpunit.pg-testing.xml`. Jangan memakai `migrate:fresh`, `db:wipe`, `DROP`, atau `TRUNCATE` terhadap database aplikasi.
