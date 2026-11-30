import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'fair_demo.dart';
import 'logger.dart';

/// Remote switches for AI features. Every flag defaults to off so the app
/// behaves as it does today until a flag is turned on in Firestore.
/// Pass `--dart-define=FAIR_DEMO=true` to unlock the fair demo surface.
class FeatureFlags {
  FeatureFlags._();
  static final FeatureFlags instance = FeatureFlags._();

  static const String _cacheKey = 'feature_flags_cache_v1';
  static const String _cachedAtKey = 'feature_flags_cached_at_v1';
  static const Duration refreshInterval = Duration(hours: 6);

  bool aiAlertAssist = false;
  bool aiModeration = false;
  bool riskMap = FairDemo.enabled;
  bool safeRoute = FairDemo.enabled;
  bool smartStealth = false;
  bool voiceTrigger = false;
  bool smartNotifications = false;
  bool areaDigest = FairDemo.enabled;
  bool safetyAssistant = FairDemo.enabled;
  bool reportTriage = false;
  bool womenSafety = FairDemo.enabled;
  bool hazardsV2 = true;
  bool waterlogging = true;
  bool floodRouting = false;
  bool safeTimer = FairDemo.enabled;
  bool fakeCall = FairDemo.enabled;
  bool evidence = FairDemo.enabled;
  bool topicPush = true;

  /// Stays false on the free Spark plan. Nearby notifications are written
  /// by the phone. Closed-app fanout uses GitHub Actions FCM topics when topicPush is on.
  bool serverPushFanout = false;

  /// Try signed Cloudinary uploads first. Unsigned preset remains the fallback.
  bool signedUploads = true;

  Future<void> loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) {
        _applyFairDemoOverrides();
        return;
      }
      _apply(jsonDecode(raw) as Map<String, dynamic>);
      _applyFairDemoOverrides();
    } catch (error, stack) {
      appLog('Feature flag cache read failed', error, stack);
      _applyFairDemoOverrides();
    }
  }

  Future<void> refresh({bool force = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedAtMs = prefs.getInt(_cachedAtKey);
      if (!force && cachedAtMs != null) {
        final age = DateTime.now().difference(
          DateTime.fromMillisecondsSinceEpoch(cachedAtMs),
        );
        if (age < refreshInterval) return;
      }

      // Remote flags now come from FastAPI config or cached defaults.
      _applyFairDemoOverrides();
      await prefs.setInt(_cachedAtKey, DateTime.now().millisecondsSinceEpoch);
    } catch (error, stack) {
      appLog('Feature flag refresh failed; using cache', error, stack);
      await loadCache();
      _applyFairDemoOverrides();
    }
  }

  void _apply(Map<String, dynamic> data) {
    aiAlertAssist = _bool(data['aiAlertAssist']);
    aiModeration = _bool(data['aiModeration']);
    riskMap = _bool(data['riskMap']);
    safeRoute = _bool(data['safeRoute']);
    smartStealth = _bool(data['smartStealth']);
    voiceTrigger = _bool(data['voiceTrigger']);
    smartNotifications = _bool(data['smartNotifications']);
    areaDigest = _bool(data['areaDigest']);
    safetyAssistant = _bool(data['safetyAssistant']);
    reportTriage = _bool(data['reportTriage']);
    womenSafety = _bool(data['womenSafety']);
    if (data.containsKey('hazardsV2')) hazardsV2 = _bool(data['hazardsV2']);
    if (data.containsKey('waterlogging')) waterlogging = _bool(data['waterlogging']);
    floodRouting = _bool(data['floodRouting']);
    safeTimer = _bool(data['safeTimer']);
    fakeCall = _bool(data['fakeCall']);
    evidence = _bool(data['evidence']);
    if (data.containsKey('topicPush')) topicPush = _bool(data['topicPush']);
    serverPushFanout = _bool(data['serverPushFanout']);
    if (data.containsKey('signedUploads')) {
      signedUploads = _bool(data['signedUploads']);
    }
  }

  /// Fair builds stay unlocked even when Firestore flags are empty or stale.
  void _applyFairDemoOverrides() {
    if (!FairDemo.enabled) return;
    riskMap = true;
    safeRoute = true;
    areaDigest = true;
    safetyAssistant = true;
    womenSafety = true;
    waterlogging = true;
    floodRouting = true;
    safeTimer = true;
    fakeCall = true;
    evidence = true;
  }

  bool _bool(Object? value) => value == true;
}
