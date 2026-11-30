# Closed-app push (Spark)

Nearby SOS and high-severity alerts are fanout via GitHub Actions + FCM topics, not Cloud Functions.

## Topics

- `gh5_<geohash5>` — coarse location cell from the client (`TopicService`)
- `hazard_<division>` — division weather / GDACS style alerts

## Jobs

- `.github/workflows/dispatch.yml` → `ml/pipeline/dispatch.py` (every 5 minutes, may lag)
- existing hazard workflow → `ml/pipeline/hazard_push.py` (heavy rain, heat, AQI, lightning, cyclone, quake)

## Honesty

Delivery is best-effort. Cron delay can be 5–15+ minutes. Contacts following an SOS should use the SMS + `sos_shares` live link, not this topic push alone.

Secret: `FIREBASE_SA` only in GitHub Secrets.
