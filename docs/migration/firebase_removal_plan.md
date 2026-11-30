# Firebase Removal Plan

> Execute **only after** Phases 1–8 pass all acceptance tests. Keep a historical Git tag (`firebase-v1.0.0`) before deleting active Firebase wiring.

## 1. Pubspec Cleanup (`pubspec.yaml`)
Remove:
- `firebase_core`
- `firebase_auth`
- `cloud_firestore`
- `firebase_messaging`
- `cloud_functions`
- `firebase_app_check`
- `firebase_ai`

Retain:
- `google_sign_in` (for obtaining Google ID tokens sent to FastAPI `POST /api/v1/auth/google`).

## 2. Dart Code Removal & Refactoring (`lib/`)
1. Delete `lib/firebase_options.dart`.
2. Update `lib/main.dart`:
   - Remove `Firebase.initializeApp`, `_activateAppCheck()`, and `FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler)`.
   - Initialize `ApiClient`, Drift local DB, `AuthRepository`, and `PushDeliveryProvider` (UnifiedPush + WorkManager + WebSocket).
3. Remove all `package:firebase_*` and `package:cloud_*` imports across the 45 Dart files listed in `firebase_dependency_inventory.md`.
4. Replace `GeoPoint` and `Timestamp` in models (`danger_alert.dart`, `user_model.dart`, `chat_message.dart`, `chat_thread.dart`, `emergency_contact.dart`, `report_model.dart`) with plain Dart `double lat/lng` and `DateTime` (UTC).

## 3. Native Android & iOS Cleanup
1. **Android**:
   - Remove `id("com.google.gms.google-services")` from `android/app/build.gradle.kts`.
   - Delete `android/app/google-services.json`.
   - Verify `MainActivity.kt` keeps `pashe/privacy` (`FLAG_SECURE`) untouched.
2. **iOS**:
   - Delete `ios/Runner/GoogleService-Info.plist`.
   - Run `flutter pub get` (and `pod install` on macOS) to regenerate `ios/Runner/GeneratedPluginRegistrant.m`.

## 4. Web Live Share (`web_share/index.html`)
- Remove Firebase JS SDK `10.14.1` imports (`firebase-app.js`, `firebase-firestore.js`).
- Replace `onSnapshot(doc(db, 'sos_shares', token))` with FastAPI `GET /api/v1/public/sos-share/{token}` + authenticated/token-scoped WebSocket subscription.

## 5. Backend, CI/CD & Config Cleanup
1. Archive `functions/`, `firebase.json`, `.firebaserc`, `firestore.rules`, `firestore.indexes.json` outside the active build.
2. Retire/replace `.github/workflows/brain.yml`, `checkin.yml`, `dispatch.yml`, `hazard.yml` and remove `FIREBASE_SA` secret dependency.
3. Update `.github/workflows/ci.yml` to run Flutter + FastAPI (`pytest`) + React dashboard checks.

## 6. Final Verification Gate
1. `rg -n "firebase|firestore|FirebaseAuth|FirebaseMessaging|FirebaseAI|FirebaseAppCheck" lib/ android/ ios/ web_share/ pubspec.yaml` returns **0 active references**.
2. `flutter pub get`
3. `flutter analyze`
4. `flutter test`
5. `flutter build apk --debug` (and release verification) succeeds without Google Services plugins.
6. End-to-end smoke test: register/login, manual & stealth SOS, offline queue flush, live tracking, chat, nearby alerts, AI assistant, and all 5 on-device TFLite classifiers.
