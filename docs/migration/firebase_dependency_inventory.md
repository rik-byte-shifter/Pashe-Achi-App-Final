# Firebase Dependency Inventory

> Read-only audit of `pashe_achi_app_project` (`v1.0.0+1`) prior to migrating from Firebase to FastAPI + Supabase Managed PostgreSQL (PostGIS).

## 1. Pubspec Packages (`pubspec.yaml`)

| Package | Version | Role | Replacement in Pashe Achi 2.0 |
|---|---|---|---|
| `firebase_core` | `^3.12.1` | SDK initialization (`Firebase.initializeApp`) | Removed completely |
| `firebase_auth` | `^5.5.1` | Email/password, Google credential exchange, password reset, `currentUser` | FastAPI JWT + Argon2id + Google ID token verification |
| `cloud_firestore` | `^5.6.5` | Primary remote DB, `GeoPoint`, `Timestamp`, `.snapshots()` streams | FastAPI REST + WebSockets + PostgreSQL/PostGIS + Drift/SQLite |
| `firebase_messaging` | `^15.1.6` | FCM tokens, topic subscriptions (`gh5_*`, `hazard_*`, `general_alerts`), background handler | `PushDeliveryProvider` (UnifiedPush + foreground WebSockets + WorkManager sync) |
| `cloud_functions` | `^5.3.4` | `FirebaseFunctions.instanceFor(region: 'asia-south1')` callables (`classifyAlert`, `getCloudinarySignature`) | FastAPI REST endpoints (`/api/v1/...`) |
| `firebase_app_check` | `^0.3.2+4` | Play Integrity / App Attest / Debug attestation | FastAPI rate limiting, JWT auth, device registration, TLS |
| `firebase_ai` | `^2.3.0` | `FirebaseAI.googleAI().generativeModel(...)` for Gemini 2.0/2.5 Flash & tool calling | Backend `POST /api/v1/assistant/chat` calling Gemini/Groq/OpenRouter with server-side keys |

*Retained non-Firebase packages*: `google_sign_in` (used to obtain Google ID token for FastAPI `/auth/google`), `tflite_flutter`, `google_mlkit_image_labeling`, `flutter_secure_storage`, `encrypt`, `crypto`, `flutter_map`, `google_maps_flutter`, `geolocator`, `sensors_plus`, `shake`, `record`, `provider`.

---

## 2. Dart Source Files Using Firebase (`lib/`)

| File | Firebase APIs Used |
|---|---|
| `lib/firebase_options.dart` | `DefaultFirebaseOptions` (`firebase_core`) |
| `lib/main.dart` | `Firebase.initializeApp`, `FirebaseAppCheck.instance.activate`, `FirebaseMessaging.onBackgroundMessage` |
| `lib/core/auth_errors.dart` | `FirebaseAuthException` error mapping |
| `lib/core/feature_flags.dart` | `FirebaseFirestore` (`app_config/feature_flags`) |
| `lib/models/chat_message.dart` | `Timestamp` (`cloud_firestore`) |
| `lib/models/chat_thread.dart` | `DocumentSnapshot`, `Timestamp` (`cloud_firestore`) |
| `lib/models/danger_alert.dart` | `DocumentSnapshot`, `GeoPoint`, `Timestamp` (`cloud_firestore`) |
| `lib/models/emergency_contact.dart` | `DocumentSnapshot`, `Timestamp` (`cloud_firestore`) |
| `lib/models/report_model.dart` | `DocumentSnapshot`, `Timestamp` (`cloud_firestore`) |
| `lib/models/user_model.dart` | `DocumentSnapshot`, `GeoPoint`, `Timestamp` (`cloud_firestore`) |
| `lib/services/app_state_service.dart` | `firebase_auth` (`User` state) |
| `lib/services/auth_service.dart` | `FirebaseAuth` (signIn, signUp, Google credential, reset password, signOut, updatePassword) |
| `lib/services/chat_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`chat_threads`, `messages`, `users_public`, `blocks`) |
| `lib/services/cloudinary_storage_service.dart` | `FirebaseAuth`, `FirebaseFunctions` (`getCloudinarySignature`) |
| `lib/services/danger_alert_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`danger_alerts`, `private/owner`, `votes`, `alert_reports`, `users`) |
| `lib/services/emergency_contact_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`emergency_contacts`) |
| `lib/services/notification_service.dart` | `FirebaseAuth`, `FirebaseFirestore`, `FirebaseMessaging` (tokens, topics, foreground/background handlers, `user_notifications`) |
| `lib/services/report_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`reports`, `users`) |
| `lib/services/sos_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`sos_alerts`, `sos_shares`, `users`) |
| `lib/services/stealth_sos_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`users`) |
| `lib/services/synthetic_data_service.dart` | `GeoPoint` (`cloud_firestore`) |
| `lib/services/topic_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`users.preferences.topics`) + FCM topic subscriptions |
| `lib/services/user_service.dart` | `FirebaseAuth`, `FirebaseFirestore`, `FirebaseMessaging` (`users`, `users_public`, `user_presence`, `fcmToken`) |
| `lib/services/ai/ai_client.dart` | `FirebaseFunctions` (`classifyAlert` callable) |
| `lib/services/ai/gemini_assistant.dart` | `FirebaseAI` (`gemini-2.0-flash` + `FunctionDeclaration` tools) |
| `lib/services/ai/gemini_tools.dart` | `FirebaseAI` (`describePhoto`, `checkScam`) |
| `lib/services/ai/risk_service.dart` | `FirebaseFirestore` (`risk_cells`, `flood_cells`) |
| `lib/services/routing/route_planner.dart` | `FirebaseFirestore` (`danger_alerts` for hazard polygons) |
| `lib/services/women/circle_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`users/{uid}/invites`, `circle_links`) |
| `lib/services/women/live_share_service.dart` | `FirebaseAuth`, `FirebaseFirestore` (`live_shares`) |
| `lib/views/auth/forgot_password_screen.dart` | `FirebaseAuth` |
| `lib/views/auth/login_screen.dart` | `FirebaseAuth` |
| `lib/views/auth/signup_screen.dart` | `FirebaseAuth` |
| `lib/views/chat/chat_thread_screen.dart` | `FirebaseFirestore` |
| `lib/views/home/danger_alert_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` |
| `lib/views/home/notifications_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` |
| `lib/views/home/notify_contacts_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` |
| `lib/views/home/sos_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` |
| `lib/views/profile/impact_screen.dart` | `FirebaseFirestore` |
| `lib/views/profile/profile_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` |
| `lib/views/profile/update_profile_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` |
| `lib/views/women/checkin_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` (`checkins`) |
| `lib/views/women/circle_screen.dart` | `FirebaseAuth` |
| `lib/views/women/live_share_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` |
| `lib/views/women/ride_checkin_screen.dart` | `FirebaseAuth` |
| `lib/views/women/support_screen.dart` | `FirebaseAuth`, `FirebaseFirestore` (`emergency_contacts`) |
| `lib/widgets/google_map_widget.dart` | `FirebaseAuth`, `FirebaseFirestore` (`users`, `users_public`) |
| `lib/widgets/osm_map_widget.dart` | `FirebaseAuth`, `FirebaseFirestore` (`users`, `users_public`) |

---

## 3. Native, Web, CI/CD, and Backend Firebase References

- **Android**:
  - `android/app/build.gradle.kts`: `id("com.google.gms.google-services")`
  - `android/app/google-services.json`
- **iOS**:
  - `ios/Runner/GoogleService-Info.plist`
  - `ios/Runner/GeneratedPluginRegistrant.m` (regenerated by `flutter pub get`)
- **Firebase Config & Cloud Functions**:
  - `firebase.json`, `.firebaserc`, `firestore.rules`, `firestore.indexes.json`
  - `functions/` (`firebase-admin`, `firebase-functions`)
- **Web Live Share**:
  - `web_share/index.html` (Firebase JS SDK `10.14.1` reading `sos_shares/{token}`)
- **GitHub Actions & Python Pipelines**:
  - `.github/workflows/brain.yml` → `ml/pipeline/brain.py` (`FIREBASE_SA` + `firebase-admin`)
  - `.github/workflows/checkin.yml` → `ml/pipeline/checkin_watch.py` (`FIREBASE_SA` + `firebase-admin`)
  - `.github/workflows/dispatch.yml` → `ml/pipeline/dispatch.py` (`FIREBASE_SA` + `firebase-admin`)
  - `.github/workflows/hazard.yml` → `ml/pipeline/hazard_push.py` (`FIREBASE_SA` + `firebase-admin`)
