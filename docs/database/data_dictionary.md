# Pashe Achi 2.0 — PostgreSQL + PostGIS Data Dictionary

All timestamps are `TIMESTAMPTZ` (UTC). All public resource primary keys are `UUID`. Spatial columns use `GEOGRAPHY(POINT, 4326)` with `GIST` indexes.

## Domain 1: Identity
- **`users`**: Core user accounts (`id`, `email`, `phone`, `phone_hash` SHA-256 for contact matching, `google_sub`, `display_name`, `account_status` `active|suspended|deleted`, `preferred_language`, `created_at`, `updated_at`).
- **`user_credentials`**: Argon2id password hashes (`user_id` FK→`users`, `password_hash`, `password_updated_at`).
- **`user_roles`**: RBAC assignments (`user_id`, `role` `user|moderator|admin`, `granted_at`).
- **`devices`**: Registered client devices (`id`, `user_id`, `device_fingerprint`, `platform` `android|ios|web`, `app_version`, `last_seen_at`).
- **`user_sessions`**: Refresh-token family tracking (`id`, `user_id`, `device_id`, `refresh_token_hash`, `token_family_id`, `expires_at`, `revoked_at`).
- **`user_preferences`**: App settings (`user_id`, `locale`, `ai_consent`, `stealth_confirm_enabled`, `low_battery_share_enabled`, `notification_preferences` JSONB).
- **`emergency_contacts`**: Private user contacts (`id`, `user_id`, `contact_name`, `phone_encrypted` Fernet/AES, `phone_hash`, `relationship`, `priority` 1–10).

## Domain 2: SOS
- **`sos_events`**: Emergency SOS incidents (`id` client-generated UUID for idempotency, `user_id`, `event_type` `manual|stealth|fall|crash|duress|checkin_overdue`, `status`, `location` `GEOGRAPHY(POINT,4326)`, `is_automatic`, `is_stealth`, `acknowledged_at`, `resolved_at`).
- **`sos_locations`**: Breadcrumb location stream (`id` BIGSERIAL, `sos_event_id`, `location` `GEOGRAPHY(POINT,4326)`, `accuracy_meters`, `captured_at`).
- **`sos_shares`**: Expiring/revocable live tracking links (`id`, `sos_event_id`, `token_hash` unique, `expires_at`, `revoked_at`).
- **`sos_recipients`**: Per-recipient delivery state (`id`, `sos_event_id`, `recipient_id`, `delivery_status` `pending|accepted|delivered|failed`).
- **`sos_acknowledgements`**: Responder acknowledgements (`id`, `sos_event_id`, `user_id`, `note`, `acknowledged_at`).
- **`sos_event_logs`**: Append-only SOS lifecycle audit trail (`id`, `sos_event_id`, `actor_id`, `event_action`, `metadata_json`).

## Domain 3: Community Safety
- **`danger_alerts`**: Crowdsourced hazard reports (`id`, `reporter_id`, `alert_type`, `title`, `description`, `location` `GEOGRAPHY(POINT,4326)`, `severity` 1–5, `water_depth_level` 0–4, `status`, `is_anonymous`, `cluster_id`, `expires_at`).
- **`alert_votes`**: One vote per user per alert (`alert_id`, `user_id` composite PK, `vote` `confirm|deny|resolved`).
- **`alert_reports`**: Abuse reports (`id`, `alert_id`, `reporter_id` unique pair, `reason`, `status`).
- **`alert_media`**: Cloudinary image references (`id`, `alert_id`, `cloudinary_public_id`, `media_url`, `is_blurred`). No binaries stored in Postgres.
- **`moderation_actions`**: Moderator audit trail (`id`, `moderator_id`, `alert_id`, `target_user_id`, `action`, `reason`).

## Domain 4: Chat
- **`conversations`**: Chat rooms (`id`, `conversation_type` `direct|support`).
- **`conversation_members`**: Room membership (`conversation_id`, `user_id` composite PK).
- **`messages`**: Chat messages (`id`, `conversation_id`, `sender_id`, `message_type` `text|image`, `ciphertext`, `edited_at`, `deleted_at`).
- **`message_attachments`**: Cloudinary attachment metadata (`id`, `message_id`, `cloudinary_public_id`, `media_url`).
- **`blocked_users`**: User block list (`blocker_id`, `blocked_id` composite PK with `blocker_id <> blocked_id`).

## Domain 5: Disaster Intelligence
- **`hazard_sources`**: External data providers (`id`, `name`, `source_type`, `base_url`).
- **`risk_cells`**: Spatial risk grid (`id`, `geohash`, `location` `GEOGRAPHY(POINT,4326)`, `risk_score`, `band`, `dominant_type`, `hourly_distribution`).
- **`flood_cells`**: Flood prediction cells (`id`, `geohash`, `location` `GEOGRAPHY(POINT,4326)`, `depth_estimate_m`, `predicted_risk`).
- **`weather_observations`**: Historical/live weather snapshots (`id`, `source_id`, `location`, `rainfall_mm`, `temperature_c`, `humidity_pct`, `wind_gust_kmh`, `aqi_approx_us`, `observed_at`).
- **`resilience_scores`**: Division-level resilience index (`id`, `division`, `score` 0–100, `band`, `components_json`, `calculation_version`, `recorded_at`).
- **`hazard_observations`**: Observed hazard events (`id`, `source_id`, `hazard_type`, `location`, `severity` 1–5, `summary`, `observed_at`).

## Domain 6: Women's Safety
- **`trusted_circles`**: User safety circles (`id`, `owner_id`, `name`).
- **`trusted_circle_members`**: Circle memberships (`id`, `circle_id`, `user_id` unique pair, `invitation_status`).
- **`ride_sessions`**: CNG/rickshaw/ride-share tracking (`id`, `user_id`, `vehicle_type`, `vehicle_info`, `destination`, `last_location`, `status`, `started_at`, `ended_at`).
- **`checkin_sessions`**: Timed safety check-ins (`id`, `user_id`, `due_at`, `status` `active|completed|escalated|cancelled`, `escalated_at`).
- **`evidence_metadata`**: Encrypted evidence vault metadata (`id`, `owner_id`, `kind`, `encrypted_object_ref`, `sha256_checksum`, `chain_hash`, `captured_location`).
- **`evidence_audit_logs`**: Append-only evidence access/tamper log (`id`, `evidence_id`, `actor_id`, `action`, `details`).

## Domain 7: Infrastructure & Notifications
- **`push_subscriptions`**: UnifiedPush/WebSocket device endpoints (`id`, `user_id`, `device_id`, `provider`, `endpoint_encrypted`, `public_key_encrypted`).
- **`notification_jobs`**: Transactional outbox queue (`id`, `user_id`, `notification_type`, `payload`, `status`, `attempts`, `next_attempt_at`).
- **`notification_attempts`**: Per-attempt delivery log (`id`, `job_id`, `channel`, `status`, `error_message`, `attempted_at`).
- **`audit_logs`**: System-wide append-only security audit log (`id`, `actor_id`, `action`, `resource_type`, `resource_id`, `details`).
- **`background_jobs`**: Scheduled/async worker job queue (`id`, `job_name`, `payload`, `status`, `run_at`).
- **`model_evaluations`**: On-device ML evaluation metrics (`id`, `model_name`, `model_version`, `dataset`, `metric_name`, `metric_value`).
- **`api_metrics`**: Endpoint latency & status telemetry (`id`, `endpoint`, `method`, `status_code`, `duration_ms`, `recorded_at`).
