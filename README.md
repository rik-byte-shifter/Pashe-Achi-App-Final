# Pashe Achi

Community safety app for Android. Firebase Auth and Firestore on the free Spark plan, with live maps, safe routes, hazards, and a Gemini safety assistant.

## Fair demo run (recommended)

```powershell
flutter pub get
flutter run --dart-define=FAIR_DEMO=true --dart-define=ORS_KEY=YOUR_ORS --dart-define=GROQ_API_KEY=YOUR_GROQ --dart-define=OPENROUTER_API_KEY=YOUR_OR
```

`FAIR_DEMO=true` unlocks Women safety, Route suggestions, Ask help (cloud), risk map, safe timer, fake call, and evidence vault — and merges labeled **Sample** proxy alerts, reports, risk cells, and social pads around your GPS so a solo booth looks fully populated.

Put `MAPS_API_KEY` in `android/local.properties`. Do not commit that file.

Full booth checklist, talking points, and what is live vs on-device: [`docs/FAIR_DEMO.md`](docs/FAIR_DEMO.md).

## Normal run

```powershell
flutter pub get
flutter run
```

## Keys and free APIs

| Need | How |
|---|---|
| Google Maps (danger map) | `MAPS_API_KEY` in `android/local.properties` |
| OpenRouteService (routes / ride) | `--dart-define=ORS_KEY=...` (free tier) |
| Gemini chatbot | Firebase AI — no client Gemini key |
| Chatbot backup | `--dart-define=GROQ_API_KEY=...` and/or `OPENROUTER_API_KEY=...` |
| Places / tiles | Overpass + Nominatim + OSM (no key) |
| Hazards | OpenWeather (`OPENWEATHER_API_KEY`), USGS, GDACS |
| Images | Cloudinary unsigned preset `pashe_achi_preset` |

Proxy samples are on whenever `FAIR_DEMO=true` (or `USE_SEED_ALERTS=true`). They are labeled **Sample** and are not presented as live community posts.

## AI helpers

**Ask help** works offline with verified notes. Cloud replies (Gemini tools, optional Groq/OpenRouter) need `FAIR_DEMO=true`, or Settings → AI & privacy → Safety notes, or Firestore `safetyAssistant`. See `docs/AI_FEATURES.md` and `docs/PRIVACY.md`.

Gemini uses Firebase AI and does not need a client API key in the app.

## Honest SOS story

SOS saves an in-app alert, notifies your **safety circle** when Firestore allows it, opens a **share link**, and helps you message **contacts**. It does **not** call police or claim reliable stranger push on Spark. Call 999 for emergency services.

Cloud Functions in `functions/` are source only. Deploying them needs the paid Blaze plan, which this project does not use.

Scheduled jobs in `.github/workflows` need a Firebase service-account JSON stored only as the GitHub secret `FIREBASE_SA`.
