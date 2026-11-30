# Pashe Achi 2.0 — Target Architecture

## 1. Architectural Principles
- **Zero Firebase**: No `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_messaging`, `cloud_functions`, `firebase_app_check`, or `firebase_ai`.
- **PostgreSQL-First via FastAPI**: Flutter and React **never** connect directly to PostgreSQL or Supabase client SDKs. FastAPI is the sole API, auth, validation, and transaction boundary.
- **Supabase as Managed PostgreSQL Only**: Supabase Free hosts PostgreSQL + PostGIS; Supabase Auth, Realtime, and Storage are not used.
- **Preserved Edge Intelligence**: All 5 on-device TFLite classifiers (`AcousticEventClassifier`, `BanglaSafetyClassifier`, `FloodLstmPredictor`, `HarCrashClassifier`, `DisasterVisionClassifier`), `PhysicsFallMonitor`, `EvidenceVault` (AES-GCM + SHA-256 chain), `CalculatorDisguise`, `FLAG_SECURE`, bilingual `en`/`bn` UI, and `flutter_map`/sensors remain local in Flutter.

## 2. System Topology

```
+-------------------------------------------------------------------+
|               Pashe Achi Flutter App (Android / iOS)              |
|  UI & Provider (AppStateService) · Maps · Sensors · Bilingual UI  |
|  On-Device ML (TFLite + ML Kit) · EvidenceVault · PinStore        |
|  Repositories -> Drift/SQLite (Offline Queue & Cache)             |
|  ApiClient (HTTPS + JWT) · WebSocket Client · PushDeliveryProvider|
+---------------------------------+---------------------------------+
                                  | HTTPS (REST) & WSS
                                  v
+-------------------------------------------------------------------+
|                   FastAPI Backend (Python 3.11+)                  |
|  Auth (JWT + Argon2id + Google ID Token) · RBAC · Rate Limiting   |
|  REST APIs (/api/v1/*) · WebSocket Hub (/ws) · Transactional Outbox|
|  Python Workers (Notifications, Check-in Watch, Hazards, Brain)   |
|  External Adapters: Gemini/Groq/OpenRouter · Open-Meteo/OW · ORS  |
+----------------+----------------------------------+---------------+
                 | SQLAlchemy 2.x + asyncpg         |
                 v                                  v
+---------------------------------+  +------------------------------+
|  Supabase Managed PostgreSQL    |  |  External Services           |
|  + PostGIS (GEOGRAPHY, GIST)    |  |  - Cloudinary (Media)        |
|  8 Logical Domains · Alembic    |  |  - UnifiedPush (Experimental)|
+---------------------------------+  |  - React + TS Admin Dashboard|
                                     +------------------------------+
```

## 3. Eight PostgreSQL Logical Domains (`public` schema)
1. **Identity**: `users`, `user_credentials`, `user_sessions`, `user_roles`, `devices`, `user_preferences`, `emergency_contacts`
2. **SOS**: `sos_events`, `sos_locations`, `sos_shares`, `sos_acknowledgements`, `sos_recipients`, `sos_event_logs`
3. **Community Safety**: `danger_alerts`, `alert_votes`, `alert_reports`, `alert_media`, `moderation_actions`
4. **Messaging**: `conversations`, `conversation_members`, `messages`, `message_attachments`, `blocked_users`
5. **Disaster Intelligence**: `risk_cells`, `flood_cells`, `weather_observations`, `resilience_scores`, `hazard_observations`, `hazard_sources`
6. **Women's Safety**: `trusted_circles`, `trusted_circle_members`, `ride_sessions`, `checkin_sessions`, `evidence_metadata`, `evidence_audit_logs`
7. **Notifications & Background Tasks**: `push_subscriptions`, `notification_jobs`, `notification_attempts`, `background_jobs`, `scheduled_tasks`
8. **Admin & Intelligence**: `audit_logs`, `admin_actions`, `model_evaluations`, `api_metrics`, `system_settings`

## 4. Prioritized Migration Plan & Acceptance Criteria
1. **Phase 0 (Backup)**: Git commit, `firebase-v1.0.0` tag, `migration/postgresql-backend` branch, Firestore export. *Gate*: Reproducible v1.0.0 backup.
2. **Phase 1 (DB Foundation)**: Supabase + PostGIS + SQLAlchemy + Alembic migrations. *Gate*: Local/managed CRUD + `ST_DWithin` tests pass.
3. **Phase 2 (Auth)**: Argon2id, JWT access, rotating refresh tokens, Google ID token verification, RBAC. *Gate*: Auth & security test suite passes.
4. **Phase 3 (Flutter Abstraction)**: `ApiClient`, `flutter_secure_storage` tokens, Drift/SQLite, Repository interfaces. *Gate*: App compiles & authenticates via FastAPI.
5. **Phase 4 (SOS & Push)**: UUID idempotent SOS, transactional outbox, `sos_shares`, `PushDeliveryProvider`. *Gate*: Offline queue flush, duplicate prevention, and live share tests pass.
6. **Phase 5 (Community & Chat)**: Danger alerts, PostGIS nearby queries, atomic voting, moderation, WS chat, blocking. *Gate*: Concurrent vote & block enforcement tests pass.
7. **Phase 6 (Women's Safety)**: Circles, check-ins, rides, evidence metadata, escalation worker. *Gate*: Overdue check-in escalation & privacy tests pass.
8. **Phase 7 (Hazards & AI)**: Backend Gemini/Groq/OpenRouter tools, PostGIS risk/flood cells, ORS proxy. *Gate*: Tool auth & timeout fallback tests pass.
9. **Phase 8 (Admin Dashboard)**: React + TS + Vite + Tailwind + Leaflet + Recharts. *Gate*: Role-protected moderation & live incident view works.
10. **Phase 9 (Firebase Removal)**: Remove all Firebase SDKs/plugins/configs/workflows. *Gate*: `flutter analyze`, `flutter test`, and `flutter build apk` pass with zero Firebase references.
