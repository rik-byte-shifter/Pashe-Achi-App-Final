import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_colors.dart';
import '../../core/geo/haversine.dart';
import '../../services/ai/ai_consent.dart';
import '../../services/ai/assistant_context.dart';
import '../../services/hazard_service.dart';
import '../../services/notification_service.dart';
import '../../services/stealth_sos_service.dart';
import '../home/assistant_screen.dart';
import '../home/scam_check_screen.dart';
import 'gesture_recorder_screen.dart';
import '../home/safe_route_screen.dart';
import '../home/unsafe_areas_screen.dart';
import '../women/scream_screen.dart';
import '../women/women_safety_hub.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class AiPrivacyScreen extends StatefulWidget {
  const AiPrivacyScreen({super.key});

  @override
  State<AiPrivacyScreen> createState() => _AiPrivacyScreenState();
}

class _AiPrivacyScreenState extends State<AiPrivacyScreen> {
  @override
  void initState() {
    super.initState();
    AiConsent.instance.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final consent = AiConsent.instance;
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        title: Text(context.tr('AI & privacy')),
      ),
      body: ListView(
        children: [
          Padding(
            padding: EdgeInsets.all(16),
            child: Text(context.tr('On-device helpers stay off until you opt in. Alert text can be classified on this phone. Exact location, name, phone, and microphone audio are not sent to an AI service. Cloud AI is not used on the free plan.'),
              style: TextStyle(color: Colors.white70),
            ),
          ),
          _switch('Alert suggestions', consent.alertAssist, 'alertAssist', (v) => consent.alertAssist = v),
          _switch('Report areas', consent.riskMap, 'riskMap', (v) => consent.riskMap = v),
          _switch('Route suggestions', consent.safeRoute, 'safeRoute', (v) => consent.safeRoute = v),
          _switch('Area digest', consent.areaDigest, 'areaDigest', (v) => consent.areaDigest = v),
          _switch('Safety notes', consent.safetyAssistant, 'safetyAssistant', (v) => consent.safetyAssistant = v),
          _switch('Feedback suggestions', consent.reportTriage, 'reportTriage', (v) => consent.reportTriage = v),
          _switch('Chat warnings', consent.chatSafety, 'chatSafety', (v) => consent.chatSafety = v),
          _switch('Stealth confirm window', consent.smartStealth, 'smartStealth', (v) async {
            // Persist both flags before restarting so physics fall monitor attaches.
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('ai_consent_smartStealth', v);
            await prefs.setBool('ai_consent_fallDetect', v);
            await AiConsent.instance.load();
            StealthSosService.instance.stopListening();
            await StealthSosService.instance.refreshFromPreferences();
          }),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              context.tr(
                'Fall check uses your phone sensors + the trained gesture.tflite model '
                '(only with a real impact, so scrolling will not spam). '
                'Test: drop onto a bed/cushion, leave still ~1–2 seconds, then Cancel SOS if asked.',
              ),
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
          _switch('Always-on scream detection (On-device ML)', consent.voiceTrigger, 'voiceTrigger', (v) async {
            await StealthSosService.instance.setScreamEnabled(v);
            if (mounted) setState(() {});
          }),
          ListTile(
            title: Text(context.tr('Voice / Scream Detection Meter & Test'), style: const TextStyle(color: Colors.white)),
            subtitle: Text(context.tr('Uses acoustic_model.tflite on-device across the app when enabled. Audio stays on your phone.'),
              style: const TextStyle(color: Colors.white70),
            ),
            trailing: const Icon(Icons.chevron_right, color: Colors.white54),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScreamScreen())),
          ),
          ListTile(
            title: Text(context.tr('Open report areas'), style: TextStyle(color: Colors.white)),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UnsafeAreasScreen())),
          ),
          ListTile(
            title: Text(context.tr('Open route suggestions'), style: TextStyle(color: Colors.white)),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SafeRouteScreen())),
          ),
          ListTile(
            title: Text(context.tr('Open safety notes'), style: TextStyle(color: Colors.white)),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AssistantScreen(
                  launch: AssistantLaunchContext(source: 'privacy', requestDailyBrief: true),
                ),
              ),
            ),
          ),
          _switch('Women safety tools', consent.womenSafety, 'womenSafety', (value) => consent.womenSafety = value),
          ListTile(
            title: Text(context.tr('Open women safety'), style: TextStyle(color: Colors.white)),
            subtitle: Text(context.tr('Hidden until this switch is on. The home card uses the same switch.'), style: TextStyle(color: Colors.white54)),
            onTap: consent.womenSafety
                ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WomenSafetyHub()))
                : null,
          ),
          _switch('Weather hazard notices', consent.weatherAlerts, 'weatherAlerts', (value) {
            consent.weatherAlerts = value;
            if (value) _subscribeHazard();
          }),
          ListTile(
            title: Text(context.tr('Scam check'), style: TextStyle(color: Colors.white)),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScamCheckScreen())),
          ),
          if (kDebugMode)
            ListTile(
              title: Text(context.tr('Gesture recorder'), style: TextStyle(color: Colors.white)),
              subtitle: Text(context.tr('Debug only. Audio is not recorded.'), style: TextStyle(color: Colors.white54)),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GestureRecorderScreen())),
            ),
        ],
      ),
    );
  }

  Future<void> _subscribeHazard() async {
    try {
      final position = await Geolocator.getCurrentPosition();
      var best = 'dhaka';
      var bestKm = double.infinity;
      for (final entry in kDivisions.entries) {
        final km = haversineKm(position.latitude, position.longitude, entry.value.$1, entry.value.$2);
        if (km < bestKm) {
          bestKm = km;
          best = entry.key;
        }
      }
      await NotificationService.subscribeToTopic('hazard_$best');
    } catch (_) {}
  }

  Widget _switch(String title, bool value, String key, FutureOr<void> Function(bool) assign) {
    return SwitchListTile(
      value: value,
      title: Text(title, style: const TextStyle(color: Colors.white)),
      onChanged: (next) async {
        await assign(next);
        setState(() {});
        await AiConsent.instance.set(key, next);
        if (mounted) setState(() {});
      },
    );
  }
}
