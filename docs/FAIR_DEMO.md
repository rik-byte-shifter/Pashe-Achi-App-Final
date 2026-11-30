# Pashe Achi — project fair demo guide

## What is live vs on-device

| Feature | What judges see | Source |
|---|---|---|
| Danger map user marker | Moves with GPS | Device GPS + Google Maps SDK |
| Community alerts | Live Firestore posts **plus** labeled GPS-relative Sample markers | Firebase + FairDemo proxy catalog |
| Feedback reports | Live reports plus labeled Sample cards | Firebase + FairDemo proxy catalog |
| Risk / unsafe areas | Labeled synthetic `risk_cells` around you when FairDemo is on | Client proxy (not unlabeled) |
| Safe route polylines | Real ORS alternatives that can avoid Sample waterlogging hazards | OpenRouteService + proxy hazards |
| Check-in walk | Live walker marker + remaining path + ETA | GPS + ORS geometry |
| Live location share | Moving marker + trail on a second phone | Firestore `live_shares` (needs 2nd device) |
| Chat / circle empty states | Labeled Sample peer when you have no real contacts | Client-only FairDemo pad |
| Ask help chatbot | Gemini answers + tools grounded in Sample alerts/risk; Groq/OpenRouter backup | Firebase AI + proxy data |
| Nearest help | Police/hospital/etc.; labeled BD facilities if OSM empty | Overpass / Nominatim / FairDemo fallback |
| Hazards tile | Rain/heat/AQI/flood/quake/GDACS + Sample community risk | OpenWeather, USGS, GDACS + proxy cells |
| Photos | Alert/profile/chat images | Cloudinary |
| SOS | Saves alert, circle notify, share link, contact SMS sheet | Firestore + OS share; does **not** call police |
| Fake call / siren / calculator | Local tools | On-device only |
| Scream detect | Off unless YAMNet model installed | Honest empty state |

## Suggested booth path (5–7 minutes)

1. Sign in → open **Map** → show moving location marker.
2. Open an alert → **Route** → ORS alternatives on the map → **Start check-in walk** → live progress chip.
3. **Women safety** → **Live location** on phone A; open the live map on phone B.
4. **Ask help** → “Nearest hospital”, “Am I safe here?”, paste a scam SMS.
5. **SOS** → show honest copy, share link, notify contacts sheet → call out that 999 is separate.
6. **Hazards** → live Open-Meteo / USGS cards.

## Fair run command (solo booth)

`FAIR_DEMO=true` unlocks booth features **and** merges labeled Sample proxy data (alerts, reports, risk cells, notifications, chat/circle pads) around your GPS so the app looks fully populated without other volunteers.

```powershell
flutter pub get
flutter run --dart-define=FAIR_DEMO=true --dart-define=ORS_KEY=YOUR_ORS --dart-define=GROQ_API_KEY=YOUR_GROQ --dart-define=OPENROUTER_API_KEY=YOUR_OR
```

Put `MAPS_API_KEY=...` in `android/local.properties` (do not commit). Optional: `--dart-define=OPENWEATHER_API_KEY=...` (embedded default exists).

## Manual setup (you must do these)

1. Google Cloud: enable **Maps SDK for Android**; restrict to `com.example.pashe_achi_app_project` + debug SHA-1; set `MAPS_API_KEY` in `android/local.properties`.
2. Free [OpenRouteService](https://openrouteservice.org/) token → `ORS_KEY`.
3. Firebase Console: Email/password + Google Sign-In; add debug SHA-1/256; confirm Firebase AI / Gemini is available for `pashe-achi-app-project`.
4. Optional chatbot backup: free Groq and/or OpenRouter keys.
5. Cloudinary: confirm unsigned preset `pashe_achi_preset` for cloud `dt0khtgmj`.
6. Deploy updated Firestore rules if you changed them: `firebase deploy --only firestore:rules`.
7. Two Android phones with location + notifications allowed; keep the app in the foreground for live share.
8. Optional remote flags without rebuild: Firestore `app_config/feature_flags` with `womenSafety`, `safeRoute`, `safetyAssistant`, `riskMap`, `safeTimer`, `fakeCall`, `evidence`, `areaDigest` = true.

## Do not claim

- That SOS contacts the police or random nearby strangers.
- Closed-app stranger push without verified GitHub Actions + `FIREBASE_SA`.
- That unlabeled sample alerts are live community posts (samples show a Sample badge).
