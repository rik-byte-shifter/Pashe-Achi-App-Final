# AI features

Every helper is off until the person opts in under Settings → AI & privacy, or `app_config/feature_flags` is set. The app stays on the free Spark plan, so there is no Cloud Function and no model API key in the app.

| Feature | What it uses | If it fails |
|---|---|---|
| Alert suggestions | On-device keyword lists for Bangla and English | The form stays manual |
| Report areas | Counts of community alerts on a geohash grid | The home card opens the severity map |
| Route suggestions | Public OSRM demo plus report scores | The screen says routing is unavailable |
| Area digest | Counts only, no names | The home card is hidden |
| Safety chatbot (Ask help) | Verified notes on device; optional Gemini tools; Groq/OpenRouter fallback via `--dart-define` | Offline KB answer; crisis mode always offers SOS / 999 |
| Chat warning | A banner on chats opened from an alert, plus Block | Chat still sends |
| Feedback suggestion | Keyword category | The form stays manual |
| Stealth confirm | A 5 second wait only after opt-in | Shake SOS sends as before |
| Voice keyword | Not installed | It cannot trigger SOS |

SOS never waits on a suggestion. Locations are not called safe. Gender, age, and occupation are not used in scores.

Emergency numbers in the safety notes were copied on 2026-10-31 from:

- 999 and 102: https://www.bangladesh.gov.bd/site/page/aaebba14-f52a-4a3d-98fd-a3f8b911d3d9
- 999 service: https://www.999.gov.bd/
- 109: https://mowca.gov.bd/site/notices/30af8ff3-6323-4e67-a0ab-cc7b433b66e0/Publicity-of-National-Toll-Free-Number-109
- 1098: https://www.police.gov.bd/en/hot_line_number
