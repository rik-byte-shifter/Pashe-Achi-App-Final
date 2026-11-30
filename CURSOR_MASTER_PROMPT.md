# MASTER PROMPT — Pashe Achi: Full AI/ML Upgrade (for Cursor Agent)

Paste this whole file into Cursor (Agent mode), or save it in the repo root as `CURSOR_MASTER_PROMPT.md` and tell the agent: *"Read CURSOR_MASTER_PROMPT.md and execute it phase by phase."*

---

## 0. ROLE AND OPERATING RULES

You are a senior Flutter + Firebase + applied-ML engineer. You are upgrading an existing Flutter safety app, **Pashe Achi** (`pashe_achi_app_project`, Bangladesh), into a production-grade, AI-assisted community safety platform.

**Operating rules (follow strictly):**
1. Work **phase by phase** in the order below. Finish a phase completely (code + rules + indexes + tests + docs) before starting the next. After each phase, run `flutter analyze` and `flutter test` and fix everything you introduced. Then print a short phase report: files changed, new collections, new env/secrets, manual steps for me.
2. **Do not break existing behavior.** Preserve the current UI palette (`lib/core/app_colors.dart`), navigation (`HomeScreen` bottom nav: Home, Chat, Report/Feedback, Profile), and the existing collections/fields. Only add fields; never rename or remove existing ones. New fields must be optional with safe defaults so old documents still parse.
3. **Every AI/ML feature must degrade gracefully.** If the network, Cloud Function, model or API fails, the app must behave exactly as it does today (manual dropdown, manual severity, etc.). SOS must never depend on AI to send.
4. **Every AI feature sits behind a feature flag** (Firestore `app_config/feature_flags`, cached locally with `shared_preferences`) so I can switch it off without a release.
5. **No secrets in the client.** LLM/API keys live only in Cloud Functions via Firebase Secret Manager (`firebase functions:secrets:set`). Never commit keys. Add `.env.example` files with placeholders.
6. **Privacy first.** No raw location, name, phone or blood group is sent to an LLM unless strictly required; send coarse text/labels only. Do not use `gender`, `ageRange`, `occupationType` or any demographic field as a model feature for risk. No face recognition. No always-on audio recording or upload.
7. Prefer **simple, explainable methods first** (rules, statistics, geohash aggregation), and an LLM/TFLite only where it clearly adds value.
8. Use null-safe Dart (SDK `^3.7.0`), `super.key`, `const` where possible, `context.mounted` checks after every `await` before using `BuildContext`, `Color.withValues(alpha:)` instead of `withOpacity`, and a logger instead of `print`.
9. Write unit tests for all pure logic (scoring, geohash, dedupe, parsers) and Cloud Function tests with the Firebase emulator where feasible.
10. Ask me a question only if something is truly blocking; otherwise make a sensible decision, note it in the phase report, and continue.

---

## 1. CURRENT PROJECT FACTS (verified from the repo — do not re-derive, but do re-check files before editing)

**Stack:** Flutter (Dart `^3.7.0`), Provider (`AppStateService` as `ChangeNotifier`), Firebase Auth/Firestore/FCM, Google Sign-In, Cloudinary (unsigned preset `pashe_achi_preset`, `CloudinaryPublic`), `google_maps_flutter` + `flutter_map` (OSM) with `flutter_map_marker_cluster`, `geolocator`, `shake`, `flutter_local_notifications`, `audioplayers`, `flutter_contacts`, `url_launcher`, `image_picker`, `lottie`, `get`, `google_fonts`. No ML packages. No Cloud Functions. No tests beyond the default `widget_test.dart`.

**Folders:** `lib/models`, `lib/services`, `lib/views/{auth,chat,home,profile,splash}`, `lib/widgets`, `lib/config`, `lib/core`.

**Collections (see `firestore.rules`):** `users`, `users_public`, `user_presence`, `danger_alerts`, `sos_alerts`, `emergency_contacts`, `reports`, `user_notifications/{uid}/items`, `chat_threads/{id}/messages`.

**Key models:**
- `DangerAlert`: `userId, userName, title, description, location(GeoPoint), locationName, timestamp, alertType, severity(1-5), isActive, imageUrl?`. Alert types: `Robbery, Assault, Suspicious Activity, Harassment, Traffic Accident, Fire, Natural Disaster, Other`.
- `UserModel`: includes `lastKnownLocation`, `fcmToken`, `isOnline`, `preferences{locationSharingMode: off|sos_only|always, stealthShakeSosEnabled}`, plus demographics (do not use for ML).
- `ReportModel`: `category` in `Bug, General feedback, Suggestion, Problem, Other`; `status` in `pending|in_progress|resolved`.
- `ChatMessage`: `senderId, text, createdAt, isRead`.

**Known defects to fix in Phase 0 (all confirmed in code):**
1. `DangerAlertService.getNearbyAlerts`, `NotificationService.sendEmergencyAlert` and the nearby-users query in `UserService` use **range filters on a `GeoPoint`**. Firestore orders GeoPoints by latitude then longitude, so longitude is unbounded: results are a latitude band, not a 5 km box. Replace with geohash-based queries.
2. Notifications are only **client-queued Firestore docs** (`user_notifications`); no server-side FCM push. `_handleBackgroundMessage` does nothing. Closed-app delivery does not work.
3. `SosScreen` / `StealthSosService` post an alert and notify nearby users but **never notify the user's saved emergency contacts** (no SMS/call/FCM), even though contacts and an SMS template exist.
4. `firestore.rules`: `sos_alerts` and `user_presence` (which contains `lastKnownLocation`) are readable by every signed-in user; `user_notifications/{uid}/items` can be created by any signed-in user for any user (spam vector); `danger_alerts` update/delete only by owner means no one can resolve others' alerts (intended) but also no server can; rules need a server/admin path.
5. Google Maps API key is committed in `android/app/src/main/AndroidManifest.xml` and `google-services.json`/`firebase_options.dart` are in the repo; the Cloudinary preset is unsigned.
6. `HomeScreen` "Unsafe Areas" card is a `print` placeholder. Chat attach button and the other two `onPressed: () {}` in `chat_thread_screen.dart` are no-ops. Report-screen bell is a snackbar only.
7. `print` used in production paths (50+), `withOpacity` (20+), `use_build_context_synchronously` (15+), `throw e` instead of `rethrow`, unused packages (`lottie`/`animated_text_kit` partly), `StorageConfig` and `imgbb`/`free_storage` services partially dead, `get` package barely used.
8. Stealth SOS only runs while the Dart isolate/app is alive (the `shake` package) and has no Android foreground service.
9. `android:taskAffinity=""` and package id `com.example.*` are placeholders (flag in report, do not change the applicationId without asking).

---

## 2. TARGET ARCHITECTURE

```
Flutter app (client)
 ├─ lib/core/        feature_flags, logger, geo (geohash), result types
 ├─ lib/services/ai/ AiClient (callable functions), OnDeviceMl (ML Kit/TFLite), RiskService, RoutingService, AssistantService
 ├─ lib/models/      + risk_cell, ai_suggestion, trust_profile, route_option
 └─ lib/views/       + unsafe_areas_screen, safe_route_screen, assistant_screen, digest widgets
Firebase
 ├─ Firestore        existing + risk_cells, trust_profiles, app_config, ai_audit, alert_clusters, kb_chunks
 ├─ Cloud Functions (TypeScript, Node 20, 2nd gen), region asia-south1 (closest to Bangladesh; configurable)
 │    callable:  classifyAlert, moderateText, askAssistant, summarizeArea
 │    triggers:  onAlertCreated (validate, dedupe, trust, moderate image, geohash, push fan-out)
 │               onSosCreated (notify emergency contacts + nearby users via FCM)
 │               onMessageCreated (toxicity check, FCM push)
 │               onReportCreated (triage)
 │    scheduled: aggregateRiskCells (every 30 min), decayAndExpireAlerts (hourly), refreshTrustScores (daily)
 └─ Secrets      GEMINI_API_KEY (or Vertex AI via service account), ROUTING_BASE_URL
```

LLM provider: use **Gemini** (default model name stored in `app_config/ai` so it can change without redeploy; start with a fast, low-cost Flash-class model). Wrap it behind a single `llm.ts` module with: timeout (8 s), retries (1), JSON-schema-constrained output, safety settings, token/cost logging to `ai_audit`, and a per-user rate limit.

---

## 3. PHASES

### PHASE 0 — Foundation, bug fixes and hardening (do this fully before any AI)

**0.1 Tooling and structure**
- Create `lib/core/logger.dart` (wrap `logger` package; `kDebugMode` guard) and replace every `print` in `lib/` with it.
- Create `lib/core/feature_flags.dart`: `FeatureFlags` singleton reading `app_config/feature_flags` (fields: `aiAlertAssist, aiModeration, riskMap, safeRoute, smartStealth, voiceTrigger, smartNotifications, areaDigest, safetyAssistant, reportTriage`, all default `false`), cached in `shared_preferences`, refreshed on app start and every 6 h.
- Replace `withOpacity` with `withValues(alpha:)`; add `context.mounted` guards; `throw e` -> `rethrow`; add `key` params; remove unused imports and dead services (`imgbb_storage_service.dart`, `free_storage_service.dart`, `storage_config.dart`) only after confirming no references (`FreeStorageService` is used by `danger_alert_screen.dart`: re-point it to `CloudinaryStorageService`, then delete).
- Remove unused packages from `pubspec.yaml` after verifying (`get`, `animated_text_kit` if unused). Run `flutter pub get`.

**0.2 Geohash infrastructure**
- Add `lib/core/geo/geohash.dart` (encode, decode, neighbors, `coverRadius(lat,lng,km)` returning a list of precision-6/5 prefixes) with unit tests (known vectors, Dhaka/Rajshahi/Khulna coordinates, neighbor edge cases, antimeridian not needed).
- Add optional fields: `danger_alerts.geohash` (precision 9), `user_presence.geohash`, `sos_alerts.geohash`. Write them in `DangerAlertService.createDangerAlert`, `StealthSosService`, `SosScreen`, `UserService.updateUserLocation`/presence sync.
- Rewrite `getNearbyAlerts` to query `geohash` ranges (`orderBy('geohash').startAt/endAt` per covering cell, merge streams, then **exact Haversine filter** client-side). Rewrite nearby-user lookup the same way.
- Backfill: a one-off callable/admin script `functions/src/admin/backfillGeohash.ts` that adds `geohash` to existing docs.
- Add the required composite indexes to `firestore.indexes.json`.

**0.3 Cloud Functions bootstrap**
- Create `functions/` (TypeScript, ESLint, Jest, `firebase-functions` v2, `firebase-admin`). Update `firebase.json` (functions + emulators for auth, firestore, functions). Add `npm run build/test/lint` scripts and a GitHub Actions workflow `.github/workflows/ci.yml` that runs `flutter analyze`, `flutter test`, and the functions tests.
- Implement and deploy-ready **`onSosCreated`** and **`onAlertCreated` (fan-out part only for now)**: find nearby online users via geohash + Haversine (radius from `app_config/ai.alertRadiusKm`, default 5), send **FCM** (data + notification, Android channel `danger_alerts_channel`, high priority), and write the in-app `user_notifications` doc **from the server** (Admin SDK). Remove client-side fan-out (`NotificationService.sendEmergencyAlert`) behind a flag, keeping the client path as a fallback only if the function is unreachable.
- **SOS to emergency contacts:** in `onSosCreated`, read the sender's `emergency_contacts`; if a contact has a registered user (match by phone in `users_public.phoneHash`, add this hashed field), send FCM; always also provide the client with a one-tap **SMS/Call** path: after SOS send in `SosScreen`, show a sheet "Notify your emergency contacts" using `url_launcher` `sms:` with the user's template + a Google Maps link to the location, primary contact first. Same for stealth SOS: attempt a silent SMS composer only if allowed; otherwise queue a high-priority local notification offering one tap send. Do not claim SMS was sent unless confirmed.
- Fix `_handleBackgroundMessage`/`_firebaseMessagingBackgroundHandler` to show the local notification and play the alert channel sound; make notification taps deep-link to `MapScreen` focused on the alert (parse `alertId`, `lat`, `lng`).

**0.4 Firestore rules hardening** (update `firestore.rules`, add emulator tests under `functions/test/rules.test.ts`)
- `user_presence`: store only `geohash` at precision 6 (≈1.2 km) + `isOnline` + `lastSeen`; **remove exact `lastKnownLocation`** from the readable doc (keep exact location only in private `users`).
- `sos_alerts`: readable by owner, by the owner's emergency-contact users, and by Admin SDK; a nearby-user read is replaced by the function-sent notification payload (which contains only what is needed). Keep creation by owner.
- `user_notifications/{uid}/items`: **create only by Admin SDK** (deny client create), read/update(seen)/delete by owner.
- `danger_alerts`: client may set only allowed fields on create (validate `severity` 1–5, `alertType` in allowed list, `title` ≤ 120 chars, `description` ≤ 1000 chars, `isActive == true`, `userId == auth.uid`, `timestamp` within ±5 min of `request.time`); client **cannot** write server-owned fields (`ai`, `trust`, `status`, `clusterId`, `verified`, `moderation`). Owner may resolve (`isActive=false`) and edit text.
- Add `app_config` (read: signed-in; write: deny) , `risk_cells` (read: signed-in; write: deny), `trust_profiles` (read: owner only), `ai_audit` (deny all client access).
- Add App Check (Play Integrity) enforcement for Firestore/Functions; wire `firebase_app_check` in `main.dart` (debug provider in debug builds).

**0.5 Secrets and keys**
- Move the Google Maps key to `local.properties`/Gradle manifest placeholder (`${MAPS_API_KEY}`) so it is not hard-coded; add `.gitignore` entries; in the report tell me to **restrict the key** (Android package + SHA-1, Maps SDK only) and rotate the committed one.
- Cloudinary: switch alert/profile uploads to **signed uploads** via a callable `getCloudinarySignature` (secret in Secret Manager) with `folder`, `max_file_size`, and `allowed_formats` enforced; keep unsigned as a flagged fallback. Add client-side compression (`flutter_image_compress`, max 1280 px, JPEG q≈80) before upload.

**0.6 Finish the placeholders**
- Chat attach: implement image attach (pick -> compress -> signed upload -> message with `type:'image'`, `imageUrl`), update `ChatMessage` (`type`, `imageUrl` optional), rules and UI bubbles. Remove/disable the other no-op buttons or implement them sensibly (e.g. call button -> `tel:` only if the peer shared a number; otherwise hide).
- Report-screen bell -> opens a real in-app notifications list screen backed by `user_notifications` (mark seen, tap to navigate).
- "Unsafe Areas" card -> navigates to the new screen in Phase 5 (temporary: open `MapScreen` with min severity 3 filter).

**0.7 Tests/CI baseline**
- Unit tests: geohash, Haversine, filter logic from `MapScreen._filteredAlerts` (extract to a pure function), `DangerAlert`/`ReportModel` parsing with missing fields.
- Widget tests: login validation, SOS countdown/cancel (inject a fake clock/service), `DangerAlertScreen` form validation.

**Phase 0 acceptance:** nearby queries return only alerts within the chosen radius; a closed-app device receives an FCM push for a high-severity nearby alert; SOS notifies contacts via the sheet; analyzer is clean (no errors, no `avoid_print`); rules tests pass.

---

### PHASE 1 — AI infrastructure (server)

- `functions/src/ai/llm.ts`: `generateJson<T>({system, user, schema, maxTokens})` with schema validation (zod), timeout, one retry, redaction of phone numbers/emails/exact coordinates from prompts (`redact.ts`, unit tested), and logging of `{fn, latencyMs, inputTokens, outputTokens, ok}` to `ai_audit` (no raw user text stored unless `app_config/ai.logPrompts` is true).
- `functions/src/ai/rateLimit.ts`: per-uid sliding window using Firestore (e.g. 20 AI calls / 10 min, tighter for `askAssistant`).
- `app_config/ai` document: `{model, alertRadiusKm, dedupeRadiusM, dedupeWindowMin, minTrustToPush, logPrompts, languages:['bn','en']}`.
- Client: `lib/services/ai/ai_client.dart` wrapping `cloud_functions` (`FirebaseFunctions.instanceFor(region: ...)`), 6 s timeout, typed results, never throws into UI (returns `AiResult.failure`). Add package `cloud_functions`.
- All prompts live in `functions/src/ai/prompts/*.ts` as versioned constants with an `eval/` folder of 30+ labeled Bangla/English/mixed test inputs per task and a script `npm run eval` that prints accuracy. Add this as the regression check for prompt changes.

---

### PHASE 2 — Smart alert assist (text classification and severity suggestion)

**Server** `classifyAlert` (callable):
- Input: `{text, localeHint}` (title + description only; no PII).
- Output (schema-validated): `{alertType: one of the 8 types, severity: 1..5, confidence: 0..1, language: 'bn'|'en'|'mixed', summary: string<=140, isEmergencyNow: boolean, reasons: string[<=3]}`.
- Rubric in the prompt: 5 = immediate threat to life in progress; 4 = serious crime/accident/fire with injury risk; 3 = active hazard or harassment; 2 = suspicious/low-risk; 1 = informational. Must handle Bangla, Banglish (romanized), and English. Must return `Other` with low confidence when unsure. Never invent details not in the text.
- Also a deterministic **rule-based fallback** (`functions/src/ai/rulesClassifier.ts` + mirrored `lib/services/ai/rules_classifier.dart`) with keyword lists for Bangla/English (fire/আগুন, robbery/ডাকাতি/ছিনতাই, harassment/উত্যক্ত etc. — build lists carefully and unit test) used when the LLM is off/unavailable.

**Client** (`danger_alert_screen.dart`):
- After the user types the description (debounce 800 ms, min 15 chars), call `classifyAlert`. Show a non-blocking chip row: "Suggested: Assault · Severity 4 (87%) — Apply / Dismiss". Applying fills the dropdown/slider; the user can always change. Track `ai.accepted` (bool) and `ai.suggestedType/severity` stored in the alert doc under `ai` (server-owned fields are written by the trigger, so write acceptance via a callable or via `onAlertCreated` comparing the submitted values with the cached suggestion id).
- If `isEmergencyNow` is true, show a prominent banner: "This looks like an emergency. Use SOS" with a one-tap button to `SosScreen`.
- Bangla UI strings go through a small `lib/l10n` setup (ARB, `bn` + `en`); default to device locale.

**Acceptance:** on the eval set, type accuracy ≥ 85%, severity within ±1 for ≥ 85%; UI works with the flag off and when offline.

---

### PHASE 3 — Trust, spam and duplicate detection

**`onAlertCreated` trigger pipeline (idempotent, order matters):**
1. **Validate** (server re-check of schema/ranges, location sanity: inside Bangladesh bounding box ± margin unless `app_config` allows otherwise; timestamp sanity).
2. **Rate/abuse rules:** > N alerts per user per hour or > M per day -> `moderation.status='held'`.
3. **Duplicate/cluster detection:** query active alerts in the same geohash-7 neighborhood and within `dedupeWindowMin`; compute similarity = weighted sum of (Haversine closeness, same `alertType`, text-embedding cosine similarity using a Gemini embedding model, time proximity). If score ≥ threshold, attach `clusterId` (create `alert_clusters/{id}` with `count`, `reporterIds`, `maxSeverity`, `firstSeen`, `lastSeen`, `centroid`) and mark the new alert `isDuplicate:true` (still stored, shown merged on the map as "N reports"). **Do not suppress SOS-type alerts.**
4. **Trust score** (`trust_profiles/{uid}`): features = account age, prior alerts count, fraction later confirmed (confirmed = another independent user alert in the same cluster, or owner-resolved with "confirmed" outcome), fraction flagged/held, device/App Check status. Use a transparent logistic formula with documented weights in `trustScore.ts` (unit tested). Range 0–1. New users start at 0.5.
5. **Push gating:** only fan out push for severity ≥ 4 when `trust ≥ minTrustToPush` or when the alert's cluster has ≥ 2 independent reporters; otherwise show in-app only. Always push true SOS.
6. **Text moderation:** `moderateText` blocks/holds alerts containing doxxing (phone numbers, NID numbers, home addresses of named individuals), hate speech or sexual content; held alerts are invisible to others and the author is told why.
7. Write `danger_alerts/{id}.ai = {version, type, severity, confidence}`, `trust`, `moderation`, `clusterId`, `geohash`.

**Client:**
- Map and list show cluster badges ("3 reports"), a "Community-confirmed" label for clusters with ≥ 2 independent reporters, and "Unverified" for low-trust single reports (de-emphasized color/opacity, not hidden).
- Add "Confirm" / "Not accurate" / "Resolved" actions (rate-limited, one per user per alert; stored in subcollection `danger_alerts/{id}/votes/{uid}`); votes feed the trust score and auto-resolve stale alerts.
- Scheduled `decayAndExpireAlerts`: auto-set `isActive=false` for non-SOS alerts older than a type-specific TTL (e.g. Traffic Accident 3 h, Suspicious Activity 12 h, Fire 6 h; configurable), never delete (history feeds the risk map).

**Acceptance:** replaying 20 seeded near-identical alerts yields 1 cluster; burst spam from one user is held; unit tests for the scoring functions; no false hold of legitimate single high-severity alerts from trusted users (test cases included).

---

### PHASE 4 — Photo verification and image safety

- **On-device (client)** before upload: `google_mlkit_image_labeling` to produce top labels; compute a cheap plausibility signal vs `alertType` using a mapping table (e.g. Fire -> fire/smoke/flame, Traffic Accident -> car/vehicle/road/wreck, Natural Disaster -> flood/water/debris). This is advisory only: show "Photo doesn't seem to match" as a soft hint, never block.
- **Server** (in `onAlertCreated`): when `imageUrl` exists, run (a) safe-search/moderation (Google Cloud Vision SafeSearch or Gemini vision with a strict JSON schema) and (b) a short Gemini vision check "does this plausibly depict {alertType}? {yes/no/unclear} + one-line caption". Store `imageModeration = {adult, violence, medical, racy, plausible, caption}`. Graphic content -> `imageBlurred:true` (clients render blurred with "Tap to view"); explicit sexual content -> held.
- Strip EXIF GPS from uploaded images (Cloudinary transformation or client-side re-encode) so reporter location is not leaked.
- Auto-generated caption becomes an accessibility label (`semanticLabel`) in the alert card.
- Also moderate **profile photos** (`profilesFolder`) with the same safe-search call.

**Acceptance:** blurred rendering works; failures leave the alert visible with image un-moderated flagged as `imageModeration.status='pending'`.

---

### PHASE 5 — Risk map and "Unsafe Areas" (statistical first)

**Aggregation** (`aggregateRiskCells`, scheduled every 30 min):
- Source: `danger_alerts` (all, including inactive) from the last 180 days; exclude held/duplicate-suppressed; weight each by `severityWeight[sev]` (1,2,4,7,10), `trust` (0.5–1.0), and **time decay** `exp(-ageDays/halfLifeDays)` with `halfLifeDays=30` (configurable).
- Grid: geohash precision 6 (~1.2 km) for the city view and precision 7 (~150 m) for the street view. For each cell compute `score`, `count`, `typeBreakdown`, and an hour-of-week profile (168 bins) smoothed with a kernel so cells can show "riskier at night".
- Convert to a normalized `riskLevel` 0–4 using **robust percentiles per city** (not absolute), with a **minimum evidence rule**: cells with < 3 weighted reports are `unknown`, not `safe`. Add Bayesian smoothing toward the neighborhood mean to avoid single-report spikes.
- Write to `risk_cells/{geohash}`: `{score, level, count, types, hourProfile, updatedAt, precision}`.
- **Never** present "safe". The UI language is "No reports yet / Few reports / Moderate / High". Include a visible disclaimer: reflects community reports, not official crime data.

**Client:**
- New `lib/views/home/unsafe_areas_screen.dart` (wired to the Home card): map with a heat/choropleth layer (flutter_map polygons from geohash bounds, color from `AppColors` semantic palette; Google Maps `Polygon`s for the Google widget), a time-of-day slider (Now / Morning / Afternoon / Evening / Night) using `hourProfile`, a list of "Top areas near you" with counts and dominant types, and tap-through to the alerts of a cell.
- Proximity warning: when `locationSharingMode == 'always'` (respect the preference), entering a `high` cell can show a gentle local notification once per cell per 6 h ("Reports of snatching nearby — stay alert"). Opt-in toggle in Settings, default off.
- Add a legend and an "About this map" sheet explaining method and limits.

**Phase 5b (optional, flag `riskModelV2`)**: once ≥ 5,000 alerts exist, add an offline training notebook/script `ml/risk_model/` (Python: pandas, scikit-learn/LightGBM) that fits a Poisson/gradient-boosted model on (cell, hour-of-week, season, nearby counts) with strict time-based train/test split, calibration plot and a fairness note (no demographic features). Export predictions to `risk_cells.predicted*` via a scheduled job. Do not ship it unless it beats the statistical baseline on held-out data by a clear margin; document results in `ml/risk_model/README.md`.

**Acceptance:** unit tests for scoring/decay/normalization with fixed fixtures; empty regions show "No reports yet" rather than green; map renders ≤ 2,000 polygons smoothly (viewport-limit the query).

---

### PHASE 6 — Risk-aware safe routing

- `lib/services/ai/routing_service.dart`: fetch up to 3 alternative walking/driving routes from a routing backend (configurable base URL; default public OSRM demo for development only, with a warning comment; production should self-host OSRM/Valhalla or use a paid provider — note this in the report).
- Score each route: sample points every ~50 m, sum `risk_cells` scores along the path (precision-7 cell, falling back to precision-6), add small penalties for night hour-of-week profile and length; output `{distanceM, durationS, riskScore, riskLevel, topReasons}`.
- UI `safe_route_screen.dart`: pick destination (map tap / search via Nominatim with a proper User-Agent and caching, respecting its usage policy), show route options as colored polylines with a comparison card: "Safest: +4 min, 38% fewer reports". Choose route -> optional **Safe Walk** mode: periodic check-ins (user taps "I'm OK" every N minutes) and, on a missed check-in + no movement, auto-prompt a 15-second countdown to SOS (cancelable). All opt-in; location only shared with chosen emergency contacts via an FCM/Firestore `safe_walks/{id}` doc that auto-expires.
- Show an explicit note that routes are suggestions based on reports.

**Acceptance:** route scoring unit-tested with synthetic cells; with the flag off the entry point is hidden; Safe Walk can be canceled at any time and always ends/cleans its doc.

---

### PHASE 7 — Smarter stealth SOS (on-device ML) and reliability

**7.1 Reliability first**
- Add an Android **foreground service** for stealth SOS when enabled (`flutter_foreground_task` or `flutter_background_service`), with a persistent low-key notification, the `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_LOCATION`/`SPECIAL_USE` permissions declared and explained in-app, and a battery-optimization exemption prompt. Declare iOS limitations clearly in the UI (no background shake on iOS) and in docs.
- Replace the raw `shake` package threshold logic with direct `sensors_plus` accelerometer/gyro streaming at a modest rate (e.g. 50 Hz) in an isolate; keep the current triple-shake as the default trigger and as a fallback.
- Keep the 20 s cooldown, add a **5-second silent confirmation window** (vibration pattern + persistent notification "Sending SOS in 5 s — tap to cancel") to cut accidental sends, configurable in Settings; users who prefer instant send can disable it.

**7.2 Learned trigger (flag `smartStealth`)**
- Collect a small labeled dataset **with explicit consent and local-only by default**: a debug-only "Record gesture" tool in Settings that stores 2-second IMU windows (accel+gyro, 50 Hz, 6 channels) labeled `trigger_gesture` vs `walking/running/driving/pocket/drop/random_shake`. Provide `ml/stealth_gesture/` (Python, TensorFlow/Keras or scikit-learn) with: data loader, windowing, feature extraction (or a 1D-CNN), training script, evaluation (per-class precision/recall, false-trigger rate per hour on negative data), and **TFLite export with int8 quantization** (target < 100 KB, inference < 10 ms).
- Client: `OnDeviceMl` loads `assets/ml/stealth_gesture.tflite` via `tflite_flutter`; run inference on sliding windows; trigger only if (model prob ≥ threshold AND triple-shake heuristic) OR (model prob ≥ high threshold), then the confirmation window. Ship a conservative default threshold; expose "Sensitivity" (Low/Med/High) in Settings. Log only counts (not raw data) locally for debugging.
- Provide a **personalization** option: the user records 5 samples of their own trigger gesture; compute an embedding/feature template and use a similarity gate on top of the global model (all on-device).
- If the model asset is missing or fails to load, silently fall back to the heuristic.

**7.3 Fall/struggle detection (optional, flag `fallDetect`)**
- Simple, well-known approach first: free-fall + impact + inactivity heuristic; ask "Are you OK?" with a 20 s countdown (loud + vibrate); on no response, send SOS. Label this clearly as assistive, not a medical device.

**7.4 Voice keyword trigger (optional, flag `voiceTrigger`, default off, Android first)**
- On-device keyword spotting only (e.g. Vosk small Bangla/English model or a custom TFLite KWS); **no audio ever leaves the device or is stored**. Requires foreground service + mic permission with a clear consent screen. Keywords user-configurable (default: "help", "বাঁচাও"). Always go through the 5-second confirmation window. Document battery impact and add an auto-disable if battery < 15%.

**Acceptance:** on the recorded negative data the false-trigger rate is documented (target < 1 per 24 h of daily-activity data); SOS path works with models absent; foreground service starts/stops cleanly with the setting and on sign-out.

---

### PHASE 8 — Smart notifications and area digest

- **Relevance ranking** (server, in the fan-out of `onAlertCreated`): for each candidate recipient compute `relevance = f(distance, severity, recency, alertType affinity, cluster confirmation, user's home/work area if shared, quiet hours)`. Send push only above a threshold; lower-relevance items go in-app only. Cap pushes per user to N per hour (except SOS and severity 5). Store the decision reason in the notification doc (`why`) so the UI can show "Because: 600 m away, severity 4".
- **Notification preferences** (Settings): radius (1/3/5/10 km), min severity, quiet hours, types to mute; stored in `users.preferences`; read by the function.
- **Area digest** (`summarizeArea` callable + optional daily scheduled push, opt-in): LLM summarization of the last 24 h of active alerts within the user's radius (alert text only, no names), output a 3–5 line plain-language summary in the user's language with counts by type and "what to avoid right now". Cache per (geohash-5, hour) to cut cost. Show as a card at the top of `HomeContent` and in the notifications list. Must include "based on community reports" label and never state certainty.

**Acceptance:** unit tests for the relevance function; digest never includes personal names; with the flag off Home looks as before.

---

### PHASE 9 — Chat safety and assistive features

- `onMessageCreated` trigger: (a) FCM push to the other participant with sender name + text preview (respect a "hide previews" preference); (b) **toxicity/harassment/threat detection** through `moderateText` (LLM with a small fast prompt; cache; skip very short messages; run async so sending is never blocked). If flagged: mark `message.flagged=true`, show the recipient a soft banner ("This message may be harmful — Report / Block / Show"), and offer one-tap **Report** and **Block**.
- Implement **Block user** (`users_public/{uid}/blocked` or `blocks/{uid}/blocked/{peer}`) + rules so blocked users cannot create threads/messages; hide the block list in Settings with unblock.
- **Smart replies** (flag, client-side call to a lightweight callable `suggestReplies`): 3 short suggestions in the message language, only shown for the last incoming message when the user taps a "✨" button (not automatic) to limit cost and privacy exposure.
- **Translate message** long-press action (Bangla <-> English) via callable, cached per message.
- Chats started from an alert ("chat with the reporter") show a banner: "Don't share your address/OTP/money details" and a link to report abuse.

**Acceptance:** flagged messages are still delivered but visibly marked; blocking prevents new messages (rules test); no message text is stored in `ai_audit` unless `logPrompts` is on.

---

### PHASE 10 — Safety assistant (RAG chatbot)

- **Knowledge base** (`kb/` folder in repo, Markdown, versioned): verified Bangladesh emergency numbers and services (999 and the national women/children and other helplines — **verify each number and name against official government/agency sources and cite the source URL and "last verified" date in the file; do not write numbers from memory**), what to do in fire/flood/earthquake/road accident/harassment/theft, basic first aid, how to preserve evidence, how to report to police/RAB/helplines, app usage help. Provide both Bangla and English versions.
- Ingestion script `functions/scripts/ingestKb.ts`: chunk (300–500 tokens, 50 overlap), embed with a Gemini embedding model, write to `kb_chunks/{id}` with `{text, lang, source, embedding(vector)}`; use **Firestore vector search** (`findNearest`) with a vector index declared in `firestore.indexes.json`.
- `askAssistant` callable: embed query -> retrieve top-k (k=5) -> answer **only from retrieved context**, cite sources (chunk titles), reply in the user's language, short and actionable. System prompt rules: if life is at risk, first line is "Use SOS / call the emergency number now"; no legal/medical diagnosis; say "I don't know" when context is insufficient; refuse requests to help harm others or evade law enforcement; never ask for or store personal identifiers.
- Client `assistant_screen.dart`: chat-style UI reachable from Home (new card "Safety Assistant"), quick-action chips (Fire, Accident, Harassment, Lost phone, Flood), a persistent red "SOS" button, a "Call emergency" button (`tel:`), offline fallback showing the static KB offline cache (bundle a compact JSON of the most critical guidance in `assets/kb/offline.json`).
- Rate-limit + abuse guard + disclaimer in the first message.

**Acceptance:** golden Q&A tests in `functions/eval/assistant.jsonl` (20+ questions, expected key facts/refusals) run by `npm run eval`; answers always include a source; hallucinated numbers are caught by a post-check that any phone number in the answer must exist verbatim in retrieved chunks.

---

### PHASE 11 — Feedback/report triage

- `onReportCreated`: LLM tags `{category, sentiment, urgency, language, isBug, duplicateOf?, suggestedTitle}`, dedupes against open reports via embeddings, writes `ai` map; if it detects a safety emergency in feedback text, send the author an in-app hint to use SOS.
- Client Report screen: auto-suggest category as in Phase 2 (same UX pattern), show "similar existing report" before submit to reduce duplicates (upvote instead).
- Admin-side: add `scripts/admin/export_reports.ts` or a minimal admin web page (optional) listing reports sorted by urgency; allow status updates through the Admin SDK (client rules keep owner-only edits). Document how an admin account is flagged (custom claims) if you add a web admin.

---

### PHASE 12 — Polish, observability, privacy and release readiness

- **Consent & transparency:** first-run consent screen explaining AI features, what leaves the device (text of alerts/messages only, never exact location/identity), and per-feature toggles in Settings > "AI & Privacy". A "Delete my data" flow that also removes `trust_profiles`, votes, `user_notifications`, chat participation markers, Cloudinary assets (via signed delete callable) and `users*` docs (extend `UserService.deleteUserAccount`).
- **Observability:** Firebase Crashlytics + Performance Monitoring + Analytics events for each AI feature (`ai_suggestion_shown/accepted/dismissed`, `risk_map_opened`, `route_chosen`, `stealth_triggered/canceled`, `assistant_answer_rated`) with no PII; function error-rate alerts; a cost dashboard query over `ai_audit`.
- **Accessibility & i18n:** Bangla + English strings everywhere new, large tap targets for SOS flows, TalkBack labels, high-contrast severity colors that don't rely on color alone (add icons/text).
- **Performance:** viewport-bounded Firestore queries, pagination for lists, marker clustering retained, image caching (`cached_network_image`), avoid rebuilding all map markers on every snapshot.
- **Security review checklist** (produce `SECURITY_CHECKLIST.md` with pass/fail): rules tests, App Check, key restrictions, signed uploads, secret handling, least-privilege IAM, rate limits, abuse reporting.
- **Docs:** rewrite `README.md` (setup, env, emulators, deploy, feature flags, architecture diagram in Mermaid, AI features and limits), `docs/AI_FEATURES.md` (each feature: purpose, inputs, outputs, failure modes, how to evaluate), `docs/PRIVACY.md`, and update `PROJECT_AUDIT_LIST.md` to reflect what is fixed.
- **Release:** change `applicationId`/package from `com.example.*` only after asking me; set app version, signing config notes, ProGuard/R8 rules for TFLite/ML Kit, `minSdk` verified against ML Kit/TFLite requirements, run a release build (`flutter build apk --release`) and report size impact.

---

## 4. CROSS-CUTTING SPECIFICATIONS

**Firestore additions (summary):**
- `danger_alerts`: `+geohash, +ai{version,type,severity,confidence}, +trust, +moderation{status,reasons}, +clusterId, +isDuplicate, +imageModeration, +imageBlurred, +confirmCount, +denyCount, +outcome`.
- `alert_clusters/{id}`, `risk_cells/{geohash}`, `trust_profiles/{uid}`, `app_config/{feature_flags|ai}`, `ai_audit/{id}`, `kb_chunks/{id}`, `safe_walks/{id}`, `danger_alerts/{id}/votes/{uid}`, `blocks/{uid}/blocked/{peer}`.
- `users.preferences`: `+notifRadiusKm, +notifMinSeverity, +quietHours{start,end}, +mutedTypes[], +riskProximityWarnings, +stealthSensitivity, +stealthConfirmSeconds, +aiConsent{...per feature}`.
- All new rules covered by emulator tests; all new queries covered by indexes.

**Error handling contract for AI calls (client):** `AiResult<T>` = `success(T)` | `disabled` | `offline` | `rateLimited` | `failure(code)`. UI maps each to silent fallback (never a blocking dialog), except rate-limited which shows a gentle message.

**Cost control:** cache by hash of normalized text (24 h), skip LLM for inputs < 15 chars, use the rules classifier first for obvious cases (high-confidence keyword hit) and call the LLM only when ambiguous or to refine severity, cap tokens, batch where possible, set a daily global budget in `app_config/ai.dailyCallBudget` that flips AI features to fallback when exceeded.

**Testing matrix:** unit (Dart + TS), rules (emulator), widget tests for the new screens, golden eval sets for each LLM task (`npm run eval`), a manual QA script `docs/QA_CHECKLIST.md` covering offline mode, flag-off mode, permission denial, low battery, Bangla input, slow network, and SOS with AI fully disabled.

**Definition of done for the whole project:** all flags can be turned on together without regression; analyzer clean; tests green in CI; rules tests green; docs complete; the app still performs SOS, map, chat, contacts and reports exactly as before when every AI flag is off.

---

## 5. THINGS YOU MUST NOT DO

- Do not remove or rewrite working features just to refactor style.
- Do not call an LLM directly from the Flutter client or embed any API key.
- Do not label any location "safe"; do not claim crime prediction accuracy; do not use demographic fields in any model.
- Do not record, upload or store microphone audio or camera frames; no face recognition.
- Do not auto-send SMS or calls without the user's explicit setting/confirmation and OS permission flow.
- Do not hard-code emergency phone numbers from memory; load them from the verified KB/config with source and "last verified" metadata.
- Do not change the Firebase project, applicationId or bundle id without asking.
- Do not leave `print`, TODO placeholders, dead code, commented-out blocks or failing tests behind.

---

## 6. START NOW

1. Inspect the repo and confirm the facts in section 1 (list any that differ).
2. Produce a short plan with the file list per phase.
3. Execute **Phase 0** completely, then output the phase report and wait for my "continue" before Phase 1 — unless I said "run all phases", in which case proceed through all phases, producing a report after each.
