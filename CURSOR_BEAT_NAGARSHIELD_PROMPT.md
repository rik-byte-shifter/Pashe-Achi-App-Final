# Pashe Achi: Beat-NagarShield Upgrade Plan + Cursor Master Prompt

Generated from a full read of `REPOMIX.md` (204 text files, 33,477 lines, packed 2026-11-06) plus the NagarShield BD description, API list and 3 screenshots.

How to use: save this file in the repo root. In Cursor (Agent mode) say: *"Read CURSOR_BEAT_NAGARSHIELD_PROMPT.md. Execute Part C phase by phase. After each phase run flutter analyze and flutter test, print the phase report, then wait for 'continue'."*

---

# PART A: What I verified in YOUR repo (facts the agent must re-check before editing)

## A1. What you already have (strong; do not rebuild)
Flutter + Firebase Spark app: Auth/Google sign-in, Firestore, FCM, Cloudinary uploads; SOS with countdown; stealth shake SOS; emergency contacts + SMS/call sheet; danger alerts with geohash queries; community votes; chat with block + image attach; scam checker (Gemini JSON); Gemini assistant with function calling (`nearest_safe_places`, `area_risk`) + offline KB; voice in/out (speech_to_text, flutter_tts); on-device rule classifier + linear text model loader; risk map from `risk_cells`; ORS safe-walk routing with `avoid_polygons`; Safe Walk monitor; Overpass nearest help; Open-Meteo/USGS hazard screen; GitHub Actions "brain" (trust, clusters, expiry, risk cells) and hourly lightning push; hardened Firestore rules; feature flags + consent; tests.

## A2. Real defects and gaps found (ordered by importance)

| # | Finding | Where | Why it matters |
|---|---|---|---|
| 1 | **SOS shows fake delivery status.** `_deliveryStatus` jumps `created -> dispatched -> acknowledged -> resolved` locally after a 300 ms delay with no server confirmation. UI text says it alerts "emergency services" but nothing contacts any authority. | `sos_screen.dart` | Dishonest safety UX; a real risk for users and a credibility risk in demos. |
| 2 | **Closed-app alerts do not work.** `serverPushFanout=false`; nearby alerts are written as Firestore docs that only an app-side listener turns into notifications. No FCM is sent for nearby SOS/alerts. Only the hourly lightning topic push reaches closed apps. | `notification_service.dart`, `feature_flags.dart` | The core promise ("alert nearby people") fails when the other phone's app is closed. |
| 3 | **Emergency contacts cannot read your SOS.** Rules need `sos_access/{owner}/readers/{contact}`; the only code that writes it is the undeployed Cloud Function. Rule is `write: false` for clients. | `firestore.rules`, `functions/src/*` | Contact-side SOS tracking is impossible today. |
| 4 | **`user_notifications` spam vector.** Any signed-in user can create a notification for any other user (only checks sender == self). | `firestore.rules` | Harassment/spam of other users' phones. |
| 5 | **Stealth SOS gaps.** 5 s confirm exists only when `smartStealth` is on and has no cancel UI; if location is unavailable it returns silently (user thinks SOS sent); runs only while Dart isolate alive (no foreground service); `onFall` triggers SOS without an "Are you OK?" prompt (`nextFallPhase` unused). | `stealth_sos_service.dart`, `gesture_sos_service.dart` | False alarms and silent failures. |
| 6 | **ML assets are missing.** `assets/ml/` contains only `.gitkeep` + README. `gesture.tflite`, `alert_type.json`, `alert_severity.json` are absent, so every "ML" path silently falls back to rules. | `pubspec.yaml`, `alert_ai.dart`, `gesture_sos_service.dart` | "AI" claims are not backed by shipped models. |
| 7 | **No localization at all.** No `flutter_localizations`, no ARB, no `AppLocalizations`. Bangla appears only inside keyword lists. All UI is hard-coded English. | whole `lib/` | For a Bangladesh app this is the biggest visible gap; NagarShield has an EN toggle + Bangla overlays. |
| 8 | **Hazard coverage is thin.** `HazardService` handles only thunderstorm, wind gust >60 km/h, USGS quake; swallows all errors with `catch (_) {}`; no flood, heat index, AQI, cyclone, river level; screen says "Weather and quakes". | `hazard_service.dart`, `hazard_screen.dart` | NagarShield's headline value is exactly flood/heat/AQI/waterlogging. |
| 9 | **Home screen overflow risk.** Up to ~10 cards inside `Expanded(Padding(Column(...)))` with no scroll view. | `home_screen.dart` | RenderFlex overflow on normal phones. |
| 10 | **Knowledge base is tiny.** 7 English chunks in Dart; `assets/kb/offline.json` is a placeholder note; `kb/bn/emergency.md` is nearly empty. No cyclone, lightning, heat stroke, electrocution, snakebite, drowning, earthquake, waterlogging content. | `assistant_local.dart`, `kb/` | Assistant says "I don't know" for most Bangladesh hazards. |
| 11 | **Risk map UX bugs.** `UnsafeAreasScreen` map starts at hard-coded Dhaka (ignores user location), list is not sorted by risk, empty state text references the pipeline. | `unsafe_areas_screen.dart` | Looks broken outside Dhaka. |
| 12 | **Brain pipeline will hit free quota.** Reads all alerts from 90 days and one `votes` subcollection query per alert (N+1); cluster ids are list indexes (`c0`, `c1`) that change every run; deletes stale cells each run. | `ml/pipeline/brain.py` | 50K reads/day Spark limit; unstable IDs break votes/links. |
| 13 | **Release/config hygiene.** Release signed with debug key; `applicationId` is `com.example.*`; no R8/ProGuard config; `reports` readable by every signed-in user (private feedback exposed); `hazard_*` topic subscription must be verified in app code. | `build.gradle.kts`, `firestore.rules` | Not shippable; privacy leak. |
| 14 | **Daily Gemini cap is client-side only** (SharedPreferences) so it is trivially bypassed; model name hard-coded (`gemini-2.5-flash-lite`). | `gemini_assistant.dart` | Quota exhaustion for all users. Move model name to `app_config/ai`. |
| 15 | Placeholder `appLog` emoji noise, 35 `catch (_)` blocks that hide failures, `SosScreen` not using theme/dark mode. | various | Maintainability. |

## A3. NagarShield BD: honest read of what it is
Screenshots show: 4 live tiles (Flood 13/100, Heat 38/100, Traffic 26/100, Resilience 28/100 with weights 30/25/25), Google Maps with traffic layer, GIS Schematic toggle, quick-locate by division, EN/Bangla toggle, alert bell, 5 tabs (Map, Hazards, Metro, Drainage, AI), and an "AI Urban Copilot" (Gemini 1.5 Flash + grounding) giving a templated summary.

Strengths to match: environmental/flood/heat/AQI dashboard, compound resilience score, Bangla/English, division quick-locate, hazard tab, transit fallback idea, AI that cites live telemetry.

Weaknesses to exploit:
- Nothing visible about **personal safety**: no SOS, no trusted contacts, no stealth trigger, no chat, no scam check, no safe walk.
- WASA pump and Metro "live" feeds have **no named API/vendor**; Bangladesh has no public WASA pump or live Metro train-position API that I can confirm. Treat those as probably simulated. Do **not** copy fake live data; label scheduled/static data honestly.
- Their AI answer reports "drainage 20% nominal" at 0 mm rain, which looks synthetic.
- Gemini 1.5 Flash is an older model that Google has been retiring (verify on Google AI docs); you already use a current Flash-Lite.
- Single-purpose (urban flooding/traffic); you can be a superset: **safety + hazards + resilience**.

## A4. Strategy: become the superset
NagarShield = city resilience dashboard. Pashe Achi = **personal safety that also understands Bangladesh's physical hazards**. Beat them by (1) adding every hazard layer they have using real free APIs, (2) keeping everything they lack, (3) being honest about data provenance, (4) Bangla-first, (5) working when the app is closed and when the network is bad.

## A5. Free data sources to integrate (no paid plan, verify each before use)
| Need | Source | Notes |
|---|---|---|
| Rain nowcast/forecast, temperature, humidity, apparent temp, wind, weather code | Open-Meteo Forecast API (`api.open-meteo.com/v1/forecast`) | No key; fair use; use `minutely_15`/`hourly` precipitation. |
| Air quality (PM2.5, PM10, US AQI) | Open-Meteo Air Quality API (`air-quality-api.open-meteo.com/v1/air-quality`) | Replaces OpenWeatherMap AQI; no key. |
| River discharge / flood outlook | Open-Meteo Flood API (`flood-api.open-meteo.com/v1/flood`, GloFAS) | Model estimate, label as such. |
| Heat index | Compute on-device from temperature + relative humidity (NWS Rothfusz formula) | Also show Open-Meteo `apparent_temperature`. |
| Earthquakes | USGS GeoJSON (already used) | Keep. |
| Cyclone/flood/major disasters | GDACS RSS/GeoJSON (free) | Filter to Bangladesh bounding box + Bay of Bengal; verify feed URL. |
| Hospitals, police, fire, pharmacy, shelters, assembly points | Overpass (already used) + tags `amenity=shelter`, `emergency=assembly_point`, `social_facility=shelter` | OSM coverage is uneven; always show "Call 999". |
| Routing | OpenRouteService (already used) | `avoid_polygons` for flooded cells. |
| River levels (optional, risky) | Bangladesh FFWC website | No official stable API; only add if a stable machine-readable endpoint exists. Otherwise skip. |
| Push when app closed | FCM topics from GitHub Actions (Admin SDK) | Free; cron min 5 min and can be delayed. |
| Public live-location page | Firebase Hosting on Spark (`firebase.json` already has hosting) | Static page reading a token doc. |

---

# PART B: Feature list to beat NagarShield (summary)

**Hazards and resilience (match + exceed)**
1. Hazards tab v2: flood/waterlogging risk, heat index, AQI, lightning, wind, cyclone (GDACS), earthquake, river flood outlook, each with source, timestamp, confidence label.
2. Compound **Personal Resilience Score** (0-100) with an editable weight sheet and "why this score" explanation.
3. 8 divisions + 64 districts quick-locate with per-area summary.
4. Waterlogging crowdsourcing: Dry / Ankle / Knee / Waist / Impassable depth reports with votes and fast expiry; heat layer on map.
5. New report types: Waterlogging, Open manhole, Fallen tree/pole, Live wire, Road blocked.
6. Flood-aware routing: avoid waterlogged cells; prefer higher ground; "route to shelter/hospital".
7. Shelter/assembly-point finder.
8. Transit panel with **honest** static metro/bus info (no fake live trains).

**Safety (things they do not have, now made reliable)**
9. Honest SOS: real delivery states, retry queue, offline SMS fallback, live-location share link with token.
10. Closed-app push via GitHub Actions FCM topics (nearby SOS/high-severity, hazards).
11. Stealth SOS with foreground service, cancellable confirm, fall "Are you OK?" prompt.
12. Safe Timer, fake call, low-battery last-location share.
13. Contacts can actually follow an SOS.

**Language, AI, trust**
14. Full Bangla/English localization with language toggle and Bangla numerals.
15. Copilot v2: new tools (`hazards_now`, `resilience_score`, `waterlogging_near`, `nearest_shelter`, `safe_route`), Bangla KB with verified sources, cited answers, model name from remote config.
16. Real shipped ML models or honest removal of ML claims.

**Proof**
17. In-app/Streamlit evaluation dashboard, seeded demo data, screenshots, evaluation chapter.
18. Release hardening (signing, appId, R8, rules).

---

# PART C: THE CURSOR MASTER PROMPT (copy everything below this line into Cursor)

## 0. ROLE AND RULES

You are a senior Flutter + Firebase + applied-ML engineer upgrading **Pashe Achi** (`pashe_achi_app_project`, Bangladesh community-safety app) so that it surpasses a competitor, **NagarShield BD** (urban flood/heat/traffic resilience dashboard), in every aspect while keeping Pashe Achi's personal-safety strengths.

Operating rules (strict):
1. Work phase by phase (Part C.3). Finish a phase (code, rules, indexes, tests, docs) before the next. After each phase run `flutter analyze` and `flutter test`, fix everything you introduced, and print a phase report: files changed, new collections/fields, new secrets/manual steps, what to verify on a device.
2. **Free Spark plan only.** No Cloud Functions deployment, no paid APIs, no billing. Server-side work runs on **GitHub Actions + Python + Firebase Admin SDK** (existing pattern in `ml/pipeline/` and `.github/workflows/`). `functions/` stays source-only.
3. **No secrets in the client or repo.** Keys come from `--dart-define`, `local.properties`, or GitHub Secrets. Never commit keys. Update `.env.example`.
4. **Do not break existing behavior.** Only add optional fields; keep current palette (`lib/core/app_colors.dart`), bottom nav (Home, Chat, Report, Profile) unless a phase says otherwise, and existing collections. Every new feature sits behind `FeatureFlags` / `AiConsent` (default off unless a phase says default on) with graceful fallback.
5. **SOS must never depend on AI, on Gemini, on any new API, or on a feature flag.** SOS must be honest: never show a state the server did not confirm.
6. **Honesty about data.** Every hazard value shows source, fetched-at time, and a label: `Observed`, `Forecast`, `Model estimate`, `Community report`, or `Scheduled (static)`. Never fabricate "live" data, never invent WASA/Metro/drainage numbers, never label any place "safe" (use "No reports yet").
7. **Privacy.** No exact location, name, phone, or contact data to any LLM or topic name. FCM topics use geohash precision 4 or 5 only. No demographic features in any model. No audio/camera frame storage or upload.
8. Dart rules: null-safe, `super.key`, `const`, `context.mounted` after every `await` that precedes `BuildContext` use, `withValues(alpha:)`, the `appLog` logger instead of `print`, no empty `catch (_) {}` (log via `appLog` at minimum), `rethrow` not `throw e`.
9. All new UI strings go through localization (Phase 1). Until Phase 1 lands, put strings in one `lib/core/strings_pending.dart` to migrate.
10. Do not hard-code phone numbers from memory; load emergency numbers only from the verified KB (source URL + last-verified date). Existing verified: 999, 102, 109, 1098 (see `assistant_local.dart`). Any new number must be verified against an official government source and cited; if you cannot verify, omit it and note it in the report.
11. Ask me a question only if truly blocking; otherwise decide, record the decision in the report, continue.
12. Do not change Firebase project, `applicationId`, or signing without asking (Phase 10 prepares them but waits for my confirmation).

## 1. VERIFIED PROJECT FACTS (re-check in code before editing)

- Stack: Flutter (`sdk ^3.7.0`), Provider (`AppStateService`), firebase_core/auth/firestore/messaging/app_check, `firebase_ai` (`FirebaseAI.googleAI()`, model `gemini-2.5-flash-lite`), google_maps_flutter + flutter_map (+ marker cluster), geolocator, shake, sensors_plus, tflite_flutter, google_mlkit_image_labeling, speech_to_text, flutter_tts, flutter_contacts, url_launcher, share_plus, shared_preferences, cloudinary_public, audioplayers, lottie.
- Collections (see `firestore.rules`): `users`, `users_public`, `user_presence` (geohash6 only), `danger_alerts` (+`votes`), `sos_alerts`, `sos_access/{owner}/readers/{reader}`, `emergency_contacts`, `reports`, `user_notifications/{uid}/items`, `chat_threads/{id}/messages`, `blocks`, `safe_walks`, `app_config`, `risk_cells`, `trust_profiles`, `ai_audit`, `hazard_state` (written by Admin).
- Allowed alert types in rules: Robbery, Assault, Suspicious Activity, Harassment, Traffic Accident, Fire, Natural Disaster, Other, Emergency SOS. Rule on create validates exact key sets; server-owned fields blocked.
- Existing scheduled jobs: `brain.yml` (every 6 h), `hazard.yml` (hourly lightning push to topics `hazard_<division>`).
- Divisions map `kDivisions` has 8 divisions in `hazard_service.dart` and `hazard_push.py`.
- Notification channel id: `danger_alerts_channel`.
- `FeatureFlags` keys and `AiConsent` keys exist (see files). Add new keys in both places.

## 2. KNOWN DEFECTS TO FIX FIRST (Phase 0): confirm each in code

1. `sos_screen.dart` fakes `dispatched/acknowledged/resolved`.
2. No closed-app FCM for nearby alerts (`serverPushFanout=false`).
3. `sos_access/readers` never written (contacts can't read SOS).
4. `user_notifications` create rule allows spam to any user.
5. Stealth: confirm only with `smartStealth`, not cancellable; silent return when no location; no foreground service; `onFall` sends without an "Are you OK?" prompt.
6. `assets/ml/*` model files absent (gesture.tflite, alert_type.json, alert_severity.json).
7. `home_screen.dart` card Column not scrollable.
8. `UnsafeAreasScreen` fixed Dhaka center; list not sorted.
9. `brain.py` N+1 votes reads and unstable cluster ids.
10. `reports` readable by all signed-in users.
11. Silent `catch (_) {}` (35 occurrences), release signed with debug key, `com.example` id.

## 3. PHASES

### PHASE 0: Truth, safety and hygiene (no new features)

**0.1 Honest SOS** (`sos_screen.dart`, `stealth_sos_service.dart`, new `lib/services/sos_service.dart`)
- Extract SOS sending into `SosService.send({isStealth})` returning a sealed result: `Created(alertId, sosId)`, `QueuedOffline`, `Failed(reason)`. UI states: `idle`, `countdown`, `sending`, `saved` (Firestore write acknowledged), `queued` (offline), `failed`. Remove the artificial `dispatched/acknowledged/resolved` states. Reword copy: "SOS saved. Nearby app users and your contacts are being notified. This app does not contact police. Call 999 for emergency services." plus a prominent **Call 999** button (`tel:999`) always visible on the SOS screen.
- Offline queue: if Firestore write fails/no network, persist payload in `shared_preferences` (`sos_queue_v1`), retry on connectivity regain and app start (add `connectivity_plus`), keep a visible "Queued, will send when online" state. Also immediately offer the SMS sheet.
- If location is unavailable at send time: use last known position (clearly labeled "approximate/last known"); if none, still send with `location` omitted? **No**, rules require location. Instead show a blocking-free sheet: "No location. Send SMS to contacts or call 999" and never show success.
- Always play sound/vibration per settings but never block sending on audio errors.

**0.2 Stealth reliability** (`stealth_sos_service.dart`)
- 5-second confirmation (configurable 0/5/10 s in Settings, default 5) for ALL stealth triggers, with a persistent high-importance local notification "Sending SOS in 5 s" having a **Cancel** action; cancelling stops the send. Vibration pattern during the window.
- Fall trigger must go through `nextFallPhase` then an "Are you OK?" full-screen prompt (20 s, loud + vibrate); only then SOS.
- If no location: same sheet behavior as 0.1.
- Android foreground service for stealth while enabled (use `flutter_foreground_task`; declare `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `FOREGROUND_SERVICE_SPECIAL_USE` in the manifest; Settings explains why; battery-optimization prompt). Stop it on sign-out and when the toggle is off. iOS: state the limitation in UI.
- Keep triple-shake default; move the sensor loop out of a 20 ms `Timer` in the UI isolate (use the sensors stream directly with sliding window).

**0.3 Contacts can follow an SOS (no Cloud Functions)**
- New collection `sos_shares/{token}`: `{ownerUid, createdAt, expiresAt, lastLoc:{lat,lng}, lastAt, status:'active'|'ended', alertId}` where `token` is a random 22+ char URL-safe string (`Random.secure()`).
- Rules: `get` allowed for anyone **with the token** (no `list`), create/update/delete only by owner, expiry enforced by `expiresAt > request.time` on read, only fields above allowed, max lifetime 6 h.
- While an SOS is active, the app updates `lastLoc` every 15-30 s (foreground service if enabled), stops on "I'm safe" or expiry. Add an "I'm safe" button that ends the share and posts a resolved state.
- Static page `web_share/index.html` on **Firebase Hosting (Spark)**: reads `sos_shares/{token}` through the Firestore REST/JS SDK, shows a map (OSM/Leaflet from CDN) + last update time + "Call 999". Update `firebase.json` hosting `public` to `web_share`. No login required. Page shows only coordinates + time, never name/phone.
- The SMS template (existing `notify_contacts_screen.dart`) includes the share link `https://<project>.web.app/s/<token>` (use hash route `#<token>`). The user still confirms the SMS (OS flow). Do not auto-send SMS.
- Remove the unusable `sos_access` rule dependency from client logic (keep rule harmlessly or delete).

**0.4 Rules hardening** (`firestore.rules` + `firestore.indexes.json` + tests)
- `user_notifications`: client create only allowed when sender has an `sos_shares` relationship or sender and target are chat participants (`chat_threads` with both uids). Otherwise deny; hazard/alert fanout moves to Admin (Phase 5).
- `reports`: read only by owner (`resource.data.userId == auth.uid`); remove global read. Verify the Report screen's "similar report" feature still works (it must query only own reports or be disabled with a flag).
- Add rate limiting where rules can: `danger_alerts` create must have `timestamp` fresh (already). Add `alertType` values in Phase 3.
- Add emulator rules tests (`functions/test/` or a new `rules_test/` using `@firebase/rules-unit-testing`) covering the changes.

**0.5 Home screen and risk map fixes**
- Make Home body scrollable (`CustomScrollView`/`SingleChildScrollView`), group cards in sections (Emergency, Hazards, Tools), SOS button stays pinned at the top. Respect `Theme.of(context)` instead of `platformBrightness` checks.
- `UnsafeAreasScreen`: center on the user position (fallback Dhaka only when permission denied), sort the list by band then score, add legend, "No reports yet" semantics, tap cell for details (counts, dominant types, hour profile bar).

**0.6 Quality sweep**
- Replace the 35 `catch (_) {}` with logged handlers; remove emoji log noise; fix `use_build_context_synchronously`; delete dead code.
- `brain.py` fix (also see Phase 5): stable cluster ids (`sha1` of earliest alert id), aggregate vote counts using a collection-group query once (`votes` collectionGroup) rather than N+1, write only changed docs, cap reads.

**Phase 0 acceptance:** SOS UI never shows a state the server didn't confirm; offline SOS queues and retries; contact link page works in a browser with a test token; rules tests pass; Home scrolls on a 360x640 emulator; analyzer clean.

---

### PHASE 1: Bangla-first localization

- Add `flutter_localizations` + `intl`; enable `generate: true` in `pubspec.yaml`; `l10n.yaml`; `lib/l10n/app_en.arb`, `lib/l10n/app_bn.arb`.
- Migrate **all** user-visible strings (Home, SOS, Hazards, Alerts, Map, Chat, Report, Profile, Settings, Auth, notifications created by the app, assistant UI). Provide natural Bangla (not literal), keep severity labels with icons so color isn't the only cue.
- Language switcher in Settings and an **EN | বাংলা** toggle on Home app bar (persist in `shared_preferences`; default = device locale, fallback Bangla). `MaterialApp.locale` driven by `AppStateService`/a small `LocaleController`.
- Bangla numerals option (`intl` `NumberFormat` with `bn`), localized dates/times (`Asia/Dhaka`).
- Fonts: `google_fonts` Noto Sans Bengali (or bundle the font for offline); verify no clipped glyphs.
- Notification titles/bodies and AI answers follow the selected language.
- Test: golden/widget tests for both locales on Home and SOS; test that no string literal remains in `lib/views` via a simple script `tool/check_hardcoded_strings.dart` (warn mode).

**Acceptance:** whole app usable in Bangla; switching at runtime works; no overflow with Bangla text at 130% font scale.

---

### PHASE 2: Hazard Radar v2 + Personal Resilience Score (matches NagarShield's tiles with real data)

New files: `lib/services/hazards/{open_meteo_service.dart, air_quality_service.dart, flood_outlook_service.dart, gdacs_service.dart, usgs_service.dart, heat_index.dart, hazard_aggregator.dart}`, `lib/models/hazard_snapshot.dart`, `lib/services/hazards/resilience_score.dart`, `lib/views/home/hazards_v2_screen.dart` (replace `HazardScreen` entry; keep old screen as fallback behind a flag), `lib/core/bd_regions.dart` (8 divisions + 64 districts with lat/lng and Bangla names; verify coordinates from a reliable source and cite it in a comment).

**Data (all free, keyless):**
- Open-Meteo forecast: `temperature_2m, relative_humidity_2m, apparent_temperature, precipitation, rain, weather_code, wind_speed_10m, wind_gusts_10m` hourly + `minutely_15=precipitation` for nowcast, timezone `Asia/Dhaka`.
- Open-Meteo Air Quality: `us_aqi, pm2_5, pm10`.
- Open-Meteo Flood API: `river_discharge` (daily) with percent-of-mean context; label `Model estimate`.
- GDACS: Bangladesh/Bay of Bengal cyclone/flood events (verify feed URL and JSON/RSS schema first; if unavailable, degrade gracefully).
- USGS quakes (existing) radius 300 km, M>=4.
- Heat index computed on-device (NWS Rothfusz; handle low-temperature branch). Show both heat index and `apparent_temperature`.

**Scoring (document formulas in `docs/RESILIENCE.md`, unit-test all):**
- `floodRisk` 0-100 from: next-3h and next-24h rainfall (mm/h thresholds tuned for Bangladesh monsoon: >=7.6 mm/h moderate, >=15 heavy, >=30 extreme; cite thresholds), recent community Waterlogging reports within 2 km (Phase 3), river-discharge anomaly.
- `heatRisk` from heat index bands.
- `airRisk` from US AQI bands (>=151 unhealthy, >=201 very unhealthy, >=301 hazardous).
- `stormRisk` from weather codes 95/96/99, gusts, GDACS cyclone proximity.
- `communityRisk` from `risk_cells` at the user cell for the current hour.
- `resilience` = weighted compound (default weights flood 30, heat 20, air 15, storm 15, community 20; user-adjustable sliders in a bottom sheet "Weights", persisted). Show each component, a one-line "why", source chips, and `fetchedAt`. Provide "Data unavailable" per component instead of 0.
- Never output "safe". Use labels: Low / Moderate / High / Severe plus "insufficient data".

**UI:** top tiles (Flood, Heat, Air, Storm, Community) + big Resilience gauge; hourly rain strip (next 12 h) from `minutely_15`/hourly; division/district quick-locate chips + GPS; collapsible "How scores are computed"; per-hazard action advice from the KB (Phase 7). Pull-to-refresh, 10-minute cache, offline shows last snapshot with "Last updated" banner.

**Local alerts:** with `AiConsent.weatherAlerts` on, a WorkManager-style periodic check is not available on Spark-free push; instead rely on Phase 5 topic push. In-app, show a red banner on Home when any component >= High.

**Acceptance:** works with Open-Meteo only (no keys); each source failing independently degrades only its tile; unit tests for heat index, AQI/flood banding, weighting; screenshot matches the 4-tile + gauge layout.

---

### PHASE 3: Waterlogging and urban-hazard crowdsourcing (NagarShield's drainage idea, honestly)

- Extend allowed `alertType` in rules, `DangerAlert` model, `rules_classifier.dart`, `brain.py` TTLs and the alert form with: `Waterlogging`, `Open Manhole`, `Fallen Tree or Pole`, `Live Wire`, `Road Blocked`.
- New optional field `depth` (string enum `dry|ankle|knee|waist|impassable`) for Waterlogging only; add to the rules key allow-list with validation; Bangla labels (শুকনো / গোড়ালি সমান / হাঁটু সমান / কোমর সমান / চলাচল অযোগ্য). Form shows a depth chip row when Waterlogging selected and an optional photo.
- Votes reuse existing `votes` (confirm / deny / resolved). Waterlogging and Open Manhole expire fast: TTL 6 h / 48 h (update `TTL_H` in `brain.py`); "Resolved" by 2 independent users deactivates.
- Map: dedicated layer toggle "Waterlogging" with depth-colored markers + icons (not color only); filter chips for new types; cluster badges; "Community-confirmed" label.
- Local classifier: add Bangla/Banglish keywords for waterlogging/জলাবদ্ধতা, ম্যানহোল, গাছ পড়েছে, তার ছিঁড়ে, রাস্তা বন্ধ; unit tests.
- Moderation: reuse `moderateText` for phone/NID; keep.
- Add `alert_ai` severity rules: Live Wire => severity floor 4 and in-form warning "Stay away, call 999 / the electricity emergency number from verified KB if available".

**Acceptance:** new types create, appear, vote and expire; rules tests cover valid/invalid depth and types; old clients unaffected (fields optional).

---

### PHASE 4: Hazard-aware routing and shelters

- `RoutePlanner`: accept `hazardCells` = active Waterlogging reports (depth >= knee) and confirmed Open Manhole/Fallen Tree/Live Wire reports; build avoid polygons (small circles approximated by 8-gon, 60-150 m radius); add a "Avoids waterlogged roads" route label; add hazard penalty to `scoreRoute` so risk includes hazards; show hazards crossed per route.
- Mode switch: Walking (ORS `foot-walking`) and Driving (`driving-car`) both via ORS; keep the Cloudflare worker proxy updated for both profiles.
- **Shelters:** `SafePlacesService` kinds add `shelter` (`amenity=shelter`, `emergency=assembly_point`, `social_facility=shelter`) and `school` (common cyclone shelter) with a note "Confirm with local authorities"; hospital search sorts by distance and shows "Call ahead".
- "Flood mode" button on Hazards v2: when floodRisk >= High, one tap opens routes to nearest hospital/shelter avoiding reported waterlogging.
- Offline: cache last nearest-places results for 24 h.

**Acceptance:** with seeded waterlogging at a mid-route point, the planner returns an alternative avoiding it or flags it; unit tests on polygon building and penalty.

---

### PHASE 5: Closed-app push via GitHub Actions (free "server")

New `ml/pipeline/dispatch.py` + `.github/workflows/dispatch.yml` (cron every 5 min + `workflow_dispatch`; note jobs may be delayed).
- Topics: client subscribes to `gh5_<geohash5>` for its coarse area (re-subscribe when the cell changes; unsubscribe on sign-out or when location sharing mode is `off`) and to existing `hazard_<division>`. Store the subscribed topic in `users.preferences.topics` (optional).
- Dispatch job: query `sos_alerts` and `danger_alerts` created since last run (use `hazard_state/dispatch` cursor) where severity >= 4 or type SOS, confirmed or trusted (`trust >= 0.5` or `verified`) except SOS (always); send FCM `data`+`notification` messages to the alert's `gh5_` topic **and its 8 neighbors** with title/body in both languages (payload `titleBn/bodyBn`; client picks), `android.priority=high`, `channel_id=danger_alerts_channel`, data `{type, alertId, lat, lng}`. Rate-limit: max 1 push per alert; dedupe by `clusterId`.
- Extend `hazard_push.py` beyond lightning: heavy rain (>=15 mm/h next 3 h), heat index >= 41 C, AQI >= 201, cyclone event from GDACS affecting Bangladesh, quake M>=5 within 300 km. Per division, 6 h cooldown per hazard type via `hazard_state/{division}_{type}`; bilingual text.
- Client: fix `displayBackgroundMessage` to use data titles in the user's language; deep link taps (`alertId`, `lat`, `lng`) to `MapScreen` focus; subscription manager `lib/services/topic_service.dart`.
- Keep the client-side `sendEmergencyAlert` path as fallback only while `serverPushFanout=false`; stop writing cross-user `user_notifications` (rules in 0.4 deny it).
- Document in `docs/PUSH.md`: delivery is best-effort (cron delay 5-15 min); SOS to contacts relies on the SMS/share link, not on this push.
- `brain.py`: optimise as in 0.6 and add `risk_cells` for `Waterlogging` (separate `flood_cells` collection with 2 h half-life, geohash 7) used by Phase 2/4.

**Acceptance:** with app killed, a test hazard/SOS created in Firestore results in a notification on a second device within 10 minutes; tapping opens the map at the alert; secrets only via `FIREBASE_SA`.

---

### PHASE 6: Personal-safety extras that NagarShield lacks

1. **Safe Timer:** user sets a timer ("I'll be home in 30 min"); if not marked safe, an "Are you OK?" prompt then SOS flow with share link (reuse 0.3). Local notifications only.
2. **Fake call:** full-screen incoming-call UI with ringtone (existing audio assets or a bundled one), Bangla/English caller name configurable.
3. **Low-battery last location:** with `battery_plus`, at <=5% and an active safe timer/walk, update `sos_shares` once (only if the user opted in).
4. **Evidence capture (optional flag):** photo/video from the camera saved locally with SHA-256 + timestamp metadata file; share intent only on the user's action; no auto upload.
5. **Siren + flash** button on SOS screen (existing audio asset + `torch_light` or equivalent).
6. **Ride check-in** (CNG/rickshaw/Uber/Pathao): vehicle photo + plate text saved and shared to a contact via the share sheet; "Arrived safely?" prompt at ETA.
7. **Trusted contacts quick row** on Home: call/SMS/location link in one tap.

**Acceptance:** each feature is optional, labeled in Settings, works offline except sharing, and none blocks SOS.

---

### PHASE 7: Copilot v2 (grounded, bilingual, tool-using)

- Move `modelName`, `dailyCap`, `maxOutputTokens` to Firestore `app_config/ai` (cached) with safe defaults; add server-visible usage counter `ai_usage/{yyyyMMdd}` incremented by the client within rules limits (soft global guard) while keeping local cap.
- Tools (function declarations in `gemini_assistant.dart`): `hazards_now()` (returns the current `HazardSnapshot` as compact JSON with sources), `resilience_score()`, `waterlogging_near(radiusKm)`, `nearest_shelter()`, `nearest_safe_places(kind)`, `area_risk()`, `plan_route(destinationText)` (returns summary + opens route screen via action button).
- Answer format rules in the system prompt: first line safety instruction if danger; use only tool results and the KB for facts and numbers; cite as "Source: NAME (fetched HH:MM)"; Bangla in -> Bangla out; max 6 short lines; always include action buttons (Call 999, Open SOS, Open route). Keep the existing `_numbersGrounded` check; extend to forbid unseen numeric claims about rainfall/AQI.
- **Expand the KB** (`kOfflineKb` + `assets/kb/offline.json` + `kb/bn/*.md`, Bangla and English, each chunk with `sourceUrl` + `lastVerified`): flood/waterlogging (electrocution risk, don't walk in water near poles), cyclone signals and shelter steps, lightning (Bangladesh-specific), heat stroke first aid, AQI/mask guidance, earthquake, fire, drowning, snakebite, road accident, electric shock, harassment resources (109), child helpline (1098), scam steps (bKash/Nagad). **Every fact must come from an official/WHO/government page you actually fetch and cite; if you cannot verify, leave it out and list what is missing in the report.** Make `assistant_local.dart` load from the JSON asset (single source of truth), with Bangla keyword matching and a simple TF-IDF/BM25 scorer instead of a raw keyword count.
- Fix daily cap race, add cancel/retry UI, show "Offline answer from verified notes" badge, thumbs up/down stored locally for evaluation.
- Update scam checker prompt only if needed; keep it JSON-mode.

**Acceptance:** golden Q&A file `test/assistant_golden.json` (25+ Bangla/English/Banglish questions with expected key facts or refusals) passes for the offline path; LLM path unit-tested with a fake `ToolRunner`; no invented phone numbers.

---

### PHASE 8: Honest transit fallback (instead of fake "live Metro")

- Check whether a stable official machine-readable source exists for Dhaka Metro Rail (MRT Line-6) schedule/status. If none, ship `assets/transit/metro_line6.json` with **static published timetable/stations/fare notes**, each with `source` + `lastVerified`, labeled **Scheduled (static)**; never animate fake train positions.
- Transit card appears in Flood mode and when Traffic/flood risk is High: nearest metro/bus stop via Overpass (`railway=station`, `station=subway`, `highway=bus_stop`), walking route via ORS, and the static timetable. Add a "Report disruption" action (uses Road Blocked type).
- Keep this module behind flag `transit`.

**Acceptance:** all data labeled with provenance; zero fabricated realtime values.

---

### PHASE 9: Proof, evaluation and demo

- `ml/pipeline/seed_demo.py`: seed realistic Dhaka/Rajshahi/Khulna/Chattogram data (alerts, waterlogging with depths, votes, SOS) with fixed random seed; never run against production without `--confirm`.
- Real models or honest claims: either (a) train and ship `assets/ml/alert_type.json`, `alert_severity.json`, `gesture.tflite` using the existing `ml/text_classifier/train.py` and `ml/stealth_gesture/train.py` (leave-one-person-out evaluation, parity tests) or (b) remove every UI/doc claim of trained models and call them "rules". Report which path was taken. Put metrics in `docs/EVALUATION.md` (confusion matrix, false triggers per 24 h, ablation rules vs ML vs LLM).
- In-app "Impact" screen (Settings) showing counts only: alerts this week, confirmed %, average time-to-confirm, hazards active, no personal data.
- Optional Streamlit dashboard `ml/dashboard/app.py` reading a JSON export produced by a GitHub Action (no service account in the browser).
- Update `README.md`, `docs/AI_FEATURES.md`, `docs/PRIVACY.md`, `docs/SECURITY_CHECKLIST.md`, `docs/QA_CHECKLIST.md`, add `docs/COMPARISON_NAGARSHIELD.md` (feature matrix, honest provenance table).
- Add a side-by-side feature matrix and 6 screenshots to docs.

---

### PHASE 10: Release readiness (ask me before changing ids/signing)

- Prepare (do not apply without my "go"): new `applicationId`, release `signingConfig` via `key.properties` (gitignored), `minifyEnabled` + R8 rules for TFLite/ML Kit/Firebase, `versionName/Code`, adaptive icon, splash, Play Data-safety text draft (location, contacts, photos, diagnostics), foreground-service declaration text, background-location justification if any.
- Remove `android:taskAffinity=""` unless needed; verify `RECORD_AUDIO` is used only by the assistant mic and request it at use time with rationale.
- App Check: confirm Play Integrity is enrolled; document debug-token workflow.
- Delete stray logs from the repo (`android/hs_err_pid*.log`, `replay_pid*.log`, `skidl.log`, `skidl.erc`) and add them to `.gitignore`.
- Run `flutter build apk --release`; report APK size and any R8 issues.

---

## 4. CROSS-CUTTING SPECS

- **New flags/consents:** `hazardsV2`, `waterlogging`, `floodRouting`, `transit`, `safeTimer`, `fakeCall`, `evidence`, `topicPush`. Defaults: `hazardsV2`, `waterlogging`, `topicPush` ON after Phase tests pass; the rest OFF.
- **New Firestore additions:** `sos_shares/{token}`, `flood_cells/{geohash7}`, `app_config/ai`, `ai_usage/{day}`, alert fields `depth`; users.preferences `language`, `topics`, `resilienceWeights`, `stealthConfirmSeconds`. All covered by rules + tests + indexes.
- **Error contract:** every network call has a timeout (10-15 s), typed result (`ok | stale | unavailable`), and a visible degraded state; no silent catches.
- **Accessibility:** Bangla labels, TalkBack semantics, minimum 48 dp targets on SOS flows, severity = icon + text + color.
- **Performance:** cache hazard snapshot 10 min; viewport-limited Firestore queries; <= 2,000 polygons; avoid rebuilding all markers per snapshot.
- **Testing matrix:** unit (heat index, banding, weights, geometry, queue), rules (emulator), widget (Home scroll, SOS states, language switch), golden Q&A, manual `docs/QA_CHECKLIST.md` for offline, flag-off, permission denied, low battery, Bangla input, killed-app push.
- **Definition of done:** all flags on together with no regression; flags off = today's behavior; analyzer clean; tests green; docs complete; SOS honest and independent of AI.

## 5. MUST NOT DO

- No fake live data (WASA, Metro positions, drainage load, "nominal baseline").
- No "safe" labels; no crime-prediction accuracy claims.
- No API keys in code; no calling an LLM with PII or exact location.
- No auto-sent SMS/calls; no audio/camera upload; no face recognition.
- No Cloud Functions deploy or paid services.
- No rewriting working features for style only; no leftover TODOs, `print`, dead code, or failing tests.

## 6. START NOW

1. Inspect the repo; confirm Part C section 1 and 2 facts; list any that differ.
2. Print a plan with the file list per phase.
3. Execute Phase 0 fully, print the phase report, and wait for my "continue" (unless I say "run all phases").
