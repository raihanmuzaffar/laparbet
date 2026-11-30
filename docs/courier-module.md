# Courier module

Courier users enter `CourierDashboardScreen` after session restoration. The workspace has five tabs: Beranda, Pesanan, Pengantaran, Riwayat, and Profil. The Pengantaran tab is dedicated to active assignments and shows GPS errors/retry actions when relevant.

The backend remains authoritative for verification, availability, assignment ownership, and status transitions. A courier can only accept their own `offered` assignment. The supported workflow is:

```text
offered → accepted → picked_up → on_the_way → delivered
```

Rejected/cancelled/delivered assignments are shown in history. The courier can open order detail, see restaurant/customer address, menu summary, OSM map, chat, and external navigation. Prices and earnings are not calculated by Flutter; only backend-provided values may be displayed.

The profile page supports editing the vehicle fields exposed by the backend and provides a local courier workflow guide. No courier earnings are fabricated because the current backend has no separate courier earnings ledger.

API endpoints:

- `GET /api/v1/courier/assignments/summary`
- `GET /api/v1/courier/assignments?scope=active|history|all`
- `PATCH /api/v1/courier/availability`
- `PATCH /api/v1/courier/assignments/{assignment}/accept|reject|pickup|start-delivery|complete`
- `POST /api/v1/courier/assignments/{assignment}/location`
- `GET/PATCH /api/v1/courier/profile`

Only users with the `courier` role can access these endpoints. Assignment actions use row locks and ownership checks.
