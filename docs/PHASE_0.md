# Phase 0 — foundation

Nearby alerts and nearby users are queried by geohash prefix, then filtered with Haversine. Exact coordinates stay on the private `users` document. `user_presence` stores a precision-6 geohash, online state, and timestamps.

Nearby notifications are written by the phone. `serverPushFanout` stays false because Cloud Functions require the paid Blaze plan, and this project stays on Spark.

SOS does not send SMS by itself. After a manual SOS the app opens a sheet. After stealth SOS it posts a notification. Both open the SMS or dialer only when the user taps.

## Deploy order

This project stays on the free Spark plan. Do not upgrade to Blaze.

1. `flutter pub get`
2. Put `MAPS_API_KEY` in `android/local.properties` (already gitignored). Restrict the key to package `com.example.pashe_achi_app_project`, the debug SHA-1, and the Maps SDK for Android.
3. `firebase deploy --only firestore:indexes`
4. `firebase deploy --only firestore:rules`

Cloud Functions, Secret Manager, and `serverPushFanout` are not used. The phone writes nearby notifications, and image uploads use the unsigned Cloudinary preset. Leave `serverPushFanout` false. Older alerts were given a `geohash` directly, so the `backfillGeohash` function does not need to run.

## Left unchanged on purpose

- `applicationId` is still `com.example.pashe_achi_app_project`.
- `android:taskAffinity=""` is still empty.
- App Check is initialized (Play Integrity in release, debug provider in debug). Enforcement in the Firebase console is still off so existing installs keep working until debug tokens are registered.
- Emergency phone numbers are not hard-coded. The SMS text is the user's saved template, or the same default sentence the contacts screen already used, plus a maps link.

## Rules tests

`npm test` checks the rules file text. Full emulator tests are the next step once the Firestore emulator is running: `npm run test:rules` after a rules-unit-testing suite is pointed at it. The static checks cover the denials added in this phase.
