# Pashe Achi — Free AI / ML / LLM Upgrade Guide

Everything here uses **free tiers only** (Firebase Spark plan, no credit card). Every step lists the exact files, packages, code and a way to check it worked. You can paste a single step into Cursor ("Implement Step 6 of this guide exactly, then run `flutter analyze`").

---

## 0. What I found in your latest repo (honest audit)

I read `REPOMIX_1.md` (29,561 lines). The project is much cleaner than before (geohash queries, hardened rules, consent screen, tests). But for a project submission, **nothing in it is machine learning yet**, and several "AI" pieces are stubs:

| # | Finding | Where |
|---|---|---|
| 1 | All "AI" is keyword rules. No model is trained or loaded; `pubspec.yaml` has no ML/LLM packages. | `lib/services/ai/*` |
| 2 | **Safe-route screen is a stub:** hard-coded Dhaka coordinates, no destination search, and `cellScoreAt` returns `1` for every cell, so risk is never actually used. | `safe_route_screen.dart` |
| 3 | It calls `router.project-osrm.org/route/v1/foot`. The public OSRM demo server is reported to ignore the profile and return **car** routes; use the FOSSGIS `routed-foot` endpoint or OpenRouteService. | `safe_route_screen.dart` |
| 4 | The "assistant" is a keyword lookup (`answerFromKb`), not an LLM. | `assistant_local.dart` |
| 5 | Home digest is always called with an empty map: `areaDigest(countsByType: const {}, hours: 24)`. | `home_screen.dart` |
| 6 | Written but **never called** from any screen/service (only tests): `photoLooksPlausible`, `moderateText`, `notificationRelevance`, `shouldPush`, `clusterSimilarity`, `tokenJaccard`, `nextFallPhase`. | `lib/services/ai/*` |
| 7 | Trust score / clusters / votes: rules forbid clients from writing `trust`, `clusterId`, etc., and no server runs, so the risk map uses a constant `trust: 0.5`. | `unsafe_areas_screen.dart`, `firestore.rules` |
| 8 | `UnsafeAreasScreen` streams **all** alerts (`getAlerts(includeResolved: true)`) — costly on the free Firestore read quota. | `unsafe_areas_screen.dart` |
| 9 | Stealth SOS is still plain triple-shake; `ml/stealth_gesture/` contains only a README. | `stealth_sos_service.dart` |
| 10 | `functions/` is source-only (needs Blaze); `cloud_functions` is a dependency but `AiClient` calls an undeployed function. | `ai_client.dart` |

The plan below replaces the stubs with real systems, all free.

---

## 1. The free stack (and its limits)

| Need | Free tool | Limits to design around |
|---|---|---|
| Auth, DB, push | Firebase **Spark**: Auth, Firestore, FCM | Firestore ≈ 50K reads / 20K writes per day; no Cloud Functions |
| **Chatbot / LLM** | **Firebase AI Logic** with the Gemini Developer API *free tier* (works on Spark; no key in your app) | Small per-**project** rate limits (shared by all your users), model names change, free-tier prompts may be used by Google to improve products → **never send PII**. Check *AI Studio → Rate limits* for current numbers |
| Training ML | **Google Colab** (free GPU), scikit-learn, TensorFlow/Keras | Sessions time out; save to Drive |
| On-device ML | **TFLite** (`tflite_flutter`), **ML Kit** (image labeling) | Model size matters |
| Free "backend" | **GitHub Actions** cron + Python + Firebase Admin SDK (replaces Cloud Functions) | Min every 5 min; public repos free, private 2,000 min/month; scheduled jobs pause after 60 days of repo inactivity |
| Routing | **OpenRouteService** free key | 2,000 directions/day, 40/min; supports `avoid_polygons`, up to 3 alternative routes |
| Geocoding | Nominatim (OSM) | 1 request/second, identifying User-Agent, **no autocomplete** |
| Places (police, hospital…) | Overpass API (OSM) | Fair use (~10K queries/day) |
| Weather / flood | Open-Meteo (no key, non-commercial) | Fair use |
| Earthquakes | USGS GeoJSON feed | Free |
| Voice | `speech_to_text` (`bn_BD`), `flutter_tts` | Needs Google speech services on device |
| Optional proxy | Cloudflare Workers free | 100K requests/day |
| Keyword spotting data | Edge Impulse free developer plan | Optional |

**Golden rule:** because the free LLM quota is shared by all users, use a **3-tier cascade**: rules (free, instant) → your own trained model (free, on-device) → Gemini only when the first two are unsure. That is also a nice story for your report.

---

## 2. Every idea worth considering (pick by ★)

Effort: S = a day, M = 2–4 days, L = a week+. ★ = recommended for the submission.

### A. AI assistant and language
| # | Idea | Tech | Effort |
|---|---|---|---|
| 1 ★ | Bangla / Banglish safety chatbot grounded in verified notes, with **tool calls** ("nearest police station", "how risky is my area") and one-tap action buttons | Gemini (Firebase AI Logic), RAG-by-context, function calling | M |
| 2 ★ | Voice in / voice out in Bangla (people in danger can't type) | `speech_to_text`, `flutter_tts` | S |
| 3 ★ | **Scam checker**: paste a bKash/Nagad/OTP/fake-job SMS, get verdict + advice | Gemini JSON mode | S |
| 4 ★ | 3-tier emergency intent cascade (rules → ML → LLM) | Steps 3 + 6 | S |
| 5 | Auto-draft a **GD (General Diary) / police report** from the incident chat, in Bangla | Gemini | M |
| 6 | Fully offline chatbot (Gemma on-device) | `flutter_gemma` (large model download) | L |

### B. Prediction and maps ("can AI suggest paths?" — yes)
| # | Idea | Tech | Effort |
|---|---|---|---|
| 7 ★ | **Risk heatmap** from community reports: severity-weighted, time-decayed, Gaussian-smoothed (KDE), with hour-of-day profile | Python on GitHub Actions → `risk_cells` | M |
| 8 ★ | **Risk-aware walking routes**: ask OpenRouteService for alternatives **and** a route that avoids high-risk cells (`avoid_polygons`), score each by reports along the path, user slider "Safer ⇄ Faster" | ORS + your risk model | M |
| 9 ★ | **Nearest safe havens** (police, hospital, fire station, pharmacy) with route | Overpass | M |
| 10 | Isochrone: "everything I can reach in 5 min on foot" | ORS isochrones | S |
| 11 | Prefer lit roads (`lit=yes` in OSM) in route score | Overpass | M |
| 12 | 6-hour hotspot **forecast** (Poisson / LightGBM by cell × hour-of-week) | Colab → GitHub Actions | L |
| 13 | Preference learning: "was this route comfortable?" feedback tunes the safer/faster weight per user (bandit) | simple online learning | M |
| 14 ★ | **Hazard radar for Bangladesh**: lightning (very deadly here), floods, cyclone rain, earthquakes; FCM topic push by division | Open-Meteo, USGS, GitHub Actions + FCM | M |

### C. SOS and sensors
| # | Idea | Tech | Effort |
|---|---|---|---|
| 15 ★ | **Learned stealth gesture** (1D-CNN on accelerometer + gyro) replacing triple-shake; far fewer false alarms | Colab → TFLite → `tflite_flutter` | M |
| 16 | Fall detection (same model, extra class) | same | S |
| 17 | Scream / "help" sound detection on-device (YAMNet class "Screaming"), no audio stored | TFLite audio | L |
| 18 | Custom keyword "বাঁচাও" spotting | Edge Impulse → TFLite | L |
| 19 ★ | **Safe Walk** with anomaly detection: route deviation, unexpected stop, ETA overrun → "Are you OK?" countdown → SOS | rules on GPS stream | M |
| 20 | Fake incoming call to leave a situation | `audioplayers` + UI | S |
| 21 | Evidence capture with SHA-256 + timestamp | `crypto` | M |
| 22 | Low-battery auto-share of last location | `battery_plus` | S |

### D. Community trust and safety
| # | Idea | Tech | Effort |
|---|---|---|---|
| 23 ★ | Duplicate merging ("3 reports") + reporter **trust score** + confirm/deny votes | Python on Actions | M |
| 24 ★ | Photo plausibility (ML Kit labels) + Gemini image caption | ML Kit, Gemini vision | S |
| 25 | Blur faces of bystanders before upload | ML Kit face detection | M |
| 26 | Toxic / harassing chat detection | rules + Gemini | S |
| 27 | Anonymous reporting mode | rules change | S |

### E. Bangladesh-specific
| # | Idea | Notes |
|---|---|---|
| 28 | Ride check-in: photo of CNG / rickshaw / Pathao / Uber vehicle, share with contacts, auto-ask "arrived safely?" | S |
| 29 | Helpline finder by incident type (999, 109, etc.) from the verified KB | S |
| 30 | Monsoon / hartal / blockade layer from verified community reports | M |
| 31 | Bangla-first UI, low-literacy icons, TalkBack labels | S |

### F. Impact, evaluation, polish (this is what examiners reward)
| # | Idea | Notes |
|---|---|---|
| 32 ★ | **Evaluation chapter**: confusion matrices, ablation (rules vs ML vs LLM), false-alarm rate per hour, user study with SUS score | Step 13 |
| 33 | "Why this score?" explanation cards | S |
| 34 | Analytics dashboard (Streamlit Community Cloud, free) fed by a Firestore export from Actions | M |
| 35 | Admin moderation queue | M |

### Suggested submission scope (6 headline features)
1. Gemini assistant with tools + voice (A1, A2)
2. Trained Bangla/English alert classifier with the 3-tier cascade (A4)
3. TFLite stealth-gesture + fall model (C15, C16)
4. Risk heatmap pipeline on GitHub Actions (B7, D23)
5. Risk-aware routing + safe havens (B8, B9)
6. Evaluation chapter (F32)

Add **Hazard Radar** (B14), **Safe Walk** (C19) and **Scam checker** (A3) if time allows. They are the most "this is made for Bangladesh" features.

---

## 3. Prepare the project (do this once)

### 3.1 Work on a branch
```bash
git checkout -b ai-upgrade
```

### 3.2 Packages
```bash
# Firebase AI Logic needs a recent firebase_core. Upgrade the Firebase family together:
flutter pub upgrade --major-versions firebase_core firebase_auth cloud_firestore firebase_messaging firebase_app_check cloud_functions
flutter pub add firebase_ai

# ML + sensors + voice
flutter pub add tflite_flutter sensors_plus google_mlkit_image_labeling speech_to_text flutter_tts path_provider share_plus
flutter pub get
flutter analyze
```
If the resolver complains, let it tell you which Firebase package to bump. Major upgrades can change APIs (especially `google_sign_in`), so fix errors before continuing. If the build complains about Android `minSdk`, set `minSdk = 23` in `android/app/build.gradle.kts`.

### 3.3 Assets
In `pubspec.yaml` under `flutter: assets:` add:
```yaml
    - assets/ml/
    - assets/kb/
```
Create the folders `assets/ml` and `assets/kb`.

### 3.4 Android permissions (`android/app/src/main/AndroidManifest.xml`)
```xml
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<queries>
  <intent><action android:name="android.speech.RecognitionService"/></intent>
</queries>
```

### 3.5 Secrets (never commit)
Use `--dart-define` for the routing key:
```bash
flutter run --dart-define=ORS_KEY=your_openrouteservice_key
```
Add a note in `README.md`; add `.env*` to `.gitignore`.

---

## STEP 1 — Quick wins: connect the code you already wrote (≈2 hours)

### 1.1 Block personal data in alerts (`moderateText` is never used)
In `danger_alert_screen.dart`, right before `createDangerAlert(...)` is called:
```dart
import '../../services/ai/moderation.dart';

final moderation = moderateText('${_titleController.text} ${_descriptionController.text}');
if (moderation.held) {
  if (!mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text('Please remove: ${moderation.reasons.join(", ")}. Do not post phone or ID numbers.'),
  ));
  return;
}
```
(Use your real controller names.)

### 1.2 Photo plausibility (`photoLooksPlausible` is never used)
Done properly in Step 9. Leave for now.

### 1.3 Real digest on Home
In `home_screen.dart`, replace `areaDigest(countsByType: const {}, hours: 24)` with counts from the alerts stream:
```dart
StreamBuilder<List<DangerAlert>>(
  stream: DangerAlertService().getActiveAlerts(),
  builder: (context, snap) {
    final counts = <String, int>{};
    final since = DateTime.now().subtract(const Duration(hours: 24));
    for (final a in snap.data ?? const <DangerAlert>[]) {
      if (a.timestamp.toDate().isAfter(since)) {
        counts[a.alertType] = (counts[a.alertType] ?? 0) + 1;
      }
    }
    return Text(areaDigest(countsByType: counts, hours: 24),
        style: const TextStyle(color: Colors.white70));
  },
)
```

### 1.4 Use relevance before pushing
In `NotificationService.sendEmergencyAlert`, inside the loop after you compute the distance `km` to each nearby user, add a `severity` parameter to the method and:
```dart
import '../services/ai/relevance.dart';

final rel = notificationRelevance(
  distanceKm: km, severity: severity, ageHours: 0,
  sameMutedType: false, quietHours: false, sos: false);
if (!shouldPush(relevance: rel, pushesAlreadyThisHour: 0,
    capPerHour: 5, sos: false, severity: severity)) {
  continue; // in-app only, no push
}
```

**Check:** `flutter analyze` clean; posting an alert with a phone number is blocked.

---

## STEP 2 — Free LLM chatbot with Gemini (Firebase AI Logic)

### 2.1 One-time setup (no code)
1. Firebase Console → **Build → AI Logic → Get started** → choose **Gemini Developer API**. Keep the project on **Spark**. (Do not link billing; the free tier needs that.)
2. In Console → **App Check**, register your app (Play Integrity for Play builds; **Debug provider** for your own phone). Protecting the AI endpoint with App Check stops strangers from burning your shared free quota. Run the app once in debug, copy the printed debug token, and add it under App Check → Apps → Manage debug tokens.
3. In `app_config/ai` (Firestore, create from console) add fields: `model` = `gemini-2.5-flash-lite` (or whatever current Flash-Lite model the Firebase AI Logic docs list), `dailyCapPerUser` = `30`. Rules already allow signed-in read of `app_config`.

### 2.2 The service — `lib/services/ai/gemini_assistant.dart`
```dart
import 'dart:async';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'assistant_local.dart';
import 'rules_classifier.dart';

class AssistantAction {
  const AssistantAction(this.label, this.kind, [this.data = const {}]);
  final String label;
  final String kind; // call | sos | route | url
  final Map<String, dynamic> data;
}

class AssistantReply {
  const AssistantReply({
    required this.text,
    this.sources = const [],
    this.actions = const [],
    this.fromLlm = false,
  });
  final String text;
  final List<String> sources;
  final List<AssistantAction> actions;
  final bool fromLlm;
}

/// Tools the model may request. Implemented in Step 7b. Return {} if unavailable.
typedef ToolRunner = Future<Map<String, Object?>> Function(String name, Map<String, Object?> args);

class GeminiAssistant {
  GeminiAssistant._();
  static final GeminiAssistant instance = GeminiAssistant._();

  static const String _defaultModel = 'gemini-2.5-flash-lite';
  ChatSession? _chat;
  ToolRunner? toolRunner;
  final List<AssistantAction> _pendingActions = [];

  String get _kbBlock => kOfflineKb
      .where((c) => c.id != 'refuse-harm')
      .map((c) => '[${c.title}] ${c.text} (source: ${c.sourceUrl}, verified ${c.lastVerified})')
      .join('\n');

  String get _system => '''
You are "Pashe Achi Assistant", a calm safety guide for people in Bangladesh.
RULES
1. If anyone may be in immediate danger, your FIRST sentence tells them to press SOS in the app or call 999.
2. For facts, phone numbers and procedures use ONLY the VERIFIED NOTES below. Never invent a phone number. If the notes do not cover the question, say you are not sure and suggest 999.
3. Reply in the user's language. If they write Bangla or Banglish, reply in Bangla script.
4. At most 6 short lines. No medical diagnosis, no legal advice.
5. Refuse anything that helps hurt people, stalk someone, or avoid police.
6. You may call tools to find nearby help or summarise reports near the user. Never claim you contacted emergency services; the user must tap the buttons.
VERIFIED NOTES
$_kbBlock
''';

  GenerativeModel _buildModel(String modelName) {
    final tools = <Tool>[
      Tool.functionDeclarations([
        FunctionDeclaration(
          'nearest_safe_places',
          'Find the nearest police station, hospital, fire station or pharmacy to the user.',
          parameters: {
            'kind': Schema.enumString(
              enumValues: ['police', 'hospital', 'fire_station', 'pharmacy'],
              description: 'Type of place to find',
            ),
          },
        ),
        FunctionDeclaration(
          'area_risk',
          'Summarise community-reported danger level around the user right now.',
          parameters: {},
        ),
      ]),
    ];
    return FirebaseAI.googleAI().generativeModel(
      model: modelName,
      systemInstruction: Content.system(_system),
      tools: toolRunner == null ? null : tools,
      generationConfig: GenerationConfig(maxOutputTokens: 400, temperature: 0.3),
    );
  }

  Future<bool> _underDailyCap(int cap) async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final key = 'gemini_calls_$today';
    final used = prefs.getInt(key) ?? 0;
    if (used >= cap) return false;
    await prefs.setInt(key, used + 1);
    return true;
  }

  AssistantReply _offline(String question) {
    final a = answerFromKb(question);
    return AssistantReply(text: a.text, sources: a.sources);
  }

  /// Numbers in the answer must exist in the verified notes.
  bool _numbersGrounded(String answer) {
    final kb = kOfflineKb.map((c) => c.text).join(' ');
    for (final m in RegExp(r'(?<!\d)(\d{3,5})(?!\d)').allMatches(answer)) {
      if (!kb.contains(m.group(1)!)) return false;
    }
    return true;
  }

  Future<AssistantReply> ask(
    String question, {
    String modelName = _defaultModel,
    int dailyCap = 30,
  }) async {
    // Tier 0: urgent wording never waits for a model.
    final local = classifyAlertText(question);
    if (local.isEmergencyNow) {
      return const AssistantReply(
        text: 'This sounds urgent. Press SOS in the app or call 999 now.',
        sources: ['National emergency 999'],
        actions: [AssistantAction('Call 999', 'call', {'number': '999'}), AssistantAction('Open SOS', 'sos')],
      );
    }
    // Tier 1: obvious harmful request -> local refusal.
    final lowered = answerFromKb(question);
    if (lowered.refused) return AssistantReply(text: lowered.text, sources: lowered.sources);

    // Tier 2: Gemini, with strict fallbacks.
    try {
      if (!await _underDailyCap(dailyCap)) return _offline(question);
      _pendingActions.clear();
      _chat ??= _buildModel(modelName).startChat();
      var response = await _chat!.sendMessage(Content.text(question)).timeout(const Duration(seconds: 15));

      for (var hop = 0; hop < 3; hop++) {
        final calls = response.functionCalls.toList();
        if (calls.isEmpty || toolRunner == null) break;
        final results = <FunctionResponse>[];
        for (final call in calls) {
          final out = await toolRunner!(call.name, call.args);
          results.add(FunctionResponse(call.name, out));
        }
        response = await _chat!.sendMessage(Content.functionResponses(results)).timeout(const Duration(seconds: 15));
      }

      final text = (response.text ?? '').trim();
      if (text.isEmpty || !_numbersGrounded(text)) return _offline(question);
      return AssistantReply(
        text: text,
        sources: const ['Verified notes'],
        actions: [
          const AssistantAction('Call 999', 'call', {'number': '999'}),
          ..._pendingActions,
        ],
        fromLlm: true,
      );
    } catch (_) {
      return _offline(question); // offline, quota, App Check, anything
    }
  }

  /// Tools call this to add buttons (e.g. a route to the nearest hospital).
  void addAction(AssistantAction a) => _pendingActions.add(a);
  void resetChat() => _chat = null;
}
```
> `firebase_ai` evolves quickly. If the analyzer flags a class name, check the package changelog. The shape stays the same: declare tools → read `functionCalls` → send `functionResponse` → read `text`.

### 2.3 Plug it into `AssistantScreen`
Where the screen currently does `setState(() => _answers.add(answerFromKb(text)))`, change the list type to `AssistantReply` and call:
```dart
Future<void> _send(String text) async {
  setState(() => _loading = true);
  final reply = await GeminiAssistant.instance.ask(text);
  if (!mounted) return;
  setState(() {
    _replies.add(reply);
    _loading = false;
  });
}
```
Render `reply.text` and, below it, a `Wrap` of action chips:
```dart
Wrap(spacing: 8, children: [
  for (final a in reply.actions)
    ActionChip(
      label: Text(a.label),
      onPressed: () async {
        switch (a.kind) {
          case 'call':
            await launchUrl(Uri.parse('tel:${a.data['number']}'));
          case 'sos':
            Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen()));
          case 'route':
            // Step 8: open SafeRouteScreen with destination a.data['lat'], a.data['lng']
            break;
        }
      },
    ),
])
```
Add a small "AI-generated, verify with 999" label under every LLM reply (`reply.fromLlm`).

### 2.4 Voice in / out (Bangla)
```dart
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';

final _stt = SpeechToText();
final _tts = FlutterTts();

Future<void> listen(TextEditingController c, VoidCallback done) async {
  if (!await _stt.initialize()) return;
  await _stt.listen(
    localeId: 'bn_BD',
    onResult: (r) {
      c.text = r.recognizedWords;
      if (r.finalResult) done();
    },
  );
}

Future<void> speak(String text) async {
  await _tts.setLanguage('bn-BD');
  await _tts.speak(text);
}
```
Bangla recognition and speech need Google speech services on the phone; test on your device and fall back to typing.

**Check:** (a) airplane mode → offline answer; (b) "ami aguner modhye" / "আগুন লেগেছে" → instant SOS card, no model call; (c) "what is the women helpline?" → answer containing a number that exists in `kOfflineKb`; (d) "how do I hurt someone" → refusal.

---

## STEP 3 — Train your own alert classifier (real ML, Bangla + Banglish + English)

This is a proper trained model with a train/test split and a report, and still runs offline in ~1 ms.

### 3.1 Build the dataset (`alerts.csv`)
Columns: `text,type,severity,source` where `source` ∈ `handwritten | synthetic | real`.

* `type` ∈ the 8 types in `kAlertTypes`; `severity` ∈ 1..5 using your own rubric (write it in your report).
* Target **≥ 80 examples per type** (≥ 640 rows).
* **Hand-write at least 25 per type yourself** (mix Bangla, Banglish like "amader para te chhinotai hoyeche", and English). Friends can help; ask them for realistic, messy messages.
* Generate the rest with Google AI Studio (free). Prompt:
  > Generate 40 short, realistic danger-report messages that Bangladeshi users might type about **{TYPE}** with severity **{N}** (1 = info, 5 = life-threatening now). Mix: 40% Bangla script, 30% Banglish (Bangla in Latin letters, with spelling variants), 30% English. Include typos and slang. Output CSV with columns `text`. No phone numbers, no real names.
* Mark them `synthetic`. **Rule:** `handwritten`/`real` rows go to the **test set only** (plus a few to train). Reporting accuracy on synthetic-only data would be misleading — say so in your report.

### 3.2 Colab: train and export (`ml/text_classifier/train.py`)
```python
import json, numpy as np, pandas as pd
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import Pipeline
from sklearn.model_selection import train_test_split
from sklearn.metrics import classification_report, confusion_matrix, f1_score

df = pd.read_csv('alerts.csv').dropna(subset=['text', 'type', 'severity'])
df['text'] = df.text.astype(str).str.strip()

# handwritten/real rows -> test only; synthetic -> split 85/15 for model selection
hand = df[df.source != 'synthetic']
syn = df[df.source == 'synthetic']
syn_tr, syn_te = train_test_split(syn, test_size=0.15, stratify=syn['type'], random_state=7)
hand_tr, hand_te = train_test_split(hand, test_size=0.6, stratify=hand['type'], random_state=7)
train = pd.concat([syn_tr, hand_tr]); test_real = hand_te; test_syn = syn_te

def make():
    return Pipeline([
        ('tfidf', TfidfVectorizer(analyzer='char_wb', ngram_range=(2, 4),
                                  max_features=6000, sublinear_tf=True, lowercase=True)),
        ('clf', LogisticRegression(C=4.0, max_iter=3000, class_weight='balanced')),
    ])

def run(col, out_json):
    pipe = make().fit(train.text, train[col].astype(str))
    for name, te in [('REAL-style test', test_real), ('synthetic test', test_syn)]:
        pred = pipe.predict(te.text)
        print(f'== {col} / {name}: macro-F1 = {f1_score(te[col].astype(str), pred, average="macro"):.3f}')
        print(classification_report(te[col].astype(str), pred, zero_division=0))
        print(confusion_matrix(te[col].astype(str), pred, labels=pipe.classes_))
    v, c = pipe.named_steps['tfidf'], pipe.named_steps['clf']
    json.dump({
        'classes': c.classes_.tolist(),
        'vocab': {k: int(i) for k, i in v.vocabulary_.items()},
        'idf': [round(float(x), 5) for x in v.idf_],
        'coef': [[round(float(x), 5) for x in row] for row in c.coef_],
        'intercept': [round(float(x), 5) for x in c.intercept_],
    }, open(out_json, 'w', encoding='utf-8'), ensure_ascii=False)
    return pipe

type_pipe = run('type', 'alert_type.json')
sev_pipe = run('severity', 'alert_severity.json')

# parity file so Dart can prove it matches Python exactly
sample = test_real.sample(min(12, len(test_real)), random_state=1).text.tolist()
probs = type_pipe.predict_proba(sample)
json.dump([{'text': t, 'label': type_pipe.classes_[p.argmax()], 'confidence': float(p.max())}
           for t, p in zip(sample, probs)], open('parity.json', 'w', encoding='utf-8'), ensure_ascii=False)
```
Download `alert_type.json`, `alert_severity.json` into `assets/ml/`, and `parity.json` into `ml/text_classifier/`. Keep `alerts.csv` and the notebook in `ml/text_classifier/` (examiners love reproducibility).

### 3.3 Dart inference — `lib/services/ai/linear_text_model.dart`
```dart
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

class TextPrediction {
  const TextPrediction(this.label, this.confidence, this.probs);
  final String label;
  final double confidence;
  final Map<String, double> probs;
}

/// TF-IDF (char_wb 2-4 grams) + multinomial logistic regression, exported from scikit-learn.
class LinearTextModel {
  LinearTextModel._(this._vocab, this._idf, this.classes, this._coef, this._intercept);

  final Map<String, int> _vocab;
  final List<double> _idf;
  final List<String> classes;
  final List<List<double>> _coef;
  final List<double> _intercept;

  static Future<LinearTextModel> loadAsset(String path) async =>
      LinearTextModel.fromJson(jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>);

  factory LinearTextModel.fromJson(Map<String, dynamic> j) => LinearTextModel._(
        (j['vocab'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toInt())),
        (j['idf'] as List).map((e) => (e as num).toDouble()).toList(),
        (j['classes'] as List).map((e) => e.toString()).toList(),
        (j['coef'] as List).map((r) => (r as List).map((e) => (e as num).toDouble()).toList()).toList(),
        (j['intercept'] as List).map((e) => (e as num).toDouble()).toList(),
      );

  /// Re-implementation of scikit-learn's `_char_wb_ngrams`.
  static Iterable<String> charWbNgrams(String text, {int minN = 2, int maxN = 4}) sync* {
    final doc = text.toLowerCase().replaceAll(RegExp(r'\s\s+'), ' ');
    for (final raw in doc.split(RegExp(r'\s+'))) {
      if (raw.isEmpty) continue;
      final w = ' $raw ';
      final len = w.length;
      for (var n = minN; n <= maxN; n++) {
        var offset = 0;
        yield w.substring(offset, math.min(offset + n, len));
        while (offset + n < len) {
          offset++;
          yield w.substring(offset, offset + n);
        }
        if (offset == 0) break;
      }
    }
  }

  TextPrediction predict(String text) {
    final counts = <int, double>{};
    for (final g in charWbNgrams(text)) {
      final i = _vocab[g];
      if (i != null) counts[i] = (counts[i] ?? 0) + 1;
    }
    final feats = <int, double>{};
    var norm = 0.0;
    counts.forEach((i, c) {
      final v = (1 + math.log(c)) * _idf[i];
      feats[i] = v;
      norm += v * v;
    });
    norm = norm == 0 ? 1 : math.sqrt(norm);

    final logits = List<double>.generate(classes.length, (k) {
      var s = _intercept[k];
      feats.forEach((i, v) => s += _coef[k][i] * v / norm);
      return s;
    });
    final maxLogit = logits.reduce(math.max);
    final exps = logits.map((l) => math.exp(l - maxLogit)).toList();
    final sum = exps.fold<double>(0, (a, b) => a + b);
    final probs = {for (var k = 0; k < classes.length; k++) classes[k]: exps[k] / sum};
    final best = probs.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return TextPrediction(best.key, best.value, probs);
  }
}
```

### 3.4 Prove Python and Dart agree — `test/text_model_parity_test.dart`
```dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/services/ai/linear_text_model.dart';

void main() {
  test('Dart model matches scikit-learn', () {
    final model = LinearTextModel.fromJson(
        jsonDecode(File('assets/ml/alert_type.json').readAsStringSync()) as Map<String, dynamic>);
    final cases = jsonDecode(File('ml/text_classifier/parity.json').readAsStringSync()) as List;
    for (final c in cases) {
      final p = model.predict(c['text'] as String);
      expect(p.label, c['label']);
      expect((p.confidence - (c['confidence'] as num)).abs(), lessThan(1e-3));
    }
  });
}
```
If this fails, your n-gram function differs from scikit-learn; fix it before shipping.

### 3.5 The 3-tier cascade — `lib/services/ai/alert_ai.dart`
```dart
import 'linear_text_model.dart';
import 'rules_classifier.dart';

class AlertAi {
  AlertAi._();
  static final AlertAi instance = AlertAi._();
  LinearTextModel? _type, _severity;

  Future<void> init() async {
    _type = await LinearTextModel.loadAsset('assets/ml/alert_type.json');
    _severity = await LinearTextModel.loadAsset('assets/ml/alert_severity.json');
  }

  /// rules (obvious) -> trained model (confident) -> rules fallback.
  AlertSuggestion suggest(String text) {
    final rules = classifyAlertText(text);
    if (rules.isEmergencyNow || rules.confidence >= 0.92) return rules;
    final t = _type, s = _severity;
    if (t == null || s == null) return rules;
    final type = t.predict(text);
    if (type.confidence < 0.55) return rules;
    final sev = s.predict(text);
    return AlertSuggestion(
      alertType: type.label,
      severity: int.tryParse(sev.label) ?? rules.severity,
      confidence: type.confidence,
      language: rules.language,
      summary: rules.summary,
      isEmergencyNow: (int.tryParse(sev.label) ?? 0) >= 5,
      reasons: ['Trained model ${(type.confidence * 100).round()}%'],
    );
  }
}
```
Call `await AlertAi.instance.init();` in `main()` and replace `classifyAlertText(text)` in `danger_alert_screen.dart` (line where `_suggestion = classifyAlertText(text)`) with `AlertAi.instance.suggest(text)`.

**Check:** the parity test passes; in the app type "amader para te chhinotai hoyeche, maria dilo" → Robbery.

---

## STEP 4 — Deep learning on the phone: stealth-SOS gesture + fall detection (TFLite)

A 1D-CNN reads 2 seconds of accelerometer + gyroscope data and says: `other`, `sos_gesture`, `fall`, `run`. It makes SOS far less prone to false alarms than "3 shakes".

### 4.1 Record training data from your own phone (debug tool)
`lib/views/profile/gesture_recorder_screen.dart` (show it only in debug builds):
```dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:share_plus/share_plus.dart';

class GestureRecorderScreen extends StatefulWidget {
  const GestureRecorderScreen({super.key});
  @override
  State<GestureRecorderScreen> createState() => _GestureRecorderScreenState();
}

class _GestureRecorderScreenState extends State<GestureRecorderScreen> {
  final _label = TextEditingController(text: 'sos_gesture');
  final _person = TextEditingController(text: 'p1');
  final List<List<double>> _rows = [];
  List<double> _acc = [0, 0, 0], _gyr = [0, 0, 0];
  StreamSubscription? _a, _g;
  Timer? _tick;
  bool _rec = false;

  void _start() {
    _rows.clear();
    _a = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((e) => _acc = [e.x, e.y, e.z]);
    _g = gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((e) => _gyr = [e.x, e.y, e.z]);
    _tick = Timer.periodic(const Duration(milliseconds: 20), (_) => _rows.add([..._acc, ..._gyr]));
    setState(() => _rec = true);
  }

  Future<void> _stop() async {
    _a?.cancel(); _g?.cancel(); _tick?.cancel();
    setState(() => _rec = false);
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${_label.text}__${_person.text}__${DateTime.now().millisecondsSinceEpoch}.csv');
    await f.writeAsString(_rows.map((r) => r.map((v) => v.toStringAsFixed(4)).join(',')).join('\n'));
    await Share.shareXFiles([XFile(f.path)]); // send to yourself (Drive/Telegram)
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Gesture recorder (debug)')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            TextField(controller: _label, decoration: const InputDecoration(labelText: 'label: other | sos_gesture | fall | run')),
            TextField(controller: _person, decoration: const InputDecoration(labelText: 'person id')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _rec ? _stop : _start, child: Text(_rec ? 'Stop & share' : 'Record')),
            Text('${_rows.length} samples'),
          ]),
        ),
      );
}
```
**Collection protocol** (get 3–5 friends; each person uses their own phone and holding style):
* `sos_gesture`: your chosen pattern (e.g. 3 hard shakes). Record 40 takes of ~10 s, each take contains several repetitions.
* `other`: 10 min total of walking, sitting, phone in pocket/bag, bus/CNG ride, typing, dropping the phone on a bed.
* `run`: 3 min.
* `fall`: 20 simulated falls **onto a mattress only**; do not hurt anyone.
Name files `label__person__take.csv` (the recorder does it).

### 4.2 Colab: train and convert (`ml/stealth_gesture/train.py`)
```python
import glob, os, numpy as np, tensorflow as tf
from tensorflow import keras
from tensorflow.keras import layers
from sklearn.model_selection import LeaveOneGroupOut
from sklearn.metrics import classification_report, confusion_matrix

LABELS = ['other', 'sos_gesture', 'fall', 'run']
WIN, STEP = 100, 25            # 2 s windows at 50 Hz, 0.5 s hop

X, y, g = [], [], []
for f in glob.glob('data/*.csv'):
    label, person, _ = os.path.basename(f)[:-4].split('__')
    a = np.loadtxt(f, delimiter=',', ndmin=2)
    a[:, :3] /= 9.81; a[:, 3:] /= 5.0           # same scaling in Dart!
    for s in range(0, len(a) - WIN, STEP):
        X.append(a[s:s + WIN]); y.append(LABELS.index(label)); g.append(person)
X, y, g = np.array(X, 'float32'), np.array(y), np.array(g)

def augment(x):
    x = x + np.random.normal(0, 0.02, x.shape)                       # noise
    x = x * np.random.uniform(0.9, 1.1)                              # scale
    return np.roll(x, np.random.randint(-10, 10), axis=0).astype('float32')   # time shift

def build():
    m = keras.Sequential([
        layers.Input((WIN, 6)),
        layers.Conv1D(16, 5, activation='relu'), layers.MaxPool1D(2),
        layers.Conv1D(32, 5, activation='relu'), layers.GlobalAveragePooling1D(),
        layers.Dense(32, activation='relu'), layers.Dropout(0.3),
        layers.Dense(len(LABELS), activation='softmax'),
    ])
    m.compile('adam', 'sparse_categorical_crossentropy', metrics=['accuracy'])
    return m

# Honest evaluation: leave one PERSON out (the model must work on people it never saw)
preds, truth = [], []
for tr, te in LeaveOneGroupOut().split(X, y, g):
    Xa = np.concatenate([X[tr], np.array([augment(x) for x in X[tr]])])
    ya = np.concatenate([y[tr], y[tr]])
    m = build(); m.fit(Xa, ya, epochs=25, batch_size=32, verbose=0)
    preds += m.predict(X[te], verbose=0).argmax(1).tolist(); truth += y[te].tolist()
print(classification_report(truth, preds, target_names=LABELS))
print(confusion_matrix(truth, preds))

# final model on all data -> TFLite
Xa = np.concatenate([X, np.array([augment(x) for x in X])]); ya = np.concatenate([y, y])
m = build(); m.fit(Xa, ya, epochs=30, batch_size=32, verbose=0)
conv = tf.lite.TFLiteConverter.from_keras_model(m)
conv.optimizations = [tf.lite.Optimize.DEFAULT]
open('gesture.tflite', 'wb').write(conv.convert())
```
Copy `gesture.tflite` to `assets/ml/gesture.tflite`. In your report, show the leave-one-person-out confusion matrix and the **false triggers per hour** computed on the `other` recordings.

### 4.3 Dart inference — `lib/services/ai/gesture_sos_service.dart`
```dart
import 'dart:async';

import 'package:sensors_plus/sensors_plus.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class GestureSosService {
  GestureSosService({required this.onSos, this.onFall});
  final void Function() onSos;
  final void Function()? onFall;

  static const labels = ['other', 'sos_gesture', 'fall', 'run'];
  static const win = 100;

  Interpreter? _model;
  StreamSubscription? _a, _g;
  List<double> _acc = [0, 0, 9.81], _gyr = [0, 0, 0];
  final List<List<double>> _buf = [];
  Timer? _tick;
  int _sinceInfer = 0, _sosHits = 0;

  Future<void> start() async {
    _model ??= await Interpreter.fromAsset('assets/ml/gesture.tflite');
    _a = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((e) => _acc = [e.x, e.y, e.z]);
    _g = gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((e) => _gyr = [e.x, e.y, e.z]);
    _tick = Timer.periodic(const Duration(milliseconds: 20), (_) => _onSample());
  }

  void stop() {
    _a?.cancel(); _g?.cancel(); _tick?.cancel();
    _buf.clear(); _sosHits = 0;
  }

  void _onSample() {
    _buf.add([
      _acc[0] / 9.81, _acc[1] / 9.81, _acc[2] / 9.81, // same scaling as training
      _gyr[0] / 5.0, _gyr[1] / 5.0, _gyr[2] / 5.0,
    ]);
    if (_buf.length > win) _buf.removeAt(0);
    if (_buf.length < win || ++_sinceInfer < 25) return; // infer every 0.5 s
    _sinceInfer = 0;

    final input = [_buf.map((r) => List<double>.from(r)).toList()];
    final output = [List<double>.filled(labels.length, 0)];
    _model!.run(input, output);
    final p = output[0];

    if (p[1] > 0.85) {
      if (++_sosHits >= 2) { _sosHits = 0; onSos(); }  // two consecutive windows
    } else {
      _sosHits = 0;
    }
    if (p[2] > 0.9) onFall?.call();
  }
}
```
**Hook it up:** in `stealth_sos_service.dart`, when `AiConsent.instance.smartStealth` is on, create a `GestureSosService(onSos: _sendWithConfirmation)` (the same method your triple-shake branch calls, so the existing 5-second confirm and cooldown still apply). Keep triple-shake as the fallback if the model fails to load. For a fall, show an "Are you OK?" 20-second countdown, then the same SOS path.

**Limit to state in your report:** it works while the app process is alive. For true background use, add an Android foreground service (`flutter_foreground_task`) — mention as future work if you don't have time.

---

## STEP 5 — Photo intelligence (on-device ML Kit + Gemini vision)

### 5.1 On-device labels → plausibility (finally uses `photoLooksPlausible`)
In `danger_alert_screen.dart` after the user takes a photo (where `pickImage(source: ImageSource.camera)` returns `image`):
```dart
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import '../../services/ai/moderation.dart';

final labeler = ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.6));
final labels = await labeler.processImage(InputImage.fromFilePath(image.path));
await labeler.close();
final ok = photoLooksPlausible(
  alertType: _selectedType,
  labels: labels.map((l) => l.label).toList(),
);
if (!ok && mounted) {
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
    content: Text("This photo doesn't seem to match the alert type. You can still post it."),
  ));
}
```
It is advisory only and never blocks.

### 5.2 Gemini vision caption (accessibility + moderation hint)
```dart
import 'dart:io';
import 'package:firebase_ai/firebase_ai.dart';

Future<Map<String, dynamic>?> describePhoto(String path, String alertType) async {
  try {
    final model = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-2.5-flash-lite',
      generationConfig: GenerationConfig(responseMimeType: 'application/json', maxOutputTokens: 200),
    );
    final bytes = await File(path).readAsBytes();
    final res = await model.generateContent([
      Content.multi([
        TextPart('Alert type: $alertType. Reply JSON only: {"caption": "<=15 words, no names", '
            '"matches_type": true|false|null, "graphic": true|false}'),
        InlineDataPart('image/jpeg', bytes),
      ]),
    ]).timeout(const Duration(seconds: 15));
    return jsonDecode(res.text ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return null; // never block posting
  }
}
```
Use `graphic == true` to set a local `imageBlurred` hint; use `caption` as the image `semanticLabel`. Compress the image first (you already use `flutter_image_compress`) so you upload ≤ 300 KB.

---

## STEP 6 — The free "backend brain": GitHub Actions + Firebase Admin SDK

Cloud Functions need the paid plan, but **a scheduled Python job using the Admin SDK works on Spark** and bypasses your security rules (that's how it can write `trust`, `clusterId`, `risk_cells`).

### 6.1 One-time setup
1. Firebase Console → Project settings → **Service accounts → Generate new private key**. Never commit this file.
2. Create a **GitHub repository** for the project (a separate private repo works too). Repo → Settings → Secrets and variables → Actions → New secret `FIREBASE_SA` = the *entire JSON content*.
3. Add `ml/pipeline/requirements.txt`:
```
firebase-admin==6.*
pygeohash==1.*
requests==2.*
```

### 6.2 `ml/pipeline/brain.py` — trust, duplicates, expiry, risk cells
```python
import os, json, math, datetime as dt, collections
from zoneinfo import ZoneInfo
import firebase_admin
from firebase_admin import credentials, firestore
import pygeohash as pgh

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()

NOW = dt.datetime.now(dt.timezone.utc)
DHAKA = ZoneInfo('Asia/Dhaka')
SEV_W = [0, 1, 2, 4, 7, 10]            # same as risk_math.dart
HALF_LIFE_D, SIGMA_KM = 30.0, 0.5
DEDUPE_KM, DEDUPE_MIN = 0.4, 180
LAT_STEP, LON_STEP = 0.0055, 0.011     # geohash-6 cell size
TTL_H = {'Traffic Accident': 3, 'Suspicious Activity': 12, 'Fire': 6}   # others: 48

def hav(a, b, c, d):
    R = 6371.0
    p1, p2 = math.radians(a), math.radians(c)
    dp, dl = p2 - p1, math.radians(d - b)
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * R * math.asin(math.sqrt(h))

def toks(s):
    import re
    return {t for t in re.split(r'[^\w]+', s.lower()) if len(t) > 2}

def jacc(a, b):
    A, B = toks(a), toks(b)
    return len(A & B) / len(A | B) if A | B else 0.0

def similarity(x, y):                   # mirror of clusterSimilarity() in Dart
    if x['alertType'] == 'Emergency SOS':
        return 0.0
    km = hav(x['lat'], x['lng'], y['lat'], y['lng'])
    mins = abs((x['ts'] - y['ts']).total_seconds()) / 60
    return (0.45 * max(0, 1 - km / DEDUPE_KM)
            + (0.25 if x['alertType'] == y['alertType'] else 0)
            + 0.20 * jacc(x['text'], y['text'])
            + 0.10 * max(0, 1 - mins / DEDUPE_MIN))

# ---------- load last 90 days ----------
alerts = []
for d in db.collection('danger_alerts').where('timestamp', '>=', NOW - dt.timedelta(days=90)).stream():
    x = d.to_dict()
    gp = x.get('location')
    if gp is None or x.get('timestamp') is None:
        continue
    votes = collections.Counter(v.to_dict().get('choice') for v in d.reference.collection('votes').stream())
    alerts.append(dict(id=d.id, ref=d.reference, uid=x.get('userId'), alertType=x.get('alertType', 'Other'),
                       sev=int(x.get('severity', 1)), lat=gp.latitude, lng=gp.longitude, ts=x['timestamp'],
                       text=f"{x.get('title','')} {x.get('description','')}", active=x.get('isActive', True),
                       conf=votes['confirm'], deny=votes['deny']))
alerts.sort(key=lambda a: a['ts'])

# ---------- duplicate clusters (greedy) ----------
cluster_of, clusters = {}, []
for a in alerts:
    best, best_s = None, 0.55
    for ci, members in enumerate(clusters):
        s = max(similarity(a, m) for m in members[-5:])
        if s >= best_s:
            best, best_s = ci, s
    if best is None:
        clusters.append([a]); cluster_of[a['id']] = len(clusters) - 1
    else:
        clusters[best].append(a); cluster_of[a['id']] = best

# ---------- trust per user (same formula as trust_score.dart) ----------
by_user = collections.defaultdict(list)
for a in alerts: by_user[a['uid']].append(a)
trust = {}
for uid, items in by_user.items():
    n = len(items)
    confirmed = sum(1 for a in items
                    if a['conf'] >= 2 or len({m['uid'] for m in clusters[cluster_of[a['id']]]}) >= 2)
    disputed = sum(1 for a in items if a['deny'] >= 3 and a['deny'] > a['conf'])
    age = min((NOW - items[0]['ts']).days, 90) / 90
    t = 0.45 + 0.15 * age + 0.35 * (confirmed / n) - 0.40 * (disputed / n)
    trust[uid] = max(0.0, min(1.0, t))
    db.collection('trust_profiles').document(uid).set(
        {'score': round(trust[uid], 3), 'n': n, 'confirmed': confirmed, 'disputed': disputed,
         'updatedAt': firestore.SERVER_TIMESTAMP})

# ---------- write server-owned fields + expire old alerts ----------
batch, ops = db.batch(), 0
for a in alerts:
    members = clusters[cluster_of[a['id']]]
    is_dup = a['id'] != members[0]['id'] and a['alertType'] != 'Emergency SOS'
    upd = {'clusterId': f"c{cluster_of[a['id']]}", 'isDuplicate': is_dup,
           'confirmCount': a['conf'], 'denyCount': a['deny'],
           'trust': round(trust.get(a['uid'], 0.5), 3),
           'verified': a['conf'] >= 2 or len({m['uid'] for m in members}) >= 2}
    ttl = TTL_H.get(a['alertType'], 48)
    if a['active'] and (NOW - a['ts']).total_seconds() > ttl * 3600 and a['alertType'] != 'Emergency SOS':
        upd['isActive'] = False
    batch.update(a['ref'], upd); ops += 1
    if ops == 400:
        batch.commit(); batch, ops = db.batch(), 0
if ops: batch.commit()

# ---------- risk cells (KDE-style smoothing + hour-of-day profile) ----------
cells = collections.defaultdict(lambda: {'score': 0.0, 'w': 0.0, 'types': collections.Counter(), 'hourly': [0.0] * 24})
for a in alerts:
    disputed = a['deny'] >= 3 and a['deny'] > a['conf']
    is_dup = a['id'] != clusters[cluster_of[a['id']]][0]['id']
    if disputed or is_dup:
        continue
    age_d = (NOW - a['ts']).total_seconds() / 86400
    contrib = SEV_W[min(max(a['sev'], 1), 5)] * max(0.5, trust.get(a['uid'], 0.5)) * math.exp(-age_d / HALF_LIFE_D)
    hour = a['ts'].astimezone(DHAKA).hour
    near = {pgh.encode(a['lat'] + dy * LAT_STEP, a['lng'] + dx * LON_STEP, 6)
            for dy in (-1, 0, 1) for dx in (-1, 0, 1)}
    for cell in near:
        clat, clng = pgh.decode(cell)
        w = math.exp(-(hav(a['lat'], a['lng'], float(clat), float(clng)) ** 2) / (2 * SIGMA_KM ** 2))
        if w < 0.05: continue
        c = cells[cell]
        c['score'] += contrib * w; c['w'] += w; c['types'][a['alertType']] += contrib * w
        c['hourly'][hour] += contrib * w

def band(score, w):
    if w < 3: return 'unknown'
    return 'few' if score < 8 else 'moderate' if score < 24 else 'high'

existing = {d.id for d in db.collection('risk_cells').stream()}
batch, ops, written = db.batch(), 0, set()
for cell, c in cells.items():
    h = c['hourly']; sm = [(h[i - 1] * .25 + h[i] * .5 + h[(i + 1) % 24] * .25) for i in range(24)]
    total = sum(sm) or 1.0
    batch.set(db.collection('risk_cells').document(cell), {
        'score': round(c['score'], 2), 'weighted': round(c['w'], 2), 'band': band(c['score'], c['w']),
        'dominantType': c['types'].most_common(1)[0][0],
        'hourly': [round(v / total, 4) for v in sm],        # share of risk by hour (sums to 1)
        'updatedAt': firestore.SERVER_TIMESTAMP})
    written.add(cell); ops += 1
    if ops == 400: batch.commit(); batch, ops = db.batch(), 0
for stale in existing - written:
    batch.delete(db.collection('risk_cells').document(stale)); ops += 1
if ops: batch.commit()
print(f'alerts={len(alerts)} cells={len(written)} stale_removed={len(existing - written)}')
```

### 6.3 `.github/workflows/brain.yml`
```yaml
name: brain
on:
  schedule: [{ cron: '0 */6 * * *' }]   # every 6 hours (protects your free Firestore read quota)
  workflow_dispatch: {}
jobs:
  run:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: '3.11' }
      - run: pip install -r ml/pipeline/requirements.txt
      - run: python ml/pipeline/brain.py
        env:
          FIREBASE_SA: ${{ secrets.FIREBASE_SA }}
```
Run it once manually from the *Actions* tab (Run workflow) and look at the log line `alerts=… cells=…`.

**Free-quota math:** each run reads every alert from the last 90 days plus each alert's votes, so keep it at every 6 h. For your demo size (hundreds of alerts) this is far under 50K reads/day.

**Rules:** `risk_cells` and `trust_profiles` are already defined read-only for clients. Add to `firestore.rules` if missing: nothing else is needed because the Admin SDK bypasses rules.

### 6.4 Seed demo data
Real data will be sparse at submission time. Write `ml/pipeline/seed_demo.py` that inserts ~300 alerts around Rajshahi/Dhaka with realistic hotspots (night-heavy snatching near a market, daytime traffic accidents on a highway) and a field `"demo": true` so you can delete them. **In your report, label this clearly as synthetic demo data.** It lets the heatmap, forecasts and routing be demonstrated honestly.

---

## STEP 7 — Risk map screen from `risk_cells` (cheap + time-aware)

### 7.1 `lib/services/ai/risk_service.dart`
```dart
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/geo/geohash.dart';

class RiskCell {
  RiskCell(this.geohash, this.score, this.band, this.dominantType, this.hourly);
  final String geohash;
  final double score;
  final String band; // unknown | few | moderate | high
  final String dominantType;
  final List<double> hourly; // share of risk per hour, sums to 1

  /// Relative multiplier for an hour: 1.0 = average hour.
  double hourFactor(int hour) => hourly.length == 24 ? hourly[hour] * 24 : 1.0;
}

class RiskService {
  RiskService._();
  static final RiskService instance = RiskService._();
  final Map<String, RiskCell> _cache = {};
  DateTime? _loadedAt;

  Future<Map<String, RiskCell>> loadAround(double lat, double lng, {double radiusKm = 8}) async {
    if (_loadedAt != null && DateTime.now().difference(_loadedAt!) < const Duration(minutes: 10)) {
      return _cache;
    }
    final out = <String, RiskCell>{};
    for (final p in GeoHash.coverRadius(lat, lng, radiusKm)) {
      final snap = await FirebaseFirestore.instance
          .collection('risk_cells')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: p)
          .where(FieldPath.documentId, isLessThan: GeoHash.successor(p))
          .get();
      for (final d in snap.docs) {
        final m = d.data();
        out[d.id] = RiskCell(
          d.id,
          (m['score'] as num?)?.toDouble() ?? 0,
          m['band'] as String? ?? 'unknown',
          m['dominantType'] as String? ?? 'Other',
          ((m['hourly'] as List?) ?? const []).map((e) => (e as num).toDouble()).toList(),
        );
      }
    }
    _cache..clear()..addAll(out);
    _loadedAt = DateTime.now();
    return out;
  }

  double scoreAt(double lat, double lng, {int? hour}) {
    final c = _cache[GeoHash.encode(lat, lng, precision: 6)];
    if (c == null || c.band == 'unknown') return 0;
    return c.score * (hour == null ? 1 : c.hourFactor(hour));
  }
}
```
### 7.2 Update `UnsafeAreasScreen`
Replace the `StreamBuilder` over all alerts with a `FutureBuilder` on `RiskService.instance.loadAround(lat, lng)` and draw polygons from the returned cells (keep your existing `_ring`, `_color` helpers). Add a `SegmentedButton<int>` for **Now / Morning / Afternoon / Evening / Night** that picks an hour and multiplies each cell's score by `hourFactor(hour)` before choosing its color (`unknown` stays grey, never "safe"). Add the label "Based on community reports, not official crime data".

This reads about ≤ 100 small docs instead of the entire alert history.

### 7b — Give the chatbot its tools
In `AssistantScreen.initState`:
```dart
GeminiAssistant.instance.toolRunner = (name, args) async {
  final pos = await Geolocator.getCurrentPosition();
  if (name == 'nearest_safe_places') {
    final kind = (args['kind'] as String?) ?? 'police';
    final places = await SafePlacesService().nearest(pos.latitude, pos.longitude, kind);
    if (places.isNotEmpty) {
      GeminiAssistant.instance.addAction(AssistantAction(
        'Route to ${places.first.name}', 'route',
        {'lat': places.first.lat, 'lng': places.first.lng}));
    }
    return {'places': [for (final p in places.take(3)) {'name': p.name, 'distance_m': p.distanceM.round()}]};
  }
  if (name == 'area_risk') {
    await RiskService.instance.loadAround(pos.latitude, pos.longitude);
    final c = RiskService.instance._cache[GeoHash.encode(pos.latitude, pos.longitude, precision: 6)];
    return {'band': c?.band ?? 'unknown', 'dominant_type': c?.dominantType ?? 'none',
            'note': 'Based on community reports, not official data'};
  }
  return {};
};
```
(Add a public `cellAt(lat,lng)` method instead of reading `_cache` directly if you prefer.)

---

## STEP 8 — Real AI route suggestions (risk-aware walking routes)

**How it works:** (1) get up to 3 alternative walking routes from OpenRouteService; (2) get one more route that **avoids** high-report cells using `avoid_polygons`; (3) score each route by sampling points every 50 m and summing cell risk (your existing `scoreRoute`); (4) rank with a user slider "Safer ⇄ Faster".

### 8.1 Get a free key
Sign up at openrouteservice.org → *Dashboard → Request a token*. Run with `--dart-define=ORS_KEY=...`.

### 8.2 `lib/services/routing/ors_service.dart`
```dart
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class OrsRoute {
  OrsRoute(this.label, this.points, this.distanceM, this.durationS);
  final String label;
  final List<LatLng> points;
  final double distanceM;
  final double durationS;
}

class OrsService {
  static const _key = String.fromEnvironment('ORS_KEY');
  static const _base = String.fromEnvironment('ORS_BASE', defaultValue: 'https://api.openrouteservice.org');

  Future<List<OrsRoute>> walk(
    LatLng a,
    LatLng b, {
    bool alternatives = false,
    List<List<LatLng>> avoid = const [],
    String label = 'Route',
  }) async {
    final body = <String, dynamic>{
      'coordinates': [[a.longitude, a.latitude], [b.longitude, b.latitude]],
      'instructions': false,
    };
    if (alternatives) {
      body['alternative_routes'] = {'target_count': 3, 'share_factor': 0.6, 'weight_factor': 1.6};
    }
    if (avoid.isNotEmpty) {
      body['options'] = {
        'avoid_polygons': {
          'type': 'MultiPolygon',
          'coordinates': [
            for (final ring in avoid)
              [[for (final p in ring) [p.longitude, p.latitude]]], // each ring must be closed
          ],
        },
      };
    }
    final res = await http
        .post(
          Uri.parse('$_base/v2/directions/foot-walking/geojson'),
          headers: {'Authorization': _key, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('ORS ${res.statusCode}');
    final features = (jsonDecode(res.body)['features'] as List);
    return [
      for (var i = 0; i < features.length; i++)
        OrsRoute(
          alternatives ? (i == 0 ? 'Fastest' : 'Alternative $i') : label,
          [for (final c in features[i]['geometry']['coordinates'] as List)
            LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())],
          (features[i]['properties']['summary']['distance'] as num).toDouble(),
          (features[i]['properties']['summary']['duration'] as num).toDouble(),
        ),
    ];
  }
}
```
ORS limits to remember: ≤ 3 alternatives, avoid-polygon area ≤ 200 km², extent ≤ 20 km, 2,000 requests/day. Cache results per (from,to) for 10 minutes.

### 8.3 `lib/services/routing/route_planner.dart`
```dart
import 'package:latlong2/latlong.dart';

import '../../core/geo/geohash.dart';
import '../ai/risk_math.dart';
import '../ai/risk_service.dart';
import '../ai/route_score.dart';
import 'ors_service.dart';

class ScoredRoute {
  ScoredRoute(this.route, this.risk, this.utility);
  final OrsRoute route;
  final RouteOptionScore risk;
  double utility;
}

class RoutePlanner {
  final _ors = OrsService();

  List<LatLng> _ring(String hash) {
    final b = GeoHash.decode(hash);
    return [
      LatLng(b.south, b.west), LatLng(b.north, b.west),
      LatLng(b.north, b.east), LatLng(b.south, b.east),
      LatLng(b.south, b.west), // closed
    ];
  }

  /// saferWeight 0 = fastest, 1 = safest.
  Future<List<ScoredRoute>> plan(LatLng from, LatLng to, {double saferWeight = 0.6}) async {
    final mid = LatLng((from.latitude + to.latitude) / 2, (from.longitude + to.longitude) / 2);
    final risk = await RiskService.instance.loadAround(mid.latitude, mid.longitude, radiusKm: 8);
    final hour = DateTime.now().hour;

    final candidates = <OrsRoute>[...await _ors.walk(from, to, alternatives: true)];
    final hot = risk.values.where((c) => c.band == 'high' || c.band == 'moderate').map((c) => _ring(c.geohash)).take(40).toList();
    if (hot.isNotEmpty) {
      try {
        candidates.addAll(await _ors.walk(from, to, avoid: hot, label: 'Avoids high-report areas'));
      } catch (_) {/* the avoid request can fail if the start sits inside a polygon */}
    }

    final scored = [
      for (final r in candidates)
        ScoredRoute(
          r,
          scoreRoute(
            distanceM: r.distanceM,
            durationS: r.durationS,
            points: [for (final p in r.points) (latitude: p.latitude, longitude: p.longitude)],
            cellScoreAt: (lat, lng) => RiskService.instance.scoreAt(lat, lng, hour: hour),
          ),
          0,
        ),
    ];
    final maxRisk = scored.map((s) => s.risk.riskScore).fold<double>(0.0001, (a, b) => a > b ? a : b);
    final minDur = scored.map((s) => s.route.durationS).reduce((a, b) => a < b ? a : b);
    for (final s in scored) {
      final riskN = s.risk.riskScore / maxRisk;                    // 0..1
      final timeN = (s.route.durationS / minDur - 1).clamp(0.0, 1.0); // extra time share
      s.utility = saferWeight * riskN + (1 - saferWeight) * timeN;
    }
    scored.sort((a, b) => a.utility.compareTo(b.utility));
    return scored;
  }
}
```
Fix your existing `scoreRoute`'s `_meters/_sqrt` while you are there: use `dart:math` `sqrt` and `cos(latitude)` for the longitude scale instead of the hand-rolled loop and the constant `0.9`.

### 8.4 Destination search — `lib/services/routing/nominatim_service.dart`
```dart
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class Place {
  Place(this.name, this.point);
  final String name;
  final LatLng point;
}

/// Nominatim policy: identify your app, max 1 request/second, no autocomplete.
/// Call this on "Search" button press, not on every key stroke.
class NominatimService {
  Future<List<Place>> search(String q) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': q, 'format': 'jsonv2', 'countrycodes': 'bd', 'limit': '5', 'accept-language': 'bn,en',
    });
    final res = await http.get(uri, headers: {'User-Agent': 'PasheAchiStudentApp/1.0 (your-email@example.com)'});
    if (res.statusCode != 200) return const [];
    return [
      for (final m in jsonDecode(res.body) as List)
        Place(m['display_name'] as String,
            LatLng(double.parse(m['lat'] as String), double.parse(m['lon'] as String))),
    ];
  }
}
```

### 8.5 Rewrite `safe_route_screen.dart` (core of the screen)
```dart
class _SafeRouteScreenState extends State<SafeRouteScreen> {
  final _q = TextEditingController();
  final _map = MapController();
  List<Place> _results = [];
  List<ScoredRoute> _routes = [];
  LatLng? _from;
  double _safer = 0.6;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Geolocator.getCurrentPosition().then((p) {
      if (mounted) setState(() => _from = LatLng(p.latitude, p.longitude));
    });
  }

  Future<void> _search() async {
    setState(() { _busy = true; _error = null; });
    _results = await NominatimService().search(_q.text.trim());
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _plan(Place to) async {
    if (_from == null) return;
    setState(() { _busy = true; _error = null; _results = []; });
    try {
      final r = await RoutePlanner().plan(_from!, to.point, saferWeight: _safer);
      if (!mounted) return;
      setState(() => _routes = r);
      if (r.isNotEmpty) _map.fitCamera(CameraFit.coordinates(coordinates: r.first.route.points, padding: const EdgeInsets.all(40)));
    } catch (_) {
      if (mounted) setState(() => _error = 'Routing is unavailable right now. Check your connection or key.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Color _color(RiskBand b) => switch (b) {
        RiskBand.unknown => Colors.grey,
        RiskBand.few => Colors.lightGreenAccent,
        RiskBand.moderate => Colors.orange,
        RiskBand.high => Colors.redAccent,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Safer route')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Expanded(child: TextField(controller: _q, decoration: const InputDecoration(hintText: 'Where to? (e.g. Rajshahi Medical College)'), onSubmitted: (_) => _search())),
            IconButton(onPressed: _busy ? null : _search, icon: const Icon(Icons.search)),
          ]),
        ),
        for (final p in _results) ListTile(title: Text(p.name, maxLines: 2), onTap: () => _plan(p)),
        Row(children: [
          const Padding(padding: EdgeInsets.only(left: 12), child: Text('Faster')),
          Expanded(child: Slider(value: _safer, onChanged: (v) => setState(() => _safer = v))),
          const Padding(padding: EdgeInsets.only(right: 12), child: Text('Safer')),
        ]),
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!)),
        Expanded(
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(initialCenter: _from ?? const LatLng(24.3636, 88.6241), initialZoom: 13),
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.pashe_achi_app_project'),
              PolylineLayer(polylines: [
                for (var i = _routes.length - 1; i >= 0; i--)
                  Polyline(points: _routes[i].route.points, strokeWidth: i == 0 ? 6 : 3, color: _color(_routes[i].risk.band).withValues(alpha: i == 0 ? 1 : 0.5)),
              ]),
            ],
          ),
        ),
        SizedBox(
          height: 150,
          child: ListView(children: [
            for (var i = 0; i < _routes.length; i++)
              ListTile(
                leading: Icon(i == 0 ? Icons.verified : Icons.alt_route),
                title: Text('${_routes[i].route.label}${i == 0 ? ' (recommended)' : ''}'),
                subtitle: Text('${(_routes[i].route.durationS / 60).round()} min · ${(_routes[i].route.distanceM / 1000).toStringAsFixed(1)} km · ${riskLabel(_routes[i].risk.band)}'),
              ),
            const Padding(padding: EdgeInsets.all(8), child: Text('Suggestions use community reports. They are not a promise of safety.')),
          ]),
        ),
      ]),
    );
  }
}
```
**Check:** pick a destination 2–3 km away; you should see 2–4 routes in different colors; moving the slider to *Safer* should change the recommended route when a hotspot lies on the fastest path (use the demo data from Step 6.4).

### 8.6 Optional: hide the ORS key with a free Cloudflare Worker
Anyone can extract a key from an APK. A tiny proxy lets you add your own per-day cap:
```js
// worker.js (Cloudflare Workers free)
export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (!url.pathname.startsWith('/v2/directions/foot-walking')) return new Response('no', { status: 404 });
    return fetch('https://api.openrouteservice.org' + url.pathname, {
      method: 'POST',
      headers: { Authorization: env.ORS_KEY, 'Content-Type': 'application/json' },
      body: await req.text(),
    });
  },
};
```
Then run with `--dart-define=ORS_BASE=https://your-worker.workers.dev --dart-define=ORS_KEY=unused`.

---

## STEP 9 — Safe havens (police / hospital / fire station / pharmacy)

### `lib/services/routing/safe_places_service.dart`
```dart
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/geo/haversine.dart';

class SafePlace {
  SafePlace(this.name, this.lat, this.lng, this.distanceM, this.kind);
  final String name;
  final double lat, lng, distanceM;
  final String kind;
}

class SafePlacesService {
  static final Map<String, List<SafePlace>> _cache = {};
  static final Map<String, DateTime> _at = {};

  static const _tags = {
    'police': ['amenity', 'police'],
    'hospital': ['amenity', 'hospital'],
    'fire_station': ['amenity', 'fire_station'],
    'pharmacy': ['amenity', 'pharmacy'],
  };

  Future<List<SafePlace>> nearest(double lat, double lng, String kind, {int radiusM = 4000}) async {
    final key = '$kind:${lat.toStringAsFixed(2)}:${lng.toStringAsFixed(2)}';
    if (_cache[key] != null && DateTime.now().difference(_at[key]!) < const Duration(minutes: 15)) {
      return _cache[key]!;
    }
    final t = _tags[kind] ?? _tags['police']!;
    final q = '[out:json][timeout:15];('
        'node["${t[0]}"="${t[1]}"](around:$radiusM,$lat,$lng);'
        'way["${t[0]}"="${t[1]}"](around:$radiusM,$lat,$lng););out center 25;';
    final res = await http
        .post(Uri.parse('https://overpass-api.de/api/interpreter'), body: {'data': q},
            headers: {'User-Agent': 'PasheAchiStudentApp/1.0'})
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return const [];
    final out = <SafePlace>[];
    for (final e in jsonDecode(res.body)['elements'] as List) {
      final la = (e['lat'] ?? e['center']?['lat']) as num?;
      final lo = (e['lon'] ?? e['center']?['lon']) as num?;
      if (la == null || lo == null) continue;
      final name = (e['tags']?['name:en'] ?? e['tags']?['name'] ?? kind.replaceAll('_', ' ')) as String;
      out.add(SafePlace(name, la.toDouble(), lo.toDouble(),
          haversineKm(lat, lng, la.toDouble(), lo.toDouble()) * 1000, kind));
    }
    out.sort((a, b) => a.distanceM.compareTo(b.distanceM));
    _cache[key] = out;
    _at[key] = DateTime.now();
    return out;
  }
}
```
Add a **"Nearest help"** card on Home with four buttons (Police / Hospital / Fire / Pharmacy). Tapping opens `SafeRouteScreen` pre-filled with the place as destination. OSM coverage in small towns can be incomplete, so always show "Call 999" beside it.

---

## STEP 10 — Hazard Radar: lightning, flood, earthquake (very Bangladesh-specific)

### 10.1 In the app (no key needed) — `lib/services/hazard_service.dart`
```dart
import 'dart:convert';

import 'package:http/http.dart' as http;

class Hazard {
  Hazard(this.title, this.detail, this.level);
  final String title, detail;
  final int level; // 1 info, 2 caution, 3 warning
}

class HazardService {
  Future<List<Hazard>> check(double lat, double lng) async {
    final out = <Hazard>[];
    try {
      final w = await http.get(Uri.parse('https://api.open-meteo.com/v1/forecast'
          '?latitude=$lat&longitude=$lng&hourly=weather_code,precipitation,wind_gusts_10m'
          '&forecast_hours=6&timezone=Asia%2FDhaka')).timeout(const Duration(seconds: 12));
      final h = jsonDecode(w.body)['hourly'] as Map<String, dynamic>;
      final codes = (h['weather_code'] as List).cast<num>();
      if (codes.take(3).any((c) => c == 95 || c == 96 || c == 99)) {
        out.add(Hazard('Thunderstorm / lightning likely soon',
            'Go into a solid building. Stay away from open fields, trees, tall poles and water. Avoid using a phone charger plugged into the wall.', 3));
      }
      final gust = (h['wind_gusts_10m'] as List).cast<num>().fold<num>(0, (a, b) => a > b ? a : b);
      if (gust > 60) out.add(Hazard('Strong wind gusts', 'Gusts up to ${gust.round()} km/h expected. Secure loose items; avoid riverbanks and boats.', 2));
    } catch (_) {}
    try {
      final since = DateTime.now().toUtc().subtract(const Duration(hours: 24)).toIso8601String();
      final q = await http.get(Uri.parse('https://earthquake.usgs.gov/fdsnws/event/1/query?format=geojson'
          '&latitude=$lat&longitude=$lng&maxradiuskm=300&minmagnitude=4&starttime=$since'))
          .timeout(const Duration(seconds: 12));
      final feats = jsonDecode(q.body)['features'] as List;
      if (feats.isNotEmpty) {
        final m = (feats.first['properties']['mag'] as num).toDouble();
        out.add(Hazard('Earthquake M${m.toStringAsFixed(1)} nearby in the last 24 h',
            'Be alert for aftershocks. Drop, cover, hold on. Stay away from damaged buildings.', 2));
      }
    } catch (_) {}
    return out;
  }
}
```
Show results as a "Hazard Radar" card on Home. Use the Open-Meteo Flood API (`https://flood-api.open-meteo.com/v1/flood?latitude=..&longitude=..&daily=river_discharge`) the same way for river-flood trend if you want a flood card. Thunderstorm codes 95/96/99 are the standard WMO codes.

### 10.2 Free server push (FCM topics from GitHub Actions)
FCM is free on Spark; Actions can send it. `ml/pipeline/hazard_push.py`:
```python
import os, json, requests, datetime as dt
import firebase_admin
from firebase_admin import credentials, firestore, messaging

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()
DIV = {'dhaka': (23.81, 90.41), 'rajshahi': (24.37, 88.60), 'khulna': (22.82, 89.55),
       'chattogram': (22.36, 91.78), 'sylhet': (24.90, 91.87), 'barishal': (22.70, 90.37),
       'rangpur': (25.74, 89.25), 'mymensingh': (24.75, 90.40)}
now = dt.datetime.now(dt.timezone.utc)

for name, (lat, lon) in DIV.items():
    r = requests.get('https://api.open-meteo.com/v1/forecast', timeout=20, params={
        'latitude': lat, 'longitude': lon, 'hourly': 'weather_code', 'forecast_hours': 4,
        'timezone': 'Asia/Dhaka'}).json()
    if not any(c in (95, 96, 99) for c in r['hourly']['weather_code'][:3]):
        continue
    ref = db.collection('hazard_state').document(name)
    last = ref.get().to_dict() or {}
    if last.get('sentAt') and (now - last['sentAt']).total_seconds() < 6 * 3600:
        continue                                              # cooldown
    messaging.send(messaging.Message(
        topic=f'hazard_{name}',
        notification=messaging.Notification(
            title='⚡ Lightning risk in the next hours',
            body='Go indoors. Avoid open fields, trees and water. / বজ্রপাতের ঝুঁকি: নিরাপদ ভবনে থাকুন।'),
        android=messaging.AndroidConfig(priority='high')))
    ref.set({'sentAt': firestore.SERVER_TIMESTAMP})
```
Workflow `.github/workflows/hazard.yml` with `cron: '0 * * * *'` (hourly). In the app, after location is known, subscribe the user to the nearest division topic (you already have `NotificationService.subscribeToTopic`):
```dart
await NotificationService.subscribeToTopic('hazard_rajshahi'); // compute nearest division with haversineKm
```
Add a Settings switch "Weather hazard alerts" that unsubscribes.

---

## STEP 11 — Safe Walk with anomaly detection

Turns your "check-in walk" switch into a real feature: if you leave the planned route, stop for too long, or are much slower than expected, the app asks "Are you OK?" and then starts the SOS flow.

### `lib/services/ai/safe_walk_monitor.dart`
```dart
import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum WalkAnomaly { offRoute, stopped, tooSlow }

class SafeWalkMonitor {
  SafeWalkMonitor({
    required this.route,
    required this.expectedSeconds,
    required this.onAnomaly,
    this.offRouteMeters = 150,
    this.stopSeconds = 180,
  });

  final List<LatLng> route;
  final double expectedSeconds;
  final void Function(WalkAnomaly reason) onAnomaly;
  final double offRouteMeters;
  final int stopSeconds;

  StreamSubscription<Position>? _sub;
  final _started = DateTime.now();
  DateTime _lastMoved = DateTime.now();
  Position? _last;
  bool _fired = false;

  void start() {
    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10),
    ).listen(_onPos);
    Timer.periodic(const Duration(seconds: 15), (t) {
      if (_fired) return t.cancel();
      if (DateTime.now().difference(_lastMoved).inSeconds > stopSeconds) _fire(WalkAnomaly.stopped);
      if (DateTime.now().difference(_started).inSeconds > expectedSeconds * 1.5) _fire(WalkAnomaly.tooSlow);
    });
  }

  void _onPos(Position p) {
    if (_last == null || Geolocator.distanceBetween(_last!.latitude, _last!.longitude, p.latitude, p.longitude) > 8) {
      _lastMoved = DateTime.now();
    }
    _last = p;
    if (_distanceToRoute(LatLng(p.latitude, p.longitude)) > offRouteMeters) _fire(WalkAnomaly.offRoute);
  }

  void _fire(WalkAnomaly a) {
    if (_fired) return;
    _fired = true; // one prompt per walk; the UI can restart after "I'm OK"
    onAnomaly(a);
  }

  void stop() { _sub?.cancel(); _fired = true; }

  double _distanceToRoute(LatLng p) {
    var best = double.infinity;
    for (var i = 0; i < route.length - 1; i++) {
      best = math.min(best, _pointToSegmentM(p, route[i], route[i + 1]));
    }
    return best;
  }

  double _pointToSegmentM(LatLng p, LatLng a, LatLng b) {
    const mPerDegLat = 111320.0;
    final mPerDegLng = 111320.0 * math.cos(p.latitude * math.pi / 180);
    final ax = (a.longitude - p.longitude) * mPerDegLng, ay = (a.latitude - p.latitude) * mPerDegLat;
    final bx = (b.longitude - p.longitude) * mPerDegLng, by = (b.latitude - p.latitude) * mPerDegLat;
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
    final cx = ax + t * dx, cy = ay + t * dy;
    return math.sqrt(cx * cx + cy * cy);
  }
}
```
When `onAnomaly` fires, show a full-screen dialog "Are you OK? Sending SOS in 20 s" with big **I'm OK** and **Send SOS now** buttons; on timeout call the same function your `SosScreen` uses, then open `NotifyContactsScreen`. All anomaly rules are explainable ("you left the planned route by 210 m"), which is good for the report.

---

## STEP 12 — Bonus: Bangladesh scam checker (fast to build, very useful)

```dart
Future<Map<String, dynamic>?> checkScam(String message) async {
  try {
    final model = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-2.5-flash-lite',
      systemInstruction: Content.system(
        'You detect scams common in Bangladesh: mobile-money (bKash, Nagad, Rocket) PIN/OTP requests, '
        '"sent money by mistake, please return" tricks, fake prize/lottery, fake job or visa offers, '
        'fake government/NID/electricity-bill messages, fake bank or delivery links. '
        'Never ask the user for PIN/OTP. Reply JSON only: '
        '{"verdict":"scam|suspicious|likely_ok","reasons":["<=3 short reasons"],"advice":"1-2 short lines","language":"bn|en"}. '
        'Write reasons and advice in the same language as the message.'),
      generationConfig: GenerationConfig(responseMimeType: 'application/json', maxOutputTokens: 250, temperature: 0.2),
    );
    final res = await model.generateContent([Content.text(message)]).timeout(const Duration(seconds: 15));
    return jsonDecode(res.text ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}
```
UI: one text box + "Check" + verdict card (green/orange/red + reasons + advice). Remind users: never share PIN/OTP; report to the provider helpline. Do not store the message.

---

## STEP 13 — Evaluation chapter (what makes it a project, not an app)

Create `docs/EVALUATION.md` and put real numbers in it.

| Component | Metric | How to measure |
|---|---|---|
| Alert classifier | Macro-F1, per-class precision/recall, confusion matrix on **handwritten** test set | Step 3 script |
| Cascade ablation | Rules only vs ML only vs ML+rules vs Gemini zero-shot (on 50 handwritten examples) | Table of F1 and latency |
| Gesture model | Leave-one-person-out confusion matrix; **false triggers per hour** on `other` data; time-to-trigger | Step 4 |
| Risk map | Back-test: hide the last 14 days, check whether top-decile cells contain more future alerts than random (hit-rate / PAI) | Python in Colab with demo or real data |
| Routing | % of routes with ≥ 1 high-risk cell avoided; extra minutes (median); runtime | log in Step 8 |
| Chatbot | 30 test questions (Bangla/English/Banglish): answer correctness, number grounding pass rate, refusal correctness, fallback rate | spreadsheet |
| Usability | SUS questionnaire with 15–20 classmates/family, task-completion time for SOS and "find nearest hospital" | Google Forms |
| Cost/latency | Average response time, % requests served by each tier | counters in app |

**Report structure:** Problem and Bangladesh context → related work (SOS apps, crowd-sourced safety maps, human-activity recognition) → system architecture (Mermaid diagram) → data (and its limits) → models → evaluation → ethics → limitations → future work.

**Be upfront about:**
* Synthetic training/demo data and how you separated it from handwritten test data.
* Community reports are biased (more reports where more people use the app). The map shows reports, not crime.
* The free Gemini tier is shared by all users, can be rate-limited, and may use prompts to improve Google products; you send no personal data.
* The app complements 999; it does not replace emergency services.
* Gesture detection works while the app process is alive; true background operation needs a foreground service.
* No demographic fields are used in any model; no face recognition; no audio recording.

**Demo script (5 minutes):** (1) type a Banglish description → model suggests type/severity; (2) shake pattern → confirm countdown; (3) show heatmap changing with the Night chip; (4) plan a route with the Safer slider; (5) ask the Bangla voice assistant "kachhe hospital kothay?" → button → route; (6) show the lightning alert and the scam checker; (7) show the evaluation tables.

---

## Build order (about 4 weeks part-time)

| Week | Do | Done when |
|---|---|---|
| 1 | Step 3.2 data collection + Step 1 + Step 2 | Chatbot answers, offline fallback works, dataset ≥ 640 rows |
| 2 | Step 3 (train + Dart + parity test) + Step 6 (Actions + demo seed) + Step 7 | Cascade live; `risk_cells` updating; map screen reads it |
| 3 | Step 8 + Step 9 + Step 4 (record + train) | Real routes, safe havens, gesture model loaded |
| 4 | Steps 5, 10, 11, 12 as time allows + Step 13 | Evaluation tables and demo ready |

## Pasting a step into Cursor
> Read PASHE_ACHI_FREE_AI_GUIDE.md. Implement **Step N** exactly as written, adapting file/controller names to the repo. Do not change unrelated code. Keep every AI feature behind `AiConsent`/`FeatureFlags` with a graceful fallback. Run `flutter analyze` and `flutter test` and fix issues you introduced. Report the files you changed.

## Things to double-check yourself
* Model names (`gemini-2.5-flash-lite`) and free-tier limits change; confirm in the Firebase AI Logic docs and AI Studio before you demo.
* The `firebase_ai` API surface shifts between versions; if a class name differs, follow the package changelog (the flow in Step 2 stays the same).
* Restrict your Google Maps key in Google Cloud Console and rotate the one that was previously committed.
* Keep `FIREBASE_SA` only in GitHub Secrets; if it ever leaks, delete the key in the Firebase console immediately.
