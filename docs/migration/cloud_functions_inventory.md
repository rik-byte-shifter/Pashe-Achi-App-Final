# Cloud Functions, Python Pipelines & FCM Inventory

> Audit of `functions/src/`, `ml/pipeline/` GitHub Actions workers, and FCM notification workflows.

## 1. Firebase Cloud Functions (`functions/src/`, region `asia-south1`)

*Note: Production currently stays on the free Spark plan (`serverPushFanout = false`), so these Blaze-plan functions serve as reference/fallback logic that must be moved into FastAPI + Python workers.*

| Function | Trigger | Business Logic | FastAPI / Worker Replacement |
|---|---|---|---|
| `onAlertCreated` | Firestore `danger_alerts/{alertId}` `onCreate` | Skips `Emergency SOS` and `severity < 4`. Reads `app_config/ai.alertRadiusKm` (default 5 km). Calls `fanOutNearby` to query `user_presence`, filter by Haversine, write `user_notifications`, and send FCM. | `POST /api/v1/alerts` transactional outbox → `notification_jobs` → Python notification worker (`PushDeliveryProvider` + WebSocket broadcast) |
| `onSosCreated` | Firestore `sos_alerts/{sosId}` `onCreate` | Calls `fanOutNearby` (`EMERGENCY SOS ALERT`) and `linkEmergencyContacts` (matches `phoneHash` against `users_public`, writes `sos_access/{ownerId}/readers/{matchId}`, sends FCM). | `POST /api/v1/sos` transactional outbox → `sos_recipients` + `notification_jobs` → Python worker |
| `onMessageCreated` | Firestore `chat_threads/{threadId}/messages/{msgId}` `onCreate` | Checks `app_config/feature_flags.serverPushFanout === true`. Finds peer participant, writes `user_notifications/{peerId}/items/{msgId}`. | `POST /api/v1/chats/{id}/messages` → WebSocket push + `notification_jobs` |
| `getCloudinarySignature` | HTTPS `onCall` | Requires `request.auth`. Validates `folder` against `['pashe_achi/danger_alerts', 'pashe_achi/profiles', 'pashe_achi/chat']`. Returns SHA-1 signed Cloudinary params using `CLOUDINARY_API_KEY` & `CLOUDINARY_API_SECRET`. | `POST /api/v1/media/cloudinary-signature` (authenticated FastAPI endpoint) |
| `backfillGeohash` | HTTPS `onCall` | Requires `admin: true` custom claim. Encodes precision-9 `geohash` for `danger_alerts` missing it. | Obsolete in PostGIS (one-time migration script populates `GEOGRAPHY(POINT, 4326)`) |

---

## 2. GitHub Actions Python Pipelines (`.github/workflows/` + `ml/pipeline/`)

| Workflow | Schedule | Script | Firebase Usage & Migration Target |
|---|---|---|---|
| `dispatch.yml` | Every 5 min | `ml/pipeline/dispatch.py` | Polls `sos_alerts` and `danger_alerts` since `hazard_state/dispatch.lastAt`, computes precision-5 geohash neighbors, sends FCM topic pushes (`gh5_*`). **Replace with**: FastAPI transactional outbox + Python notification worker using PostGIS `ST_DWithin`. |
| `checkin.yml` | `*/10 12-21 * * *` | `ml/pipeline/checkin_watch.py` | Queries overdue `checkins` (`active == true`, `escalated == false`, `deadline <= now`), looks up `circle_links` members' `fcmToken`, sends multicast FCM, sets `escalated = true`. **Replace with**: Python APScheduler/worker polling `checkin_sessions`. |
| `hazard.yml` | Hourly | `ml/pipeline/hazard_push.py` | Checks GDACS cyclone feed & OpenWeatherMap for 8 BD divisions, tracks 6h cooldown in `hazard_state`, sends FCM topic pushes (`hazard_<divId>`). **Replace with**: Python scheduled worker writing `hazard_observations` & `notification_jobs`. |
| `brain.yml` | Every 6 hours | `ml/pipeline/brain.py` | Streams `votes` + last 45 days of `danger_alerts`, computes `trustScore`, clusters duplicates (`0.4 km`, `180 min`), applies TTL expiry, updates `risk_cells` & `trust_profiles`. **Replace with**: Python scheduled worker querying PostgreSQL/PostGIS. |

---

## 3. FCM Notification Workflows & Zero-Firebase Replacement

1. **Token registration**: `UserService` & `NotificationService` store `fcmToken` on `users/{uid}` and handle `onTokenRefresh`.
2. **Topic subscriptions**: `AuthService` subscribes to `general_alerts`; `TopicService` subscribes to `gh5_<geohash5>` and `hazard_<division>`.
3. **Foreground / Background / Terminated**: `FirebaseMessaging.onMessage`, `onMessageOpenedApp`, and top-level `_firebaseMessagingBackgroundHandler`.
4. **Zero-Firebase Replacement (`PushDeliveryProvider`)**:
   - **Foreground**: Authenticated WebSocket (`wss://api.../ws`) delivering real-time JSON envelopes.
   - **Background (experimental)**: UnifiedPush connector (`push_subscriptions` table storing encrypted endpoint/key) on devices with a compatible Android distributor installed.
   - **Recovery**: Periodic Android WorkManager sync (>= 15 min) polling `GET /api/v1/notifications`.
   - **Honesty constraint**: Do not claim immediate background SOS delivery on all Android devices without a UnifiedPush distributor.
