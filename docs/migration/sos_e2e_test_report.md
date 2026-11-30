# Pashe Achi 2.0 — SOS Backend End-to-End Test Report

## 1. Scope & Preserved On-Device Safety Modules
- **FastAPI + PostgreSQL/PostGIS SOS Backend**:
  - `POST /api/v1/sos` (UUID idempotency + transactional `sos_events`, `sos_locations`, `sos_recipients`, `notification_jobs`, `sos_event_logs`, `audit_logs`)
  - `GET /api/v1/sos`, `GET /api/v1/sos/{sos_id}`, `POST /api/v1/sos/{sos_id}/locations`, `GET /api/v1/sos/{sos_id}/locations`
  - `POST /api/v1/sos/{sos_id}/acknowledge`, `PATCH /api/v1/sos/{sos_id}/resolve`
  - `POST /api/v1/sos/{sos_id}/share`, `DELETE /api/v1/sos/{sos_id}/share`, `GET /api/v1/public/sos-share/{token}`
  - `WS /ws` (JWT-authenticated WebSocket with channel-level SOS authorization)
  - `NotificationWorker` (exponential backoff outbox processor using `PushProvider` / `UnifiedPushProvider` — **zero FCM**)
- **Flutter SOS & Push Abstraction**:
  - `FastApiSosRepository`, `SosRemoteDataSource`, `SosLocalDataSource` (Drift `QueuedSosEvents`), `PashePushDeliveryProvider`.
  - **Untouched**: `assets/ml/gesture.tflite`, `HarCrashClassifier`, `PhysicsFallMonitor`, `CalculatorDisguise`, `PinStore`, and existing SOS UI screens.

## 2. Explicit Delivery Status Semantics
- `locally_queued`: Stored in Flutter Drift SQLite while offline.
- `received_by_server`: Persisted in PostgreSQL (no linked recipients).
- `notification_pending`: Persisted with `notification_jobs` queued in transactional outbox.
- `notification_accepted`: Push distributor / transport accepted the payload (**does not** imply a human saw it).
- `acknowledged`: An authorized emergency contact or responder acknowledged the SOS.
- `resolved`: Owner or admin resolved the SOS.
- `failed`: `NotificationWorker` exhausted `max_attempts` retries.

## 3. Automated Test Results

### Backend (`backend/.venv/Scripts/python.exe -m pytest -v`)
- **Result**: **19 passed, 1 skipped** (`test_postgres_migrations.py` skipped because no local PostgreSQL server is running).
- **SOS E2E Suite (`backend/tests/integration/test_sos_e2e.py`) — 5/5 PASSED**:
  1. `test_sos_duplicate_and_concurrent_idempotency` — **PASSED**: Concurrent `asyncio.gather` + sequential retry with identical client UUID returns `201`/`200` and inserts exactly 1 `sos_events` row.
  2. `test_sos_offline_sync_and_location_freshness` — **PASSED**: Accepts initial offline-queued SOS with older `captured_at`, rejects stale (>24h) live location updates (`422`), and accepts fresh live updates (`201`).
  3. `test_unauthorized_tracking_and_share_link_expiry_revocation` — **PASSED**: Stranger receives `403` on `/sos/{id}` and `/locations`; linked emergency contact receives `200` and can acknowledge (`acknowledged`); public share returns minimal location without `user_id`, and returns `410 Gone` after revocation; owner can resolve (`resolved`).
  4. `test_notification_worker_backoff_recovery_and_permanent_failure` — **PASSED**: Simulated push 503 triggers exponential backoff (`notification_pending`), succeeds on retry (`notification_accepted` with 2 `NotificationAttempt` rows), and transitions to `failed` when `max_attempts` is exhausted.
  5. `test_websocket_authorization_denies_stranger_and_allows_owner` — **PASSED**: Authenticated WebSocket rejects unauthorized `sos:{id}` subscription (`{"error": "forbidden"}`) and accepts owner subscription (`{"subscribed": "sos:..."}`).

### Flutter (`test/sos_repository_test.dart`)
- **Status**: **Blocked by host disk space** (`C:\Users\rikra\AppData\Local\Temp\...` failed with `OS Error: There is not enough space on the disk, errno = 112` during `flutter_test` kernel compilation).
- **Action needed**: Free disk space on `C:` and run:
  ```powershell
  flutter test test/sos_repository_test.dart test/backend_abstraction_test.dart test/fall_detect_test.dart
  ```
