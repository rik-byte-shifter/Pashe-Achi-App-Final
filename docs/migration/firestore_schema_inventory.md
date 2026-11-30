# Firestore Schema & Security Rules Inventory

> Complete inventory of Firestore collections, subcollections, indexes, and security rules in `firestore.rules` and `firestore.indexes.json`.

## 1. Collections & Document Structures

| Collection / Path | Key Fields | Writers | Readers | Real-time Listeners |
|---|---|---|---|---|
| `users/{uid}` | `name`, `email`, `phoneNumber`, `profileImage`, `fcmToken`, `lastKnownLocation` (`GeoPoint`), `isOnline`, `preferences.topics`, `createdAt`, `updatedAt` | Client (owner), Python scripts | Client (owner), Cloud Functions, Python scripts | `ProfileScreen`, `AppStateService` |
| `users/{uid}/invites/{nonce}` | `expiresAt` (`Timestamp`) | Client (owner via `CircleService`) | Firestore Rules (`get`/`exists` during `circle_links` create) | None |
| `user_presence/{uid}` | `geohash` (len 6), `isOnline` (`bool`), `lastSeen`, `updatedAt` | Client (owner via `UserService`) | Signed-in clients (geohash prefix queries), `fanout.ts` | None |
| `users_public/{uid}` | `displayName`, `photoUrl`, `phoneHash` (SHA-256 digits) | Client (owner) | Signed-in clients, `fanout.ts` | `ChatService` |
| `danger_alerts/{alertId}` | `userId` (`uid` or `'anon'`), `userName`, `title`, `description`, `location` (`GeoPoint`), `locationName`, `timestamp`, `alertType`, `severity` (1-5), `isActive`, `geohash` (len 9), `imageUrl`, `depth` (`Waterlogging`), server-only: `ai`, `trust`, `status`, `clusterId`, `verified`, `moderation`, `confirmCount`, `denyCount`, `isDuplicate` | Client (create/update/delete), `brain.py` (enrichment/TTL) | Signed-in clients, `dispatch.py`, `brain.py` | `DangerAlertService.getAlerts` (`.snapshots()`) |
| `danger_alerts/{alertId}/private/owner` | `ownerUid` | Client (batch create with anon alert) | Owner only | None |
| `danger_alerts/{alertId}/votes/{uid}` | `choice` (`confirm`\|`deny`\|`resolved`), `createdAt` | Client (one create per user) | Signed-in clients, `brain.py` | None |
| `sos_alerts/{sosId}` | `userId`, `timestamp`, `location` (`GeoPoint`), `geohash` (len 9), `message`, `dangerAlertId`, `shareToken`, `isStealth` | Client (`SosService`) | Owner + `sos_access` readers, `onSosCreated`, `dispatch.py` | None |
| `sos_access/{ownerId}/readers/{readerId}` | `linkedAt` | Cloud Function `linkEmergencyContacts` (client write blocked) | Firestore Rules (`canReadSos`) | None |
| `sos_shares/{token}` | `ownerUid`, `createdAt`, `expiresAt`, `lastLoc` (`{lat, lng}`), `lastAt`, `status` (`active`\|`ended`), `alertId` | Client (`SosService`) | Public `get` if `expiresAt > request.time` (`list: false`), `web_share/index.html` | `web_share/index.html` (`onSnapshot`) |
| `emergency_contacts/{contactId}` | `userId`, `name`, `phoneNumber`, `relationship`, `priority` | Client (owner) | Client (owner), `fanout.ts` | `EmergencyContactService` |
| `reports/{reportId}` | `userId`, `status` (`pending`), category/text | Client (owner) | Signed-in clients | `ReportService` |
| `user_notifications/{uid}/items/{id}` | `targetUserId`, `senderUserId`, `title`, `body`, `data` (`map`), `createdAt`, `seen`, `seenAt` | Client (only if `canNotifyTarget`), `fanout.ts`, `onMessageCreated` | Owner (`read`, `update` `seen`/`seenAt`, `delete`) | `NotificationService` (`.snapshots()`) |
| `chat_threads/{threadId}` | `participants` (len 2), `lastMessage`, `updatedAt` | Client (participants, block-checked) | Participants | `ChatService.getThreads` (`.snapshots()`) |
| `chat_threads/{threadId}/messages/{msgId}` | `senderId`, `text`, `isRead`, `type` (`text`\|`image`), `imageUrl` (`res.cloudinary.com`), `timestamp` | Client (participants, block-checked) | Participants | `ChatService.getMessages` (`.snapshots()`) |
| `blocks/{uid}/blocked/{peerId}` | `blockedAt` | Client (owner) | Client (owner), Rules | None |
| `safe_walks/{walkId}` | `userId`, route/timer fields | Client (owner) | Client (owner) | None |
| `app_config/{docId}` | `feature_flags`, `ai` (`alertRadiusKm`) | Admin / Console | Signed-in clients, Functions | None |
| `risk_cells/{cellId}` | `score`, `band`, `dominantType`, `hourly`, `hScore`, `hHourly` | `brain.py` | Signed-in clients (`RiskService`) | None |
| `flood_cells/{cellId}` | Flood cell scores/depths | `brain.py` / pipeline | Signed-in clients | None |
| `ai_usage/{dayId}` | `count`, `updatedAt` | Signed-in clients | Signed-in clients | None |
| `hazard_state/{docId}` | `dispatch` (`lastAt`, `sentAlertIds`), `bd_cyclone` (`sentAt`) | `dispatch.py`, `hazard_push.py` | Denied to clients (`false`) | None |
| `circle_links/{owner_member}` | `ownerUid`, `memberUid`, `nonce`, `createdAt` | Client (with valid unexpired invite nonce) | `ownerUid` or `memberUid` | None |
| `live_shares/{id}` | `ownerUid`, `members` (<=10), `active`, `lat`, `lng`, `speed`, `updatedAt`, `expiresAt`, `vehicle` | Client (owner) | Owner or `members` if unexpired | None |
| `checkins/{id}` | `ownerUid`, `active`, `escalated`, `deadline`, `liveShareId`, `ownerName` | Client (owner), `checkin_watch.py` | Owner | None |
| `alert_reports/{alertId_uid}` | `alertId`, `reporterUid`, `createdAt` | Client (create once) | Reporter only | None |
| `trust_profiles/{uid}` | Trust metrics | `brain.py` | Owner only | None |
| `ai_audit/{auditId}` | Audit data | Server | Denied to clients (`false`) | None |

---

## 2. Composite Indexes (`firestore.indexes.json`)
1. `danger_alerts`: `(isActive ASC, timestamp DESC)`
2. `danger_alerts`: `(isActive ASC, location ASC, timestamp DESC)`
3. `danger_alerts`: `(isActive ASC, geohash ASC)`
4. `user_presence`: `(isOnline ASC, geohash ASC)`
5. `users`: `(isOnline ASC, lastKnownLocation ASC)`
6. `checkins`: `(active ASC, escalated ASC, deadline ASC)`

---

## 3. Geohash & Spatial Query Inventory
- **`lib/core/geo/geohash.dart`**: Precision-9 encoding for `danger_alerts` & `sos_alerts`; precision-6 for `user_presence`; precision-5 (`gh5_<hash>`) for FCM topic subscriptions; `coverRadius` + `successor` prefix range queries.
- **`lib/services/danger_alert_service.dart`**: Queries `danger_alerts` by `geohash` prefix (`startAt`/`endBefore`) + client-side `haversineKm` filtering.
- **`lib/services/user_service.dart`**: Queries `user_presence` by `geohash` prefix + `GeoHash.centerOf` Haversine check.
- **`lib/services/ai/risk_service.dart`**: Queries `risk_cells` by `FieldPath.documentId` geohash prefix range.
- **`lib/services/routing/route_planner.dart`**: Fetches nearby `danger_alerts` and converts geohash bounds to avoid-polygons for OpenRouteService.
- **`functions/src/fanout.ts` & `ml/pipeline/dispatch.py`**: Geohash prefix fanout.
- **PostgreSQL/PostGIS Replacement**: Replace prefix range scans and client-side Haversine loops with `GEOGRAPHY(POINT, 4326)` columns, `GIST` indexes, `ST_DWithin`, and `ST_Intersects` in FastAPI.
