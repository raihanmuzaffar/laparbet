# Chat order LAPARBET

## Model dan participant

Satu order memiliki satu `ChatRoom`; `ChatRoomService::ensureForOrder()` memakai `order_id` unique agar halaman dibuka berulang kali tidak membuat room baru. Customer dan pemilik restaurant menjadi participant saat checkout membuat room. Courier baru ditambahkan setelah menerima assignment. API dan private broadcast channel memeriksa `ChatParticipant.left_at IS NULL`; customer/seller/courier yang bukan participant tidak dapat membaca, mengirim, menerima event, atau menandai receipt.

Room tetap menampilkan riwayat sesudah order selesai. Mengirim pesan hanya diizinkan ketika `chat_rooms.status` bernilai `active`; close status mengikuti kebijakan backend yang berlaku.

## REST API

Semua endpoint memerlukan bearer Sanctum token.

| Method | Endpoint | Kegunaan |
| --- | --- | --- |
| GET | `/api/v1/chat/conversations?page=1&per_page=20` | Inbox participant aktif, preview dan unread count |
| GET | `/api/v1/orders/{order}/chat?page=1&per_page=30` | Riwayat pesan terbaru; `before_id` mengambil halaman lebih lama |
| POST | `/api/v1/orders/{order}/chat/messages` | Kirim `{body, client_message_id}`; UUID dipakai ulang saat retry |
| POST | `/api/v1/orders/{order}/chat/delivered` | Simpan receipt pesan masuk |
| POST | `/api/v1/orders/{order}/chat/read` | Simpan read cursor |
| POST | `/api/v1/orders/{order}/chat/typing` | Broadcast `{typing: true/false}`; dibatasi rate limit |
| POST | `/broadcasting/auth` | Otorisasi subscription private channel Reverb |

Unique `(chat_room_id, sender_id, client_message_id)` dan lock baris room mencegah pengiriman ulang UUID yang sama membuat pesan kedua. UUID sama dengan body lain menghasilkan HTTP 409. Pesan baru membroadcast `ChatMessageSent` dan menyimpan database notification untuk participant lain; isi notifikasi push dibuat generik agar tidak membuka isi pesan di lock screen.

## Realtime, fallback, dan build Android

Reverb memakai private channel `private-orders.{orderId}`. Event: `chat.message.sent`, `chat.receipt.updated`, dan `chat.typing`. Client Flutter melakukan autentikasi channel lewat `/broadcasting/auth`, membalas ping, reconnect dengan exponential backoff, dan mengabaikan echo pesan yang sudah ada. Jika `REVERB_APP_KEY` tidak diberikan, inbox/chat menggunakan REST polling untuk menjaga data tersinkronisasi.

Untuk emulator lokal gunakan `flutter run --dart-define=REVERB_APP_KEY=<key> --dart-define=REVERB_HOST=10.0.2.2 --dart-define=REVERB_PORT=8080`. Pada perangkat fisik, set `REVERB_HOST` ke alamat yang dapat dijangkau perangkat serta pastikan Reverb, API, dan TLS/firewall sesuai. Jalankan worker Laravel queue untuk broadcast dan FCM. Tanpa key/host yang dapat dijangkau, UI menunjukkan polling/connection state dan tetap memuat pesan dari API.

## Chat notification dan uji perangkat

Pesan baru membuat database notification kepada participant lain, lalu job FCM yang sudah terpasang mencoba push setelah commit. FCM gagal tidak menghapus notification database. Token, Firebase Android config, service account, project ID, dan queue worker harus tersedia sesuai [panduan Fase 7](phase7-mobile-push-and-tracking.md). Tap pada push bertipe `chat` membuka conversation order setelah AuthGate memulihkan sesi; endpoint room tetap memeriksa participant.

Uji manual Android: login sebagai customer/seller/courier yang relevan, buka room order yang sama dari masing-masing role, kirim pesan dan amati pesan masuk/receipt/typing; putuskan jaringan lalu sambungkan kembali; uji app background/terminated dengan Firebase aktif; tap push dan pastikan room dibuka hanya untuk participant. Automated tests tidak menggantikan uji Reverb/FCM pada perangkat fisik.
