import 'package:shared_preferences/shared_preferences.dart';

import '../../core/fair_demo.dart';

/// On-device opt-in. Defaults are off, so the app looks the same until the
/// person turns a feature on. A Firestore flag can also turn one on.
/// Fair demo builds (`FAIR_DEMO=true`) default the booth features on.
class AiConsent {
  AiConsent._();
  static final AiConsent instance = AiConsent._();

  static const _prefix = 'ai_consent_';

  bool alertAssist = false;
  bool riskMap = FairDemo.enabled;
  bool safeRoute = FairDemo.enabled;
  bool areaDigest = FairDemo.enabled;
  bool safetyAssistant = FairDemo.enabled;
  bool reportTriage = false;
  bool chatSafety = FairDemo.enabled;
  bool smartStealth = false;
  bool voiceTrigger = false;
  bool fallDetect = true;
  bool weatherAlerts = false;
  bool womenSafety = FairDemo.enabled;
  bool hazardsV2 = true;
  bool waterlogging = true;
  bool floodRouting = false;
  bool safeTimer = FairDemo.enabled;
  bool topicPush = true;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final fair = FairDemo.enabled;
    alertAssist = prefs.getBool('${_prefix}alertAssist') ?? false;
    riskMap = prefs.getBool('${_prefix}riskMap') ?? fair;
    safeRoute = prefs.getBool('${_prefix}safeRoute') ?? fair;
    areaDigest = prefs.getBool('${_prefix}areaDigest') ?? fair;
    safetyAssistant = prefs.getBool('${_prefix}safetyAssistant') ?? fair;
    reportTriage = prefs.getBool('${_prefix}reportTriage') ?? false;
    chatSafety = prefs.getBool('${_prefix}chatSafety') ?? fair;
    smartStealth = prefs.getBool('${_prefix}smartStealth') ?? false;
    voiceTrigger = prefs.getBool('${_prefix}voiceTrigger') ?? false;
    fallDetect = prefs.getBool('${_prefix}fallDetect') ?? true;
    weatherAlerts = prefs.getBool('${_prefix}weatherAlerts') ?? false;
    womenSafety = prefs.getBool('${_prefix}womenSafety') ?? fair;
    hazardsV2 = prefs.getBool('${_prefix}hazardsV2') ?? true;
    waterlogging = prefs.getBool('${_prefix}waterlogging') ?? true;
    floodRouting = prefs.getBool('${_prefix}floodRouting') ?? false;
    safeTimer = prefs.getBool('${_prefix}safeTimer') ?? fair;
    topicPush = prefs.getBool('${_prefix}topicPush') ?? true;
  }

  Future<void> set(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_prefix$key', value);
    await load();
  }
}
