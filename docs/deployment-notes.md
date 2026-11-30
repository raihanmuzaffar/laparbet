# Deployment notes

Deployment memakai image Laravel/PHP-FPM, Nginx, PostgreSQL/PostGIS, Redis, queue worker, scheduler, Reverb, dan storage S3-compatible sesuai Compose. Jalankan migration sebagai langkah deployment terkontrol setelah backup dan verifikasi koneksi database.

Midtrans tetap Sandbox sampai credentials, webhook HTTPS, signature verification, reconciliation, dan refund workflow diverifikasi. Payout seller tetap manual oleh admin; tidak ada split settlement atau automatic payout.

Firebase service account, Android Firebase configuration, database password, Redis password, Midtrans keys, dan storage credentials harus berasal dari secret manager/environment deployment. Jangan menaruhnya di GitHub.
