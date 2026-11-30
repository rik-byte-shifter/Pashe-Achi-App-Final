# Pashe Achi — Women's Safety Module (Harassment, Assault, Rape): Design + Code

Free tools only (Firebase Spark, GitHub Actions, on-device ML). This guide extends `PASHE_ACHI_FREE_AI_GUIDE.md`; it reuses `RiskService`, `RoutePlanner`, `SafeWalkMonitor`, `GeminiAssistant`, `brain.py` and the GitHub Actions setup from there.

---

## 0. Principles (read before coding)

**What an app can and cannot do.** An app cannot stop a determined offender. It can (1) reduce exposure on a route or at a time, (2) alert a trusted network earlier, (3) deter by making help visible, (4) get help faster, (5) preserve evidence, (6) guide a survivor to real services, and (7) reveal hotspots for advocacy. Say this plainly in your report and never claim the app "prevents rape".

**Design rules (trauma-informed):**
1. **No victim-blaming language.** Never write "don't go out at night". Say "this route has fewer reports". Responsibility lies with the offender.
2. **The survivor chooses.** The app never reports to police, shares evidence or contacts anyone without an explicit action.
3. **Safety of the user from the people around her.** Abusers and stalkers check phones. Provide disguise, quick exit, a duress code, and neutral lock-screen notifications.
4. **Privacy by default.** Collect no identity for support flows. Keep evidence and reports on-device unless the user exports them.
5. **Deterministic first, LLM second.** For crisis guidance use a fixed, reviewed decision tree. The LLM is an optional, tightly-guarded helper, never the source of safety instructions.
6. **Don't broadcast a woman's exact location to strangers.** Exact location goes only to her trusted circle; strangers get an approximate area.
7. **Verify every service fact.** Numbers, centres and legal statements must come from official sources, with a "last verified" date in your KB.

**Service facts I could confirm from public sources (re-verify before you ship):**
* **999** — national emergency number.
* **109** — national helpline for violence against women and children, described as 24-hour and toll-free, with referral to legal, psychosocial and health support.
* **One-Stop Crisis Centres (OCCs)** — hospital-based centres (medical college hospitals; government plans to cover all public medical colleges, so the list changes). Keep a bundled list with source + date and tell users to call 109 to confirm the nearest one.
* **Police Cyber Support for Women** — a police unit for online harassment/blackmail. Confirm its current contact channel from an official source before adding it.

I deliberately do **not** put phone numbers or addresses beyond 999/109 in the code. Fill the KB from official sources.

---

## 1. Situations and what the app does

| Situation | Before | During | After |
|---|---|---|---|
| Street harassment / stalking / "being followed" | Harassment layer, route choice, Safe Walk, trusted circle | Fake call, siren, discreet SOS, live share | Report, evidence vault |
| Public transport / CNG / ride-share | Ride check-in (vehicle photo, live share, deviation alerts) | Discreet SOS, live share to circle | Report with route/time |
| Campus / workplace | Awareness, complaint guidance | Discreet SOS | GD/complaint draft, evidence |
| Online harassment / blackmail | Cyber helper, safety tips | — | Evidence capture, helpline, police cyber unit |
| Domestic / controlling partner | App disguise, duress PIN, quick exit | Silent SOS | Support mode |
| Assault happening now | Calculator disguise + duress code, scream detection (opt-in) | SOS, live share, siren | Support mode, nearest OCC, evidence |
| Sexual assault just happened / earlier | — | — | Support mode (decision tree), OCC finder, evidence vault, report builder, follow-up check-in |

---

## 2. Feature list (★ = recommended)

| # | Feature | Tech | Effort |
|---|---|---|---|
| W1 ★ | Women Safety Hub (one entry point, calm UI) | Flutter | S |
| W2 ★ | Quick Exit + decoy screen + hidden recents + neutral notifications | Flutter, Android flag | S |
| W3 ★ | Calculator disguise + unlock PIN + **duress PIN** (opens harmless screen and sends silent SOS) | Flutter | M |
| W4 ★ | Fake incoming call | Flutter | S |
| W5 | Loud siren + flashlight strobe | audioplayers, torch | S |
| W6 ★ | Trusted Circle (QR invite, no phone numbers shared) | Firestore + rules | M |
| W7 ★ | Live location share to the circle | Firestore | M |
| W8 ★ | Check-in timer with **server-side escalation** (GitHub Actions) and duress-cancel | Firestore + Actions + FCM | M |
| W9 | Ride check-in | reuse W7 + `SafeWalkMonitor` + ORS | M |
| W10 ★ | Harassment hotspot layer + women-aware routing + lit-road bonus | brain.py + Overpass | M |
| W11 ★ | Evidence vault (encrypted, hashed, tamper-evident chain) | `encrypt`, `crypto` | M |
| W12 ★ | Support mode: decision tree + OCC finder + calm assistant | Dart, Overpass | M |
| W13 | Offline incident statement (GD draft) PDF | `printing` | S |
| W14 | Cyber-harassment helper (threat triage) | classifier + Gemini | S |
| W15 | Scream / shout detection (opt-in, on-device) | YAMNet TFLite | L |
| W16 ★ | Privacy-safe SOS broadcast (fuzzed location for strangers) | Dart | S |
| W17 | Anonymous reports + anti-misuse | rules | M |
| W18 ★ | Evaluation + ethics for the module | study design | M |

---

## 3. Packages and permissions

```bash
flutter pub add qr_flutter mobile_scanner flutter_secure_storage math_expressions torch_light \
  record crypto encrypt printing timezone
flutter pub get
```
`AndroidManifest.xml`:
```xml
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.RECORD_AUDIO"/>
<uses-permission android:name="android.permission.VIBRATE"/>
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
```
Assets: `assets/audio/ringtone.mp3`, `assets/audio/siren.mp3` (use free-licence sounds), `assets/kb/occ.json`, `assets/ml/yamnet.tflite`, `assets/ml/yamnet_class_map.csv` (only for W15).

---

## W1 — Women Safety Hub

One screen, large buttons, calm colors. Add a card on Home that opens it.

```dart
// lib/views/women/women_safety_hub.dart
import 'package:flutter/material.dart';

class WomenSafetyHub extends StatelessWidget {
  const WomenSafetyHub({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String, Widget Function())>[
      (Icons.sos, 'Discreet SOS', 'Silent alert to your circle', () => const SosScreen()),
      (Icons.phone_in_talk, 'Fake call', 'Leave a situation naturally', () => const FakeCallSetup()),
      (Icons.share_location, 'Share my trip', 'Live location to trusted people', () => const LiveShareScreen()),
      (Icons.timer, 'Check-in timer', 'Alert if I don\'t arrive', () => const CheckInScreen()),
      (Icons.alt_route, 'Safer route', 'Fewer harassment reports, better lit', () => const SafeRouteScreen()),
      (Icons.lock, 'Evidence vault', 'Private, encrypted, tamper-evident', () => const EvidenceVaultScreen()),
      (Icons.favorite, 'I need support', 'Calm, step-by-step help', () => const SupportScreen()),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Women Safety'),
        actions: [
          IconButton(
            tooltip: 'Quick exit',
            icon: const Icon(Icons.close),
            onPressed: () => QuickExit.trigger(context),
          ),
        ],
      ),
      body: GridView.count(
        crossAxisCount: 2, padding: const EdgeInsets.all(16),
        mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.05,
        children: [
          for (final (icon, title, sub, page) in items)
            Card(
              child: InkWell(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, size: 36), const SizedBox(height: 8),
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                    Text(sub, style: const TextStyle(fontSize: 12), textAlign: TextAlign.center),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
```
Put a persistent **"Quick exit"** (✕) on every women-module screen.

---

## W2 — Quick Exit, decoy screen, hidden recents

### 2.1 Quick exit and decoy
```dart
// lib/views/women/quick_exit.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class QuickExit {
  /// Replace the whole navigation stack with a harmless screen; optionally close the app.
  static Future<void> trigger(BuildContext context, {bool closeApp = false}) async {
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DecoyWeatherScreen()), (_) => false);
    if (closeApp) await SystemNavigator.pop();
  }
}

class DecoyWeatherScreen extends StatelessWidget {
  const DecoyWeatherScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: Color(0xFF1E3A5F),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.wb_cloudy, color: Colors.white, size: 72),
            SizedBox(height: 12),
            Text('31°C', style: TextStyle(color: Colors.white, fontSize: 56)),
            Text('Partly cloudy', style: TextStyle(color: Colors.white70, fontSize: 18)),
          ]),
        ),
      );
}
```
Make the decoy *useful-looking* (a real weather screen using Open-Meteo from the guide's `HazardService`) so it is not suspicious.

### 2.2 Hide the app preview in Recents and block screenshots (Android)
`android/app/src/main/kotlin/.../MainActivity.kt`:
```kotlin
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pashe/privacy")
            .setMethodCallHandler { call, result ->
                if (call.method == "secure") {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else result.notImplemented()
            }
    }
}
```
Dart:
```dart
const _ch = MethodChannel('pashe/privacy');
Future<void> setSecureScreen(bool on) => _ch.invokeMethod('secure', {'on': on});
```
Call `setSecureScreen(true)` in `initState` of every women-module screen and `false` in `dispose` (or leave on globally behind a "Privacy mode" setting).

### 2.3 Neutral notifications
For any alert that could appear on a lock screen, use a **generic title** ("Reminder") and put details in the app. Add a setting "Hide details on lock screen" and in your notification code set `visibility: NotificationVisibility.secret` for private channels.

---

## W3 — Calculator disguise + duress PIN

The app opens as a working calculator. Entering the **unlock PIN** then `=` opens the real app. Entering the **duress PIN** opens a harmless screen *and silently sends an SOS*. This helps when someone forces the user to "unlock" the app.

```dart
// lib/views/women/calculator_disguise.dart
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:math_expressions/math_expressions.dart';

class PinStore {
  static const _s = FlutterSecureStorage();
  static String _h(String code, String salt) => sha256.convert(utf8.encode('$salt:$code')).toString();

  static Future<void> setPins({required String unlock, required String duress}) async {
    assert(unlock != duress);
    final salt = base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
    await _s.write(key: 'pin_salt', value: salt);
    await _s.write(key: 'pin_unlock', value: _h(unlock, salt));
    await _s.write(key: 'pin_duress', value: _h(duress, salt));
  }

  static Future<bool> enabled() async => (await _s.read(key: 'pin_unlock')) != null;

  /// returns 'unlock' | 'duress' | null
  static Future<String?> check(String code) async {
    final salt = await _s.read(key: 'pin_salt') ?? '';
    final h = _h(code, salt);
    if (h == await _s.read(key: 'pin_unlock')) return 'unlock';
    if (h == await _s.read(key: 'pin_duress')) return 'duress';
    return null;
  }
}

class CalculatorDisguise extends StatefulWidget {
  const CalculatorDisguise({super.key, required this.onUnlock, required this.onDuress});
  final VoidCallback onUnlock;
  /// Must send the silent SOS (the same routine your triple-shake branch uses) then show a decoy.
  final Future<void> Function() onDuress;
  @override
  State<CalculatorDisguise> createState() => _CalculatorDisguiseState();
}

class _CalculatorDisguiseState extends State<CalculatorDisguise> {
  String _expr = '';
  String _display = '0';

  Future<void> _equals() async {
    final mode = await PinStore.check(_expr);
    if (mode == 'unlock') { widget.onUnlock(); return; }
    if (mode == 'duress') { await widget.onDuress(); return; }
    try {
      final e = Parser().parse(_expr.replaceAll('×', '*').replaceAll('÷', '/'));
      final v = e.evaluate(EvaluationType.REAL, ContextModel()) as double;
      setState(() {
        _display = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(4);
        _expr = '';
      });
    } catch (_) {
      setState(() { _display = 'Error'; _expr = ''; });
    }
  }

  void _tap(String k) {
    if (k == 'C') return setState(() { _expr = ''; _display = '0'; });
    if (k == '=') { _equals(); return; }
    setState(() { _expr += k; _display = _expr; });
  }

  @override
  Widget build(BuildContext context) {
    const keys = ['7','8','9','÷','4','5','6','×','1','2','3','-','C','0','=','+'];
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Container(
              alignment: Alignment.bottomRight, padding: const EdgeInsets.all(24),
              child: Text(_display, style: const TextStyle(color: Colors.white, fontSize: 56), maxLines: 1),
            ),
          ),
          GridView.count(
            crossAxisCount: 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12), mainAxisSpacing: 10, crossAxisSpacing: 10,
            children: [
              for (final k in keys)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(shape: const CircleBorder(),
                      backgroundColor: '÷×-+='.contains(k) ? Colors.orange : Colors.grey[850]),
                  onPressed: () => _tap(k),
                  child: Text(k, style: const TextStyle(fontSize: 26, color: Colors.white)),
                ),
            ],
          ),
        ]),
      ),
    );
  }
}
```
**Wire it in `main.dart`:**
```dart
home: FutureBuilder<bool>(
  future: PinStore.enabled(),
  builder: (c, s) => s.data == true
      ? CalculatorDisguise(
          onUnlock: () => Navigator.of(c).pushReplacement(MaterialPageRoute(builder: (_) => const AuthGate())),
          onDuress: () async {
            await StealthSosService.instance.sendSilentSos(); // use your existing send routine
            if (c.mounted) Navigator.of(c).pushReplacement(MaterialPageRoute(builder: (_) => const DecoyWeatherScreen()));
          },
        )
      : const AuthGate(), // your current start screen
),
```
**Setup screen:** two numeric fields (4–6 digits, must differ) → `PinStore.setPins`. Explain in plain words: "If someone forces you to open the app, type your *second* code."

**Honest limits:** the launcher icon and name are still "Pashe Achi". To also disguise those, add an Android `activity-alias` with a different label/icon and enable it with `PackageManager.setComponentEnabledSetting` (needs a small native channel). Mention this as optional/future work.

---

## W4 — Fake incoming call

```dart
// lib/views/women/fake_call.dart
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class FakeCall {
  /// Call after the user picks a delay. Works while the app is open.
  static void scheduleIn(BuildContext context, Duration d, {String name = 'Ammu'}) {
    Timer(d, () {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true)
          .push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => FakeCallScreen(callerName: name)));
    });
  }
}

class FakeCallScreen extends StatefulWidget {
  const FakeCallScreen({super.key, required this.callerName});
  final String callerName;
  @override
  State<FakeCallScreen> createState() => _FakeCallScreenState();
}

class _FakeCallScreenState extends State<FakeCallScreen> {
  final _player = AudioPlayer();
  Timer? _clock, _buzz;
  bool _answered = false;
  int _sec = 0;

  @override
  void initState() {
    super.initState();
    _player.setReleaseMode(ReleaseMode.loop);
    _player.play(AssetSource('audio/ringtone.mp3'));
    _buzz = Timer.periodic(const Duration(seconds: 1), (_) => HapticFeedback.vibrate());
  }

  void _answer() {
    _player.stop(); _buzz?.cancel();
    setState(() => _answered = true);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _sec++));
  }

  void _end() { Navigator.of(context).pop(); }

  @override
  void dispose() { _player.dispose(); _clock?.cancel(); _buzz?.cancel(); super.dispose(); }

  String get _time => '${(_sec ~/ 60).toString().padLeft(2, '0')}:${(_sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF101820),
        body: SafeArea(
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Column(children: [
              const SizedBox(height: 80),
              const CircleAvatar(radius: 48, child: Icon(Icons.person, size: 56)),
              const SizedBox(height: 16),
              Text(widget.callerName, style: const TextStyle(color: Colors.white, fontSize: 32)),
              Text(_answered ? _time : 'Incoming call…', style: const TextStyle(color: Colors.white70)),
            ]),
            Padding(
              padding: const EdgeInsets.only(bottom: 56),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                FloatingActionButton(heroTag: 'end', backgroundColor: Colors.red, onPressed: _end, child: const Icon(Icons.call_end)),
                if (!_answered)
                  FloatingActionButton(heroTag: 'ans', backgroundColor: Colors.green, onPressed: _answer, child: const Icon(Icons.call)),
              ]),
            ),
          ]),
        ),
      );
}
```
Setup screen: caller name (saved in `SharedPreferences`), delay chips (5 s / 30 s / 2 min). Optional: let the user record a short voice clip (a friend's voice) with `record` and play it after answering so the call sounds real.

---

## W5 — Siren and flashlight strobe

```dart
import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:torch_light/torch_light.dart';

class SirenService {
  final _p = AudioPlayer();
  Timer? _strobe;
  bool on = false;

  Future<void> start() async {
    on = true;
    await _p.setReleaseMode(ReleaseMode.loop);
    await _p.setVolume(1.0);
    await _p.play(AssetSource('audio/siren.mp3'));
    var lit = false;
    _strobe = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      try { lit ? await TorchLight.disableTorch() : await TorchLight.enableTorch(); lit = !lit; } catch (_) {}
    });
  }

  Future<void> stop() async {
    on = false;
    _strobe?.cancel();
    await _p.stop();
    try { await TorchLight.disableTorch(); } catch (_) {}
  }
}
```
A loud alarm can deter or escalate; make it the user's choice and never start it automatically.

---

## W6 — Trusted Circle (QR invite, no phone numbers shared)

Why: the SOS must reach specific people reliably, with exact location, without strangers.

**Rules** (add to `firestore.rules`; adapt helper names to yours):
```
match /users/{uid}/invites/{nonce} {
  allow create, delete: if request.auth != null && request.auth.uid == uid;
  allow read: if false;
}
match /circle_links/{id} {
  allow read: if request.auth != null &&
    (resource.data.ownerUid == request.auth.uid || resource.data.memberUid == request.auth.uid);
  allow create: if request.auth != null
    && request.resource.data.memberUid == request.auth.uid
    && request.resource.data.keys().hasOnly(['ownerUid', 'memberUid', 'nonce', 'createdAt'])
    && id == request.resource.data.ownerUid + '_' + request.auth.uid
    && exists(/databases/$(database)/documents/users/$(request.resource.data.ownerUid)/invites/$(request.resource.data.nonce))
    && get(/databases/$(database)/documents/users/$(request.resource.data.ownerUid)/invites/$(request.resource.data.nonce)).data.expiresAt > request.time;
  allow delete: if request.auth != null &&
    (resource.data.ownerUid == request.auth.uid || resource.data.memberUid == request.auth.uid);
}
```

**Owner shows a QR:**
```dart
final nonce = FirebaseFirestore.instance.collection('_').doc().id;
await FirebaseFirestore.instance.collection('users').doc(uid).collection('invites').doc(nonce).set({
  'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(minutes: 10))),
});
// show: QrImageView(data: 'pashe-circle:$uid:$nonce', size: 220)
```
**Member scans:**
```dart
MobileScanner(onDetect: (cap) async {
  final raw = cap.barcodes.first.rawValue ?? '';
  if (!raw.startsWith('pashe-circle:')) return;
  final parts = raw.split(':');
  final owner = parts[1], nonce = parts[2];
  final me = FirebaseAuth.instance.currentUser!.uid;
  await FirebaseFirestore.instance.collection('circle_links').doc('${owner}_$me').set({
    'ownerUid': owner, 'memberUid': me, 'nonce': nonce, 'createdAt': FieldValue.serverTimestamp(),
  });
})
```
**Get the members of a circle:**
```dart
Future<List<String>> circleMembers(String ownerUid) async {
  final q = await FirebaseFirestore.instance.collection('circle_links')
      .where('ownerUid', isEqualTo: ownerUid).get();
  return [for (final d in q.docs) d['memberUid'] as String];
}
```
Contacts without the app still get the SMS path from your existing `NotifyContactsScreen`.

---

## W7 — Live location share to the circle

**Rules:**
```
match /live_shares/{id} {
  allow read: if request.auth != null && resource.data.expiresAt > request.time &&
    (resource.data.ownerUid == request.auth.uid || request.auth.uid in resource.data.members);
  allow create: if request.auth != null && request.resource.data.ownerUid == request.auth.uid
    && request.resource.data.members is list && request.resource.data.members.size() <= 10;
  allow update: if request.auth != null && resource.data.ownerUid == request.auth.uid
    && request.resource.data.ownerUid == resource.data.ownerUid
    && request.resource.data.members == resource.data.members;
  allow delete: if request.auth != null && resource.data.ownerUid == request.auth.uid;
}
```
**Service:**
```dart
// lib/services/women/live_share_service.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';

class LiveShareService {
  final _db = FirebaseFirestore.instance;
  StreamSubscription<Position>? _sub;
  DocumentReference<Map<String, dynamic>>? _ref;

  String? get id => _ref?.id;

  Future<String> start(List<String> memberUids, {Duration duration = const Duration(hours: 2)}) async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final pos = await Geolocator.getCurrentPosition();
    _ref = _db.collection('live_shares').doc();
    await _ref!.set({
      'ownerUid': uid, 'members': memberUids, 'active': true,
      'lat': pos.latitude, 'lng': pos.longitude,
      'updatedAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(DateTime.now().add(duration)),
    });
    var last = DateTime.now();
    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15),
    ).listen((p) {
      if (DateTime.now().difference(last).inSeconds < 15) return; // protects free write quota
      last = DateTime.now();
      _ref!.update({'lat': p.latitude, 'lng': p.longitude, 'speed': p.speed, 'updatedAt': FieldValue.serverTimestamp()});
    });
    return _ref!.id;
  }

  Future<void> stop() async {
    await _sub?.cancel();
    await _ref?.update({'active': false});
  }
}
```
**Viewer (for circle members):**
```dart
StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
  stream: FirebaseFirestore.instance.collection('live_shares').doc(shareId).snapshots(),
  builder: (c, s) {
    final d = s.data?.data();
    if (d == null) return const Center(child: Text('Share ended'));
    final at = (d['updatedAt'] as Timestamp?)?.toDate();
    final stale = at == null || DateTime.now().difference(at).inSeconds > 90;
    // FlutterMap with a Marker at LatLng(d['lat'], d['lng']);
    // if (stale) show: "No update for a while. Phone may be offline or out of battery."
    return const SizedBox();
  },
)
```
Budget: one update per 15 s is ≈ 240 writes/hour per active share. Fine for a demo; keep the default duration at 2 h.

---

## W8 — Check-in timer with server-side escalation (free)

Idea: "I will be home by 10:30." If the user doesn't confirm in time, her circle gets a push with a link to her live location. The phone may be dead or taken, so the escalation must not depend on the phone: a **GitHub Actions** job does it.

**Rules:**
```
match /checkins/{id} {
  allow create: if request.auth != null && request.resource.data.ownerUid == request.auth.uid;
  allow read, update, delete: if request.auth != null && resource.data.ownerUid == request.auth.uid;
}
```
**Client:**
```dart
// lib/services/women/checkin_service.dart
class CheckInService {
  final _col = FirebaseFirestore.instance.collection('checkins');

  Future<String> start({required Duration eta, String? liveShareId, String ownerName = 'Someone in your circle'}) async {
    final deadline = DateTime.now().add(eta + const Duration(minutes: 5)); // 5 min grace
    final ref = await _col.add({
      'ownerUid': FirebaseAuth.instance.currentUser!.uid, 'ownerName': ownerName,
      'deadline': Timestamp.fromDate(deadline), 'active': true, 'escalated': false, 'duress': false,
      'liveShareId': liveShareId, 'createdAt': FieldValue.serverTimestamp(),
    });
    await scheduleReminder(DateTime.now().add(eta)); // local "Are you safe?" notification
    return ref.id;
  }

  Future<void> confirmSafe(String id) => _col.doc(id).update({'active': false});

  /// Forced to cancel? A duress code looks like a normal cancel but escalates immediately.
  Future<void> confirmUnderDuress(String id) => _col.doc(id).update({
        'duress': true, 'deadline': Timestamp.now(), // watcher fires within minutes
      });
}
```
**Local reminder (so she sees a prompt at ETA):**
```dart
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

Future<void> scheduleReminder(DateTime at) async {
  tzdata.initializeTimeZones();
  await FlutterLocalNotificationsPlugin().zonedSchedule(
    4242, 'Reminder', 'Tap to confirm you are okay',
    tz.TZDateTime.from(at, tz.local),
    const NotificationDetails(android: AndroidNotificationDetails(
      'checkin', 'Check-in', importance: Importance.high, visibility: NotificationVisibility.secret)),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
  );
}
```
(Initialize the plugin once in your `NotificationService`; the zoned-schedule signature differs slightly between package versions, so follow your installed version.)

**Server job `ml/pipeline/checkin_watch.py`:**
```python
import os, json, datetime as dt
import firebase_admin
from firebase_admin import credentials, firestore, messaging

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()
now = dt.datetime.now(dt.timezone.utc)

q = (db.collection('checkins').where('active', '==', True).where('escalated', '==', False)
       .where('deadline', '<=', now))
for d in q.stream():
    x = d.to_dict(); owner = x['ownerUid']
    tokens = []
    for link in db.collection('circle_links').where('ownerUid', '==', owner).stream():
        u = db.collection('users').document(link.to_dict()['memberUid']).get().to_dict() or {}
        if u.get('fcmToken'): tokens.append(u['fcmToken'])
    if tokens:
        messaging.send_each_for_multicast(messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(
                title='Check on a friend',
                body=f"{x.get('ownerName', 'Someone in your circle')} has not confirmed arrival. Tap to see the last location."),
            data={'type': 'checkin_overdue', 'ownerUid': owner, 'liveShareId': x.get('liveShareId') or ''},
            android=messaging.AndroidConfig(priority='high')))
    d.reference.update({'escalated': True, 'escalatedAt': firestore.SERVER_TIMESTAMP})
    print('escalated', d.id, 'to', len(tokens))
```
Firestore will print a link to create the needed composite index the first time; click it.

**Workflow `.github/workflows/checkin.yml`:**
```yaml
name: checkin-watch
on:
  schedule: [{ cron: '*/10 12-21 * * *' }]   # every 10 min, 18:00-03:59 Bangladesh time (UTC+6)
  workflow_dispatch: {}
jobs:
  run:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with: { python-version: '3.11' }
      - run: pip install firebase-admin==6.*
      - run: python ml/pipeline/checkin_watch.py
        env: { FIREBASE_SA: '${{ secrets.FIREBASE_SA }}' }
```
**Be honest about it:** GitHub scheduled jobs can be delayed by many minutes and are not a guaranteed alarm. Present this as a *safety net*, not a promise. A public repo gets unlimited minutes; a private repo has 2,000 free minutes per month, which this schedule fits (~60 runs/day).

---

## W9 — Ride check-in (CNG / rickshaw / ride-share)

Flow: photo of the vehicle (and plate typed by the user) → live share starts → expected trip time from ORS (`driving-car`) → anomalies (route deviation 300 m, stop > 5 min) → "Are you OK?" countdown.

1. Add a `profile` parameter to `OrsService.walk` (rename to `route`) so the URL becomes `/v2/directions/$profile/geojson` with `'driving-car'`.
2. Upload the vehicle photo through your existing Cloudinary service and store `{vehicleType, plate, photoUrl, startedAt}` in the `live_shares` doc (`vehicle` map) so the circle sees it.
3. Reuse `SafeWalkMonitor(offRouteMeters: 300, stopSeconds: 300, ...)`.
4. On arrival (within 100 m of the destination) show "Arrived safely?" and stop the share.

Shared vehicle details are visible to the circle only, because `live_shares` is readable only by the owner and members.

---

## W10 — Harassment layer, women-aware routing, lit roads

### 10.1 Add a "Stalking / Being followed" type
Add to `kAlertTypes`, to the allowed list in `firestore.rules`, to the rules classifier keywords (Bangla: ফলো, পিছু নিচ্ছে, উত্ত্যক্ত) and to your `alerts.csv` labels before retraining.

### 10.2 Per-type layer in the risk pipeline (`brain.py`)
In the `cells` default dict add `'h': 0.0, 'hhourly': [0.0]*24`. Inside the contribution loop, after `contrib` is computed:
```python
is_h = a['alertType'] in ('Harassment', 'Stalking / Being followed')
...
        c['score'] += contrib * w; c['w'] += w; c['types'][a['alertType']] += contrib * w
        c['hourly'][hour] += contrib * w
        if is_h:
            c['h'] += contrib * w
            c['hhourly'][hour] += contrib * w
```
When writing each cell:
```python
hh = c['hhourly']; hs = [(hh[i-1]*.25 + hh[i]*.5 + hh[(i+1) % 24]*.25) for i in range(24)]
ht = sum(hs) or 1.0
doc.update({'hScore': round(c['h'], 2), 'hHourly': [round(v / ht, 4) for v in hs]})
```
Client `RiskCell` gets `hScore` and `hHourly`; `RiskService.scoreAt` gets a `layer` parameter:
```dart
double scoreAt(double lat, double lng, {int? hour, String layer = 'all'}) {
  final c = _cache[GeoHash.encode(lat, lng, precision: 6)];
  if (c == null || c.band == 'unknown') return 0;
  final base = layer == 'harassment' ? c.hScore : c.score;
  final f = hour == null ? 1.0 : (layer == 'harassment' ? c.hHourly[hour] * 24 : c.hourFactor(hour));
  return base * f;
}
```
Add a **"Harassment only"** toggle on the Unsafe Areas map.

### 10.3 Lit-road bonus (OSM `lit=yes`)
OSM lighting data in Bangladesh is incomplete, so treat "unknown" as unknown, never as "dark". Use it only as a bonus where data exists.
```dart
// lib/services/routing/lit_road_service.dart
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class LitResult {
  const LitResult(this.fraction, this.hasData);
  final double fraction; // share of route samples within 25 m of a lit way
  final bool hasData;
}

class LitRoadService {
  Future<LitResult> check(List<LatLng> route) async {
    final lats = route.map((p) => p.latitude), lngs = route.map((p) => p.longitude);
    const pad = 0.001;
    final s = lats.reduce(math.min) - pad, n = lats.reduce(math.max) + pad;
    final w = lngs.reduce(math.min) - pad, e = lngs.reduce(math.max) + pad;
    final q = '[out:json][timeout:20];way["highway"]["lit"="yes"]($s,$w,$n,$e);out geom;';
    final res = await http.post(Uri.parse('https://overpass-api.de/api/interpreter'),
        body: {'data': q}, headers: {'User-Agent': 'PasheAchiStudentApp/1.0'}).timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) return const LitResult(0, false);
    final ways = <List<LatLng>>[];
    for (final el in jsonDecode(res.body)['elements'] as List) {
      final g = el['geometry'] as List?;
      if (g == null) continue;
      ways.add([for (final p in g) LatLng((p['lat'] as num).toDouble(), (p['lon'] as num).toDouble())]);
    }
    if (ways.isEmpty) return const LitResult(0, false);
    final samples = _resample(route, 50);
    var lit = 0;
    for (final p in samples) {
      if (ways.any((w) => _distToPolylineM(p, w) < 25)) lit++;
    }
    return LitResult(samples.isEmpty ? 0 : lit / samples.length, true);
  }

  List<LatLng> _resample(List<LatLng> pts, double stepM) {
    const d = Distance();
    final out = <LatLng>[pts.first];
    var acc = 0.0;
    for (var i = 1; i < pts.length; i++) {
      acc += d(pts[i - 1], pts[i]);
      if (acc >= stepM) { out.add(pts[i]); acc = 0; }
    }
    return out;
  }

  double _distToPolylineM(LatLng p, List<LatLng> line) {
    var best = double.infinity;
    for (var i = 0; i < line.length - 1; i++) {
      best = math.min(best, _segM(p, line[i], line[i + 1]));
    }
    return best;
  }

  double _segM(LatLng p, LatLng a, LatLng b) {
    const mLat = 111320.0;
    final mLng = 111320.0 * math.cos(p.latitude * math.pi / 180);
    final ax = (a.longitude - p.longitude) * mLng, ay = (a.latitude - p.latitude) * mLat;
    final bx = (b.longitude - p.longitude) * mLng, by = (b.latitude - p.latitude) * mLat;
    final dx = bx - ax, dy = by - ay, len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
    final cx = ax + t * dx, cy = ay + t * dy;
    return math.sqrt(cx * cx + cy * cy);
  }
}
```
### 10.4 Women-aware planner
In `RoutePlanner.plan` add `bool womenMode = false`:
```dart
final layer = womenMode ? 'harassment' : 'all';
final w = womenMode ? math.max(saferWeight, 0.8) : saferWeight;
// score with: cellScoreAt: (lat, lng) => RiskService.instance.scoreAt(lat, lng, hour: hour, layer: layer)
// after scoring each route (limit to the first 3 routes to protect the Overpass quota):
if (womenMode) {
  final lit = await LitRoadService().check(s.route.points);
  if (lit.hasData) s.utility -= 0.15 * lit.fraction; // bonus only where data exists
}
```
Show a chip on the chosen route: "62% of this route is mapped as lit (OSM data may be incomplete)".

---

## W11 — Evidence vault (encrypted, hashed, tamper-evident)

* Files are encrypted with AES-GCM; the key lives in Android Keystore-backed secure storage.
* Each item gets a SHA-256 hash of the original, a UTC timestamp and last-known location.
* Entries are **chained**: `chain = sha256(previousChain + itemHash + timestamp)`. Editing or deleting an earlier entry breaks every later link, which makes tampering detectable. (This shows integrity; it is **not** a guarantee of legal admissibility.)
* Nothing is uploaded. Export happens only when the user taps "Share with police / lawyer / counsellor".

```dart
// lib/services/women/evidence_vault.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

class EvidenceItem {
  EvidenceItem(this.id, this.kind, this.sha256, this.createdAt, this.lat, this.lng, this.chain, this.note);
  final String id, kind, sha256, chain, note;
  final String createdAt; // UTC ISO
  final double? lat, lng;
  Map<String, dynamic> toJson() => {
        'id': id, 'kind': kind, 'sha256': sha256, 'createdAt': createdAt,
        'lat': lat, 'lng': lng, 'chain': chain, 'note': note,
      };
}

class EvidenceVault {
  static const _s = FlutterSecureStorage();

  Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/vault');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<enc.Key> _key() async {
    var k = await _s.read(key: 'vault_key');
    if (k == null) {
      k = base64Encode(enc.Key.fromSecureRandom(32).bytes);
      await _s.write(key: 'vault_key', value: k);
    }
    return enc.Key(base64Decode(k));
  }

  Future<File> _manifest() async => File('${(await _dir()).path}/manifest.json');

  Future<List<Map<String, dynamic>>> items() async {
    final f = await _manifest();
    if (!await f.exists()) return [];
    return (jsonDecode(await f.readAsString()) as List).cast<Map<String, dynamic>>();
  }

  Future<EvidenceItem> add(File original, String kind, {String note = ''}) async {
    final bytes = await original.readAsBytes();
    final hash = sha256.convert(bytes).toString();
    Position? pos;
    try { pos = await Geolocator.getLastKnownPosition(); } catch (_) {}

    final iv = enc.IV.fromSecureRandom(12);
    final aes = enc.Encrypter(enc.AES(await _key(), mode: enc.AESMode.gcm));
    final sealed = aes.encryptBytes(bytes, iv: iv).bytes;

    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final dir = await _dir();
    await File('${dir.path}/$id.bin').writeAsBytes([...iv.bytes, ...sealed]);

    final list = await items();
    final prev = list.isEmpty ? 'GENESIS' : list.last['chain'] as String;
    final ts = DateTime.now().toUtc().toIso8601String();
    final chain = sha256.convert(utf8.encode('$prev|$hash|$ts')).toString();
    final item = EvidenceItem(id, kind, hash, ts, pos?.latitude, pos?.longitude, chain, note);
    list.add(item.toJson());
    await (await _manifest()).writeAsString(jsonEncode(list));

    try { await original.delete(); } catch (_) {} // remove the plaintext copy
    return item;
  }

  /// true if no entry was edited or removed
  Future<bool> verifyChain() async {
    var prev = 'GENESIS';
    for (final m in await items()) {
      final expect = sha256.convert(utf8.encode('$prev|${m['sha256']}|${m['createdAt']}')).toString();
      if (expect != m['chain']) return false;
      prev = m['chain'] as String;
    }
    return true;
  }

  /// Only call after an explicit user action; returns plaintext bytes.
  Future<Uint8List> open(String id) async {
    final raw = await File('${(await _dir()).path}/$id.bin').readAsBytes();
    final iv = enc.IV(Uint8List.fromList(raw.sublist(0, 12)));
    final aes = enc.Encrypter(enc.AES(await _key(), mode: enc.AESMode.gcm));
    return Uint8List.fromList(aes.decryptBytes(enc.Encrypted(Uint8List.fromList(raw.sublist(12))), iv: iv));
  }
}
```
**Capture helpers:**
```dart
// photo
final x = await ImagePicker().pickImage(source: ImageSource.camera);
if (x != null) await EvidenceVault().add(File(x.path), 'photo');

// audio (user taps Start/Stop; show a clear recording indicator)
final rec = AudioRecorder();
final path = '${(await getTemporaryDirectory()).path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
// ... later:
final out = await rec.stop();
if (out != null) await EvidenceVault().add(File(out), 'audio');

// text note / screenshot of online threats: save as a .txt or image the same way
```
**Be careful in the UI and report:** this is a user-initiated record of her own situation. Laws on recording differ and admissibility is decided by courts and lawyers, so show "Ask a lawyer or the legal-aid helpline how to use this". Warn: evidence stored on a phone that an abuser can unlock may be at risk. That's why the vault sits behind the disguise and secure-screen flag.

---

## W12 — Support mode: deterministic guidance + OCC finder

### 12.1 The decision tree (reviewed text, no LLM)
```dart
// lib/features/support/support_flow.dart
class SupportAction {
  const SupportAction(this.label, this.kind, [this.data = const {}]);
  final String label;
  final String kind; // call | route_occ | vault | report | trusted | node | exit
  final Map<String, String> data;
}

class SupportNode {
  const SupportNode(this.id, this.title, this.body, this.actions);
  final String id;
  final Map<String, String> title; // {'en': ..., 'bn': ...}
  final Map<String, String> body;
  final List<SupportAction> actions;
}

// Numbers: take them from your verified KB entries. 999 national emergency; 109 violence helpline.
const kNat = '999';
const kHelpline = '109';

final Map<String, SupportNode> kSupportFlow = {
  'start': SupportNode('start',
    {'en': 'You are not alone.', 'bn': 'আপনি একা নন।'},
    {'en': 'What happened is never your fault. Tell us what fits best. You can leave this screen anytime with the ✕ button.',
     'bn': 'যা ঘটেছে তা কখনোই আপনার দোষ নয়। কোনটি আপনার ক্ষেত্রে মিলছে বেছে নিন। যেকোনো সময় ✕ চাপলে বেরিয়ে যেতে পারবেন।'},
    [
      SupportAction('It is happening now / I am in danger', 'node', {'to': 'now'}),
      SupportAction('Someone is following me', 'node', {'to': 'followed'}),
      SupportAction('It just happened', 'node', {'to': 'justHappened'}),
      SupportAction('It happened earlier', 'node', {'to': 'earlier'}),
      SupportAction('Threats or blackmail online', 'node', {'to': 'online'}),
    ]),
  'now': SupportNode('now',
    {'en': 'Get help now', 'bn': 'এখনই সাহায্য নিন'},
    {'en': 'If you can, call 999. Move toward people, lights or a shop. Use the app to alert your circle.',
     'bn': 'সম্ভব হলে ৯৯৯-এ কল করুন। মানুষজন, আলো বা দোকানের দিকে যান। অ্যাপ থেকে আপনার বিশ্বস্ত বৃত্তকে জানান।'},
    [
      SupportAction('Call 999', 'call', {'number': kNat}),
      SupportAction('Alert my circle (SOS)', 'sos'),
      SupportAction('Fake call / siren', 'tool'),
    ]),
  'followed': SupportNode('followed',
    {'en': 'If you are being followed', 'bn': 'কেউ অনুসরণ করলে'},
    {'en': 'Go to a busy, lit place or a shop. Call someone and stay on the line. Share your live location with your circle.',
     'bn': 'ব্যস্ত ও আলোকিত জায়গা বা দোকানে যান। কাউকে কল করে লাইনে থাকুন। লাইভ লোকেশন শেয়ার করুন।'},
    [
      SupportAction('Share live location', 'share'),
      SupportAction('Call 999', 'call', {'number': kNat}),
      SupportAction('Nearest police / hospital', 'places'),
    ]),
  'justHappened': SupportNode('justHappened', // REVIEW THIS TEXT with a counsellor/doctor before release
    {'en': 'You deserve care and support', 'bn': 'আপনি যত্ন ও সহায়তার যোগ্য'},
    {'en': 'Go somewhere safe and, if you can, to someone you trust. A hospital or a One-Stop Crisis Centre can provide medical care and support, and some treatments work best when started soon. If you can, try not to wash or change clothes before an examination, but your safety and comfort come first. You decide what to do next.',
     'bn': 'নিরাপদ জায়গায় যান এবং সম্ভব হলে বিশ্বস্ত কারও কাছে যান। হাসপাতাল বা ওসিসি-তে চিকিৎসা ও সহায়তা পাওয়া যায়, এবং কিছু চিকিৎসা দ্রুত শুরু করলে বেশি কার্যকর। সম্ভব হলে পরীক্ষার আগে গোসল বা কাপড় বদল না করার চেষ্টা করুন, তবে আপনার নিরাপত্তা ও স্বস্তিই আগে। পরবর্তী সিদ্ধান্ত আপনার।'},
    [
      SupportAction('Call 109 (helpline)', 'call', {'number': kHelpline}),
      SupportAction('Find nearest One-Stop Crisis Centre', 'route_occ'),
      SupportAction('Message someone I trust', 'trusted'),
      SupportAction('Save evidence privately', 'vault'),
    ]),
  'earlier': SupportNode('earlier',
    {'en': 'It is not too late for support', 'bn': 'সহায়তা নিতে দেরি হয়নি'},
    {'en': 'You can still get medical, emotional and legal support, and you can report when you feel ready. The helpline can explain your options without pressure.',
     'bn': 'এখনো চিকিৎসা, মানসিক ও আইনি সহায়তা পাওয়া যায়, এবং প্রস্তুত হলে অভিযোগ করতে পারেন। হেল্পলাইন চাপ ছাড়াই আপনার বিকল্পগুলো ব্যাখ্যা করবে।'},
    [
      SupportAction('Call 109 (helpline)', 'call', {'number': kHelpline}),
      SupportAction('Prepare a written statement', 'report'),
      SupportAction('Find nearest One-Stop Crisis Centre', 'route_occ'),
    ]),
  'online': SupportNode('online',
    {'en': 'Threats or blackmail online', 'bn': 'অনলাইনে হুমকি বা ব্ল্যাকমেইল'},
    {'en': 'Do not delete the messages. Take screenshots showing date and sender. Do not pay or send more photos. Block after saving evidence. You can ask the helpline and the police cyber support unit for women for help.',
     'bn': 'মেসেজ মুছবেন না। তারিখ ও প্রেরকসহ স্ক্রিনশট নিন। টাকা দেবেন না, আরও ছবি পাঠাবেন না। প্রমাণ সংরক্ষণের পর ব্লক করুন। হেল্পলাইন ও নারীদের জন্য পুলিশ সাইবার সাপোর্ট ইউনিটের সাহায্য নিতে পারেন।'},
    [
      SupportAction('Save screenshots privately', 'vault'),
      SupportAction('Analyse a message', 'cyber'),
      SupportAction('Call 109 (helpline)', 'call', {'number': kHelpline}),
    ]),
};
```
Have a counsellor or doctor review the `justHappened` text before you ship it, and cite that review in your report.

### 12.2 The screen
```dart
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});
  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  String _node = 'start';
  String _lang = 'bn';

  Future<void> _run(SupportAction a) async {
    switch (a.kind) {
      case 'node': setState(() => _node = a.data['to']!);
      case 'call': await launchUrl(Uri.parse('tel:${a.data['number']}'));
      case 'sos': Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen()));
      case 'vault': Navigator.push(context, MaterialPageRoute(builder: (_) => const EvidenceVaultScreen()));
      case 'report': Navigator.push(context, MaterialPageRoute(builder: (_) => const StatementScreen()));
      case 'route_occ': Navigator.push(context, MaterialPageRoute(builder: (_) => const OccFinderScreen()));
      case 'trusted': /* open SMS to primary contact: sms:<number>?body=I need you. Can you call me? */ break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = kSupportFlow[_node]!;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F1F7),
      appBar: AppBar(
        title: Text(n.title[_lang]!),
        leading: _node == 'start' ? null : BackButton(onPressed: () => setState(() => _node = 'start')),
        actions: [
          TextButton(onPressed: () => setState(() => _lang = _lang == 'bn' ? 'en' : 'bn'), child: Text(_lang == 'bn' ? 'EN' : 'বাং')),
          IconButton(icon: const Icon(Icons.close), onPressed: () => QuickExit.trigger(context)),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(n.body[_lang]!, style: const TextStyle(fontSize: 18, height: 1.5)),
        const SizedBox(height: 24),
        for (final a in n.actions)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: () => _run(a),
              child: Text(a.label),
            ),
          ),
      ]),
    );
  }
}
```
Add Bangla labels the same way as the body text (store `label` as a map too).

### 12.3 One-Stop Crisis Centre finder
Bundle a list you fill from official sources (the list changes as centres open):
```json
// assets/kb/occ.json   (fill from MoWCA / DGHS; keep source + date per row)
[
  {"name": "<hospital name> OCC", "district": "<district>", "lat": 0.0, "lng": 0.0,
   "source": "<official URL>", "lastVerified": "2026-11-01"}
]
```
```dart
class OccFinderScreen extends StatefulWidget {
  const OccFinderScreen({super.key});
  @override
  State<OccFinderScreen> createState() => _OccFinderScreenState();
}

class _OccFinderScreenState extends State<OccFinderScreen> {
  late Future<List<(Map<String, dynamic>, double)>> _f = _load();

  Future<List<(Map<String, dynamic>, double)>> _load() async {
    final p = await Geolocator.getCurrentPosition();
    final list = (jsonDecode(await rootBundle.loadString('assets/kb/occ.json')) as List).cast<Map<String, dynamic>>();
    final out = [
      for (final m in list.where((m) => (m['lat'] as num) != 0))
        (m, haversineKm(p.latitude, p.longitude, (m['lat'] as num).toDouble(), (m['lng'] as num).toDouble())),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return out.take(5).toList();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('One-Stop Crisis Centres')),
        body: FutureBuilder(
          future: _f,
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            return ListView(children: [
              const ListTile(title: Text('Call 109 to confirm the nearest centre before you travel.')),
              for (final (m, km) in s.data!)
                ListTile(
                  title: Text(m['name'] as String),
                  subtitle: Text('${km.toStringAsFixed(1)} km · verified ${m['lastVerified']}'),
                  trailing: const Icon(Icons.directions),
                  onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => SafeRouteScreen(destination: LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble())))),
                ),
              if (s.data!.isEmpty) const ListTile(title: Text('No centre found in the list. Call 109.')),
            ]);
          },
        ),
      );
}
```
Add an optional `destination` parameter to `SafeRouteScreen` so it can start planning straight away. Fallback if the list is empty: `SafePlacesService().nearest(lat, lng, 'hospital')` and a clear message "Ask 109 which hospital has a crisis centre".

### 12.4 Optional calm assistant inside support mode
Only after the user taps "I want to talk". Add to `GeminiAssistant._system` for this mode:
```
SUPPORT MODE RULES
- The user may be a survivor of violence. Be warm, brief, never judgemental. Never suggest the user caused it.
- Never ask for details of the assault. Never promise outcomes. No legal or medical diagnosis.
- Offer: call 109 or 999, nearest One-Stop Crisis Centre, a trusted person, the private evidence vault.
- If the user mentions wanting to end their life or hurting themselves, tell them to call 999 now and reach a trusted person, and add a verified mental-health helpline from the notes.
- Do not store or repeat identifying details.
```
Skip the LLM entirely when offline; the decision tree always works.

### 12.5 Gentle follow-up (opt-in)
```dart
// 24 h after the user taps "Support mode → remind me", schedule a neutral local notification:
// title: 'Checking in', body: 'Would you like to talk to someone? Tap for options.'
```
Use the same `scheduleReminder` helper with a different id, and make it cancelable.

---

## W13 — Offline incident statement (draft for a GD / complaint)

Everything is built on the phone; nothing is uploaded. The `pdf` package has limited shaping support for Bengali conjuncts, so render through HTML with `Printing.convertHtml`, which uses the system's text rendering.
```dart
// lib/services/women/statement_builder.dart
import 'dart:io';

import 'package:flutter/services.dart' show Uint8List;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('\n', '<br>');

class StatementDraft {
  StatementDraft({required this.when, required this.place, required this.description,
      this.accused = '', this.witnesses = '', this.evidence = const []});
  final String when, place, description, accused, witnesses;
  final List<Map<String, dynamic>> evidence; // from EvidenceVault.items()
}

Future<File> buildStatementPdf(StatementDraft d) async {
  final rows = d.evidence
      .map((e) => '<tr><td>${_esc(e['kind'])}</td><td>${_esc(e['createdAt'])}</td><td style="font-family:monospace">${_esc((e['sha256'] as String).substring(0, 16))}…</td></tr>')
      .join();
  final html = '''
<html><body style="font-family: sans-serif; font-size: 13px; line-height: 1.5">
<h2>Incident statement (draft prepared on my phone)</h2>
<p><b>Date / time:</b> ${_esc(d.when)}<br><b>Place:</b> ${_esc(d.place)}</p>
<h3>What happened (in my words)</h3><p>${_esc(d.description)}</p>
${d.accused.isEmpty ? '' : '<h3>Person(s) involved (if known)</h3><p>${_esc(d.accused)}</p>'}
${d.witnesses.isEmpty ? '' : '<h3>Witnesses</h3><p>${_esc(d.witnesses)}</p>'}
${rows.isEmpty ? '' : '<h3>Evidence kept (SHA-256 prefix)</h3><table border="1" cellpadding="4" cellspacing="0"><tr><th>Type</th><th>Saved at (UTC)</th><th>Hash</th></tr>$rows</table>'}
<p style="color:#666">This is a draft to help me remember and explain. A lawyer, the helpline or police can advise how to file.</p>
</body></html>''';
  final Uint8List bytes = await Printing.convertHtml(format: PdfPageFormat.a4, html: html);
  final dir = await getApplicationDocumentsDirectory();
  final f = File('${dir.path}/statement_${DateTime.now().millisecondsSinceEpoch}.pdf');
  return f.writeAsBytes(bytes);
}
// share only when the user taps Share:  await Printing.sharePdf(bytes: await f.readAsBytes(), filename: 'statement.pdf');
```
UI: a form with date/time, place, free text, optional fields. Let her save a draft and finish later. Offer "Improve the wording with AI" **off by default**, with a warning that text would leave the phone, and send only after the user removes names (use `moderateText` to warn about phone/ID numbers).

---

## W14 — Cyber-harassment helper

Triage text the user pastes (she can also OCR with ML Kit `google_mlkit_text_recognition`, Latin script only). Cascade: keywords → trained classifier → Gemini.
```dart
Future<Map<String, dynamic>?> analyseThreat(String text) async {
  try {
    final model = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-2.5-flash-lite',
      systemInstruction: Content.system(
        'You help people in Bangladesh facing online harassment. Classify the message. '
        'Reply JSON only: {"category":"blackmail|sexual_harassment|stalking|threat|scam|other",'
        '"urgency":"high|medium|low","steps":["<=4 short steps in the message language"]}. '
        'Steps must include: keep evidence (do not delete), do not pay or send more images, block after saving evidence, '
        'contact the helpline or police cyber support. Never ask for personal details. Be brief and kind.'),
      generationConfig: GenerationConfig(responseMimeType: 'application/json', maxOutputTokens: 250, temperature: 0.2),
    );
    final res = await model.generateContent([Content.text(text)]).timeout(const Duration(seconds: 15));
    return jsonDecode(res.text ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return null; // fall back to the fixed 'online' node in the support flow
  }
}
```
Add classes `blackmail`, `sexual_harassment`, `stalking`, `threat` to your `alerts.csv` / Colab training to get an on-device version. Free external resource to mention after verifying it is available in your region: StopNCII.org (hashes intimate images on the user's device so platforms can block them).

---

## W15 — Scream / shout detection (opt-in, on-device)

YAMNet is a free Google audio-event model (521 classes including "Screaming", "Shout", "Yell"). **No audio is stored or uploaded**; it is analysed in memory and discarded.

1. Download the YAMNet TFLite classification model and `yamnet_class_map.csv` (TensorFlow Hub / Kaggle Models, free) into `assets/ml/`.
2. Code:
```dart
// lib/services/women/scream_detector.dart
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class ScreamDetector {
  ScreamDetector({required this.onDetected});
  final void Function() onDetected;

  static const _n = 15600; // 0.975 s at 16 kHz
  late Interpreter _model;
  late List<int> _idx; // indices of target classes
  final _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  final _buf = <double>[];
  final _recent = <bool>[];

  Future<void> start() async {
    _model = await Interpreter.fromAsset('assets/ml/yamnet.tflite');
    final names = (await rootBundle.loadString('assets/ml/yamnet_class_map.csv')).split('\n').skip(1);
    final labels = [for (final l in names) if (l.trim().isNotEmpty) l.split(',').sublist(2).join(',').replaceAll('"', '').trim()];
    _idx = [for (final t in ['Screaming', 'Shout', 'Yell']) labels.indexOf(t)].where((i) => i >= 0).toList();

    if (!await _rec.hasPermission()) return;
    final stream = await _rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
    _sub = stream.listen((chunk) {
      final bd = ByteData.sublistView(chunk);
      for (var i = 0; i + 1 < chunk.length; i += 2) {
        _buf.add(bd.getInt16(i, Endian.little) / 32768.0);
      }
      while (_buf.length >= _n) {
        final window = Float32List.fromList(_buf.sublist(0, _n));
        _buf.removeRange(0, _n ~/ 2); // 50% overlap
        _infer(window);
      }
    });
  }

  void _infer(Float32List w) {
    final out = [List<double>.filled(521, 0)];
    _model.run(w, out);
    final p = out[0];
    final hit = _idx.any((i) => p[i] > 0.6);
    _recent.add(hit);
    if (_recent.length > 4) _recent.removeAt(0);
    if (_recent.where((x) => x).length >= 3) { _recent.clear(); onDetected(); }
  }

  Future<void> stop() async { await _sub?.cancel(); await _rec.stop(); _buf.clear(); }
}
```
(Check the model's real input/output shapes with `_model.getInputTensors()`; some YAMNet exports return `[scores, embeddings, spectrogram]`, in which case use `runForMultipleInputs` and read the first output.)

**On detection:** never send SOS silently. Show a 10-second "Did you scream? Sending SOS" countdown with a big cancel, then use the same SOS path.

**Be honest in your report:** noisy streets (cricket crowds, children, TV) will cause false alarms; it needs a foreground service to run in the background; battery impact is real. Present it as an experimental opt-in feature and report its false-alarm rate per hour on recorded ambient audio.

---

## W16 — Privacy-safe SOS broadcast

A woman's exact location should not go to every stranger within 5 km. Exact location goes only to the circle (W6/W7); strangers receive an approximate area.
```dart
// lib/services/women/location_fuzz.dart
import 'dart:math';
import '../../core/geo/geohash.dart';

/// Approximate area for people outside the trusted circle (~0.5-1 km), not the exact point.
({double lat, double lng}) fuzzForStrangers(double lat, double lng) {
  final cell = GeoHash.decode(GeoHash.encode(lat, lng, precision: 6));
  final r = Random.secure();
  return (
    lat: (cell.south + cell.north) / 2 + (r.nextDouble() - 0.5) * 0.002,
    lng: (cell.west + cell.east) / 2 + (r.nextDouble() - 0.5) * 0.002,
  );
}
```
In `NotificationService.sendEmergencyAlert`, build **two payloads**:
* circle members (from `circleMembers(uid)`): exact `lat/lng` and the live share id;
* everyone else nearby: `fuzzForStrangers(...)` with text "Someone near {area} needs help. Do not confront anyone. Call 999.".

Rules reminder: never let strangers read `sos_alerts` or `live_shares`.

---

## W17 — Anonymous reports and anti-misuse

**Anonymous alert:** Firestore rules require `userId == auth.uid`, and `userId` is readable by everyone, so hiding the name in the UI is not real anonymity. Do it properly:
```
match /danger_alerts/{alertId} {
  allow create: if request.auth != null && (
      request.resource.data.userId == request.auth.uid ||
      (request.resource.data.userId == 'anon' &&
       getAfter(/databases/$(database)/documents/danger_alerts/$(alertId)/private/owner).data.ownerUid == request.auth.uid));
  // keep your existing field validation too
}
match /danger_alerts/{alertId}/private/owner {
  allow create: if request.auth != null && request.resource.data.ownerUid == request.auth.uid;
  allow read: if request.auth != null && resource.data.ownerUid == request.auth.uid;
}
```
Client: a batch that writes the alert with `userId: 'anon', userName: 'Anonymous'` and the private owner doc together. Update/delete rules then check the `private/owner` doc. `brain.py` can read `private/owner` through the Admin SDK for trust scoring while the public data stays anonymous.

**Anti-misuse (a safety app can be abused for revenge or doxxing):**
* `moderateText` blocks phone/ID numbers; extend its rules to block naming a specific person in harassment alerts ("name of an individual + accusation").
* Alerts describe **places and behaviours**, not named people.
* Votes and the trust score (from the previous guide) reduce fake reports.
* Provide "Report this alert" and an admin review list.
* Rate-limit alerts per user per day in the rules or the `brain.py` hold logic.

---

## W18 — Evaluation and ethics for this module

**Do not test with real survivors.** Use volunteers in role-play scenarios and expert review.

| Component | What to measure |
|---|---|
| Disguise / duress | Time from cold start to silent SOS (seconds); success rate over 20 trials; whether observers recognise the app as a safety app (target: no) |
| Fake call / siren | Time to trigger; user rating of realism (1–5) |
| Circle + live share | Latency from SOS to push at circle members; location update age; failure cases (offline) |
| Check-in escalation | Time from missed deadline to push (expect up to 10–15 min); success rate over 20 trials; document GitHub Actions delay |
| Harassment layer / routing | Share of routes that avoid the top-decile harassment cells; extra minutes; lit coverage % |
| Evidence vault | Hash/chain verification test (tamper one entry → detected); decrypt round-trip; file sizes |
| Support flow | Expert review of text by a counsellor/doctor (record changes made); task completion for "find nearest OCC" under 60 s |
| Scream detector | False alarms per hour on recorded ambient audio; detection rate on staged screams |
| Whole module | SUS questionnaire and a "felt prepared / felt safer" 5-point scale from 15–20 volunteer women, plus a short interview |

**Ethics section for your report:**
* Get approval from your supervisor/department for human-participant tests; collect consent; no personal data in results.
* Consult women's-rights organisations or counsellors for review of the support text; cite them.
* State limitations: the app does not prevent assault; coverage and data are limited; GitHub scheduled jobs and the free LLM tier are best-effort; the OCC list can be outdated; evidence admissibility is not guaranteed.
* State harms you designed against: location leaks, abuser discovery (disguise, duress, quick exit, secure screen), false accusations (moderation), and over-reliance (messages always keep 999/109 visible).
* The report should avoid blaming language and avoid any statistics you cannot cite.

---

## Knowledge-base additions (`kOfflineKb`)
Add entries for: what OCCs are and how to confirm the nearest one (via 109), cyber-harassment steps, bystander help ("distract, delegate, document, delay, direct"), workplace/campus complaint guidance, and a verified mental-health helpline. Each entry needs `source` and `lastVerified`. Do **not** add any number or address you have not checked against an official page. For workplace and campus complaint committees, check the current legal position (the High Court issued guidelines on sexual harassment in 2009) before you cite it.

## Build order
| Week | Do | Done when |
|---|---|---|
| 1 | W1, W2, W4, W5 | Hub, quick exit, decoy, fake call and siren work offline |
| 2 | W3, W6, W7, W16 | Disguise + duress SOS, QR circle, live share, fuzzed stranger alerts |
| 3 | W8, W10, W11 | Server escalation tested, women-aware routing, evidence vault + chain check |
| 4 | W12, W13, W14, W17 | Support flow reviewed by an expert, statement PDF, cyber helper, anonymous alerts |
| 5 | W15 (optional) + W18 | Evaluation tables, user study, ethics section |

## Pasting a step into Cursor
> Read PASHE_ACHI_WOMEN_SAFETY_GUIDE.md. Implement **W{N}** exactly as written, adapting names to the repo. Do not change unrelated code. No victim-blaming wording anywhere. Keep every feature behind a feature flag with a safe fallback. Never hard-code phone numbers other than 999 and 109 or any address. Run `flutter analyze` and `flutter test`, fix what you introduced, and list the files you changed.
