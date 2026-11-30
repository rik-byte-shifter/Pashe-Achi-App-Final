import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_colors.dart';
import '../../core/feature_flags.dart';
import '../../core/locale_controller.dart';
import '../../models/danger_alert.dart';
import '../../services/ai/ai_consent.dart';
import '../../services/ai/assistant_context.dart';
import '../../services/ai/gemini_assistant.dart';
import '../../services/ai/risk_service.dart';
import '../../services/danger_alert_service.dart';
import '../../services/hazards/hazard_aggregator.dart';
import '../../services/hazards/resilience_score.dart';
import '../../services/routing/safe_places_service.dart';
import '../../views/profile/ai_privacy_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';
import 'safe_route_screen.dart';
import 'sos_screen.dart';

class _Bubble {
  _Bubble({
    required this.isUser,
    required this.text,
    this.reply,
  });

  final bool isUser;
  final String text;
  final AssistantReply? reply;
}

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key, this.launch});

  final AssistantLaunchContext? launch;

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final List<_Bubble> _bubbles = [];
  final _controller = TextEditingController();
  final _scamController = TextEditingController();
  final _scroll = ScrollController();
  final _stt = SpeechToText();
  final _tts = FlutterTts();

  bool _loading = false;
  bool _listening = false;
  bool _showScamBox = false;
  bool _speakReplies = true;
  bool _crisisMode = false;
  bool _bootstrapped = false;

  static const _chips = <(String, String)>[
    ('Waterlogging & Flood', 'What is the waterlogging and flood risk near me?'),
    ('Nearest hospital', 'Find the nearest safe hospital and route'),
    ('Nearest fire station', 'Find the nearest fire station'),
    ('Area stress brief', 'Give me a personal area stress and drainage brief'),
    ('Is this SMS a scam?', 'Help me check if a message is a scam'),
    ('Am I safe here?', 'Am I safe here right now based on community reports?'),
    ('Help me now', 'Help me now'),
  ];

  bool get _cloudOn =>
      FeatureFlags.instance.safetyAssistant || AiConsent.instance.safetyAssistant;

  @override
  void initState() {
    super.initState();
    GeminiAssistant.instance.toolRunner = _runTool;
    GeminiAssistant.instance.applyLaunchContext(widget.launch);
    if (widget.launch?.scamText != null && widget.launch!.scamText!.trim().isNotEmpty) {
      _scamController.text = widget.launch!.scamText!;
      _showScamBox = true;
      GeminiAssistant.instance.scamDraft = widget.launch!.scamText;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _controller.dispose();
    _scamController.dispose();
    _scroll.dispose();
    _stt.stop();
    _tts.stop();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    if (_bootstrapped) return;
    _bootstrapped = true;
    // One-time wipe of old Dhaka sample caches from previous builds.
    await SafePlacesService.clearCaches();

    final welcome = LocaleController.instance.languageCode == 'bn'
        ? 'আমি পাশে আছি সহায়ক। বিপদে থাকলে SOS বা 999 ব্যবহার করুন। নিচের দ্রুত প্রশ্নগুলো চাপুন, অথবা লিখে/কথা বলে জিজ্ঞাসা করুন।'
        : 'I am the Pashe Achi safety assistant. If you are in danger, use SOS or call 999. Tap a quick question, or type / speak.';
    setState(() {
      _bubbles.add(_Bubble(isUser: false, text: welcome));
    });

    final wantBrief = widget.launch?.requestDailyBrief == true ||
        FeatureFlags.instance.areaDigest ||
        AiConsent.instance.areaDigest;
    if (wantBrief) {
      await _loadDailyBrief();
    }

    final seed = widget.launch?.seedMessage?.trim();
    if (seed != null && seed.isNotEmpty) {
      if (looksLikeScamQuery(seed)) {
        setState(() => _showScamBox = true);
      }
      if (widget.launch?.autoSendSeed == true) {
        await _send(seed);
      } else {
        _controller.text = seed;
      }
    }
  }

  Future<void> _loadDailyBrief() async {
    try {
      final alerts = await DangerAlertService().getActiveAlerts().first.timeout(
            const Duration(seconds: 8),
            onTimeout: () => <DangerAlert>[],
          );
      final counts = <String, int>{};
      final since = DateTime.now().subtract(const Duration(hours: 24));
      for (final alert in alerts) {
        if (alert.timestamp.toDate().isAfter(since)) {
          counts[alert.alertType] = (counts[alert.alertType] ?? 0) + 1;
        }
      }
      final brief = await GeminiAssistant.instance.dailyBrief(countsByType: counts);
      if (!mounted) return;
      setState(() {
        _bubbles.add(_Bubble(isUser: false, text: brief.text, reply: brief));
      });
      _scrollToEnd();
    } catch (_) {
      // Brief is optional; chat still works.
    }
  }

  Future<Map<String, Object?>> _runTool(String name, Map<String, Object?> args) async {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    if (name == 'nearest_safe_places') {
      final kind = (args['kind'] as String?) ?? 'police';
      final places = await SafePlacesService().nearest(position.latitude, position.longitude, kind);
      if (places.isNotEmpty) {
        GeminiAssistant.instance.addAction(AssistantAction(
          'Route to ${places.first.name}',
          'route',
          {'lat': places.first.lat, 'lng': places.first.lng},
        ));
      }
      return {
        'user_lat': position.latitude,
        'user_lng': position.longitude,
        'places': [
          for (final place in places.take(5))
            {
              'name': place.name,
              'distance_m': place.distanceM.round(),
              'lat': place.lat,
              'lng': place.lng,
              'isDemo': place.isDemo,
              if (place.note != null) 'note': place.note,
            },
        ],
      };
    }
    if (name == 'area_risk') {
      await RiskService.instance.loadAround(position.latitude, position.longitude);
      final cell = RiskService.instance.cellAt(position.latitude, position.longitude);
      return {
        'band': cell?.band ?? 'unknown',
        'dominant_type': cell?.dominantType ?? 'none',
        'note': 'Based on community reports, not official data',
      };
    }
    if (name == 'hazards_now' || name == 'resilience_score') {
      final snapshot = await HazardAggregator().load(position.latitude, position.longitude);
      if (name == 'hazards_now') {
        return {
          'fetchedAt': snapshot.fetchedAt.toIso8601String(),
          'components': [
            for (final item in snapshot.components)
              {
                'id': item.id,
                'score': item.score,
                'band': item.band,
                'source': item.source,
                'kind': item.kind,
                'detail': item.detail,
              },
          ],
        };
      }
      final result = computeResilience(snapshot, const ResilienceWeights());
      return {
        'score': result.score,
        'band': result.band,
        'why': result.why,
      };
    }
    if (name == 'nearest_shelter') {
      final places = await SafePlacesService().nearest(position.latitude, position.longitude, 'shelter');
      return {
        'places': [
          for (final place in places.take(3))
            {'name': place.name, 'distance_m': place.distanceM.round(), 'note': place.note},
        ],
        'note': 'Confirm with local authorities',
      };
    }
    if (name == 'waterlogging_near') {
      final radiusKm = (args['radiusKm'] as num?)?.toDouble() ?? 2.0;
      final alerts = await DangerAlertService().getActiveAlerts().first.timeout(
            const Duration(seconds: 5),
            onTimeout: () => <DangerAlert>[],
          );
      final snapshot = await HazardAggregator().load(position.latitude, position.longitude);
      final floodComponent = snapshot.components.where((c) => c.id == 'flood').firstOrNull;

      return {
        'radius_km': radiusKm,
        'flood_forecast_band': floodComponent?.band ?? 'Unknown',
        'flood_detail': floodComponent?.detail ?? '',
        'active_waterlogging_reports_count': alerts
            .where((a) =>
                a.alertType.toLowerCase().contains('flood') ||
                a.alertType.toLowerCase().contains('water') ||
                a.description.toLowerCase().contains('waterlog'))
            .length,
        'note': 'Community waterlogging and flood forecast overview.',
      };
    }
    if (name == 'plan_route') {
      GeminiAssistant.instance.addAction(const AssistantAction('Open route', 'open_route'));
      return {
        'destination': args['destinationText'] ?? '',
        'note': 'Open Route suggestions to compare walks. Routes may avoid waterlogged reports when available.',
      };
    }
    return {};
  }

  Future<void> _send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _loading) return;

    if (_showScamBox && _scamController.text.trim().isNotEmpty) {
      GeminiAssistant.instance.scamDraft = _scamController.text.trim();
    }

    setState(() {
      _bubbles.add(_Bubble(isUser: true, text: trimmed));
      _loading = true;
      if (looksLikeCrisis(trimmed) || trimmed.toLowerCase().contains('help me now')) {
        _crisisMode = true;
      }
      if (looksLikeScamQuery(trimmed) && !_showScamBox) {
        _showScamBox = true;
      }
    });
    _scrollToEnd();

    final reply = await GeminiAssistant.instance.ask(trimmed);
    if (!mounted) return;
    setState(() {
      _bubbles.add(_Bubble(isUser: false, text: reply.text, reply: reply));
      _loading = false;
      if (reply.crisis) _crisisMode = true;
    });
    _scrollToEnd();

    if (_speakReplies) {
      await _tts.setLanguage(RegExp(r'[\u0980-\u09FF]').hasMatch(reply.text) ? 'bn-BD' : 'en-US');
      await _tts.speak(reply.text);
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _listen() async {
    if (_listening) {
      await _stt.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final ok = await _stt.initialize();
    if (!ok || !mounted) return;
    setState(() => _listening = true);
    final locale = LocaleController.instance.languageCode == 'bn' ? 'bn_BD' : 'en_US';
    await _stt.listen(
      listenOptions: SpeechListenOptions(localeId: locale, partialResults: true),
      onResult: (result) {
        _controller.text = result.recognizedWords;
        if (result.finalResult) {
          final text = _controller.text;
          _controller.clear();
          setState(() => _listening = false);
          _send(text);
        }
      },
    );
  }

  Future<void> _openAction(AssistantAction action) async {
    switch (action.kind) {
      case 'call':
        final number = action.data['number'] ?? '999';
        await launchUrl(Uri.parse('tel:$number'));
      case 'sos':
        if (!mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen()));
      case 'route':
        final lat = (action.data['lat'] as num?)?.toDouble();
        final lng = (action.data['lng'] as num?)?.toDouble();
        if (lat == null || lng == null || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SafeRouteScreen(destLat: lat, destLng: lng)),
        );
      case 'open_route':
        if (!mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const SafeRouteScreen()));
      case 'chip':
        final prompt = action.data['prompt']?.toString();
        if (prompt != null && prompt.isNotEmpty) await _send(prompt);
    }
  }

  Future<void> _enableCloud() async {
    await AiConsent.instance.set('safetyAssistant', true);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('AI helpers enabled for the safety assistant.'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
        titleSpacing: 12,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('Ask help'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppColors.skyAqua,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  _cloudOn ? 'Gemini 2.0 Flash · free tier' : 'Offline notes',
                  style: const TextStyle(fontSize: 11, color: AppColors.skyAqua, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Speak replies'),
            onPressed: () => setState(() => _speakReplies = !_speakReplies),
            icon: Icon(
              _speakReplies ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              color: _speakReplies ? AppColors.skyAqua : Colors.white38,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              style: TextButton.styleFrom(
                backgroundColor: AppColors.neonPink.withValues(alpha: 0.15),
                foregroundColor: AppColors.neonPink,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen())),
              child: Text(
                context.tr('SOS'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_crisisMode) _crisisBanner(context),
          if (!_cloudOn) _consentBanner(context),
          _buildHeaderBanner(context),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final (label, prompt) in _chips)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      backgroundColor: AppColors.surfaceCard,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                      label: Text(context.tr(label), style: const TextStyle(color: Colors.white, fontSize: 12)),
                      onPressed: _loading
                          ? null
                          : () {
                              if (label == 'Is this SMS a scam?') {
                                setState(() => _showScamBox = true);
                              }
                              _send(prompt);
                            },
                    ),
                  ),
              ],
            ),
          ),
          if (_showScamBox) _scamPasteBox(context),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              itemCount: _bubbles.length,
              itemBuilder: (context, index) {
                final bubble = _bubbles[index];
                return _bubbleTile(context, bubble);
              },
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          _composer(context),
        ],
      ),
    );
  }

  Widget _buildHeaderBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.electricSapphire.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.smart_toy_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Pashe Achi AI Copilot'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  context.tr('Powered by Gemini 2.0 Flash · Emergency & Hazard Guide'),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _crisisBanner(BuildContext context) {
    return Material(
      color: const Color(0xFF4A0018),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('Crisis mode: use SOS or call 999 now.'),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.neonPink),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen())),
                    child: Text(context.tr('Open SOS')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: () => launchUrl(Uri.parse('tel:999')),
                    child: Text(context.tr('Call 999')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _consentBanner(BuildContext context) {
    return Material(
      color: AppColors.surfaceCard,
      child: ListTile(
        dense: true,
        title: Text(
          context.tr('Online answers are off. Verified notes still work offline.'),
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        subtitle: Text(
          context.tr('Turn on Safety notes for Gemini tools and smarter replies.'),
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
        trailing: Wrap(
          spacing: 4,
          children: [
            TextButton(onPressed: _enableCloud, child: Text(context.tr('Enable'))),
            IconButton(
              icon: const Icon(Icons.settings, color: Colors.white54, size: 20),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AiPrivacyScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scamPasteBox(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.neonPink.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Paste SMS (never include PIN/OTP)'),
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _showScamBox = false),
                  icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                ),
              ],
            ),
            TextField(
              controller: _scamController,
              maxLines: 3,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: context.tr('Paste the SMS'),
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: AppColors.backgroundDark,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (value) => GeminiAssistant.instance.scamDraft = value,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: _loading
                    ? null
                    : () {
                        final pasted = _scamController.text.trim();
                        if (pasted.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(context.tr('Paste a message first.'))),
                          );
                          return;
                        }
                        GeminiAssistant.instance.scamDraft = pasted;
                        _send(context.tr('Is this SMS a scam?'));
                      },
                child: Text(context.tr('Check scam')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubbleTile(BuildContext context, _Bubble bubble) {
    final isUser = bubble.isUser;
    final align = isUser ? Alignment.centerRight : Alignment.centerLeft;
    final reply = bubble.reply;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: AppColors.accentGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.skyAqua.withValues(alpha: 0.3),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: const Icon(Icons.smart_toy_rounded, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 8),
          ],
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: isUser ? AppColors.primaryGradient : null,
                color: isUser ? null : AppColors.surfaceCard,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: !isUser
                    ? Border.all(
                        color: reply?.crisis == true
                            ? AppColors.neonPink
                            : AppColors.skyAqua.withValues(alpha: 0.2),
                      )
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isUser) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Pashe Achi Copilot',
                          style: TextStyle(color: AppColors.skyAqua, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                        if (reply?.provider != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              reply!.provider!,
                              style: const TextStyle(color: Colors.white60, fontSize: 9, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    bubble.text,
                    style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
                  ),
                  if (reply != null && reply.sources.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${context.tr('Source')}: ${reply.sources.join(', ')}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                  if (reply != null && reply.actions.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final action in reply.actions)
                          ActionChip(
                            elevation: 2,
                            backgroundColor: AppColors.surfaceDark,
                            side: BorderSide(color: AppColors.skyAqua.withValues(alpha: 0.4)),
                            label: Text(
                              context.tr(action.label),
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            onPressed: () => _openAction(action),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _composer(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceCardAlt,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: context.tr('Scam paste'),
              onPressed: () => setState(() => _showScamBox = !_showScamBox),
              icon: Icon(
                Icons.chat_bubble_outline_rounded,
                color: _showScamBox ? AppColors.neonPink : Colors.white60,
                size: 22,
              ),
            ),
            IconButton(
              tooltip: context.tr('Voice'),
              onPressed: _listen,
              icon: Icon(
                _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                color: _listening ? AppColors.neonPink : Colors.white60,
                size: 22,
              ),
            ),
            Expanded(
              child: TextField(
                controller: _controller,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (value) {
                  _controller.clear();
                  _send(value);
                },
                decoration: InputDecoration(
                  hintText: context.tr('Ask in Bangla or English'),
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 14),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
              ),
            ),
            Container(
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.electricSapphire.withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: IconButton(
                onPressed: _loading
                    ? null
                    : () {
                        final text = _controller.text;
                        _controller.clear();
                        _send(text);
                      },
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
