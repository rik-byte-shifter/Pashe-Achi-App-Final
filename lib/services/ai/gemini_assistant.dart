import 'dart:async';

import '../../core/di/backend_locator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/fair_demo.dart';
import '../../core/feature_flags.dart';
import '../../core/locale_controller.dart';
import '../../l10n/l10n.dart';
import '../safe_timer_service.dart';
import 'ai_consent.dart';
import 'area_digest.dart';
import 'assistant_context.dart';
import 'assistant_local.dart';
import 'gemini_tools.dart';
import 'llm_fallback.dart';
import 'rules_classifier.dart';

class AssistantAction {
  const AssistantAction(this.label, this.kind, [this.data = const {}]);
  final String label;
  final String kind;
  final Map<String, dynamic> data;
}

class AssistantReply {
  const AssistantReply({
    required this.text,
    this.sources = const [],
    this.actions = const [],
    this.fromLlm = false,
    this.crisis = false,
    this.provider,
  });
  final String text;
  final List<String> sources;
  final List<AssistantAction> actions;
  final bool fromLlm;
  final bool crisis;
  final String? provider;
}

typedef ToolRunner = Future<Map<String, Object?>> Function(String name, Map<String, Object?> args);

class GeminiAssistant {
  GeminiAssistant._();
  static final GeminiAssistant instance = GeminiAssistant._();

  static const String _defaultModel = 'gemini-2.0-flash';
  // Chat history is managed per-request on the FastAPI backend.
  ToolRunner? toolRunner;
  final List<AssistantAction> _pendingActions = [];

  /// Situational context attached to the next ask() calls.
  String? alertSummary;
  String? scamDraft;
  String? launchSource;

  bool get cloudAllowed =>
      FeatureFlags.instance.safetyAssistant || AiConsent.instance.safetyAssistant;

  String get _kbBlock => kOfflineKb
      .where((c) => c.id != 'refuse-harm')
      .map((c) => '[${c.title}] ${c.text} (source: ${c.sourceUrl}, verified ${c.lastVerified})')
      .join('\n');

  String get _contextBlock {
    final parts = <String>[];
    final alert = alertSummary?.trim();
    if (alert != null && alert.isNotEmpty) {
      parts.add('Nearby / open alert (no personal names): $alert');
    }
    final scam = scamDraft?.trim();
    if (scam != null && scam.isNotEmpty) {
      parts.add('User pasted a possible scam message (do not ask for PIN/OTP): $scam');
    }
    if (SafeTimerService.instance.isActive) {
      final deadline = SafeTimerService.instance.deadline;
      parts.add(
        'Safe timer is ACTIVE until ${deadline?.toIso8601String() ?? 'unknown'}. '
        'Remind them they can cancel when safe.',
      );
    }
    if (launchSource != null && launchSource!.isNotEmpty) {
      parts.add('Opened from: $launchSource');
    }
    return parts.join('\n');
  }

  String get _system {
    final bn = LocaleController.instance.languageCode == 'bn';
    final langRule = bn
        ? '3. Reply ONLY in Bangla script (বাংলা). Do not use English except unavoidable proper nouns (999, bKash).'
        : '3. Reply ONLY in clear English.';
    final ctx = _contextBlock.isEmpty ? '' : '\nCURRENT CONTEXT\n$_contextBlock\n';
    return '''
You are "Pashe Achi Assistant" (AI Urban Copilot, powered by Gemini 2.0 Flash), a calm disaster-response and safety guide for people in Bangladesh.
AI URBAN COPILOT CAPABILITIES & RULES
1. Natural-Language Emergency Querying: Help users with conversational emergency prompts, such as checking waterlogging/flooding risks near them and finding safe hospital or fire station bypass corridors.
2. Rapid Drainage Load & Area Stress Assessment: Evaluate personal area stress from hazards and community waterlogging reports to diagnose flooding bottlenecks.
3. Safe Transit Corridors: Identify safe, unblocked navigation routes to essential facilities (hospitals, fire stations, police stations) and guide users to open map route screens.
4. Soft Citizen Action Directives: Provide practical, soft guidance for citizens (e.g., "avoid this waterlogged road", "call 999 if stranded", "move to higher ground"). Do not invent municipal dredging or command orders.
5. Immediate Danger: If anyone may be in immediate danger, your FIRST sentence tells them to press SOS in the app or call 999.
6. Grounded Data & Tools: Use tools (`nearest_safe_places`, `waterlogging_near`, `hazards_now`, `area_risk`, `plan_route`) to fetch real data. Never invent phone numbers or coordinates.
$langRule
7. At most 6 short lines. No medical diagnosis, no legal advice.
8. Refuse anything that helps hurt people, stalk someone, or avoid police.
9. For scam questions: never ask for PIN/OTP; tell them not to send money or share codes.
$ctx
VERIFIED NOTES
$_kbBlock
''';
  }

  Future<String?> _askBackendAssistant(String message, {String mode = 'assistant'}) async {
    final resp = await BackendLocator.instance.apiClient
        .post<Map<String, dynamic>>(
          '/assistant/chat',
          data: {
            'message': message,
            'language': LocaleController.instance.languageCode,
            'mode': mode,
          },
        )
        .timeout(const Duration(seconds: 15));
    final reply = resp['reply'] as String?;
    if (reply == null || reply.trim().isEmpty) return null;
    return reply.trim();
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
    final answer = answerFromKb(question);
    return AssistantReply(text: answer.text, sources: answer.sources, provider: 'Offline notes');
  }

  AssistantReply _crisisReply({String? extra}) {
    final bn = LocaleController.instance.languageCode == 'bn';
    final base = bn
        ? 'এটি জরুরি মনে হচ্ছে। এখনই অ্যাপে SOS চাপুন অথবা 999-এ কল করুন।'
        : 'This sounds urgent. Press SOS in the app or call 999 now.';
    final text = (extra == null || extra.trim().isEmpty) ? base : '$base\n$extra';
    return AssistantReply(
      text: text,
      sources: [L10n.t('National emergency 999')],
      crisis: true,
      provider: 'crisis',
      actions: const [
        AssistantAction('Call 999', 'call', {'number': '999'}),
        AssistantAction('Open SOS', 'sos'),
        AssistantAction('Call 109', 'call', {'number': '109'}),
      ],
    );
  }

  bool _numbersGrounded(String answer) {
    final kb = kOfflineKb.map((c) => c.text).join(' ');
    for (final match in RegExp(r'(?<!\d)(\d{3,5})(?!\d)').allMatches(answer)) {
      if (!kb.contains(match.group(1)!)) return false;
    }
    return true;
  }

  void applyLaunchContext(AssistantLaunchContext? ctx) {
    if (ctx == null) return;
    if (ctx.alertSummary != null) alertSummary = ctx.alertSummary;
    if (ctx.scamText != null) scamDraft = ctx.scamText;
    if (ctx.source != null) launchSource = ctx.source;
    resetChat();
  }

  void clearSessionContext() {
    alertSummary = null;
    scamDraft = null;
    launchSource = null;
    resetChat();
  }

  Future<AssistantReply> dailyBrief({required Map<String, int> countsByType}) async {
    final digest = areaDigest(countsByType: countsByType, hours: 24);
    final timerNote = SafeTimerService.instance.isActive
        ? (LocaleController.instance.languageCode == 'bn'
            ? ' আপনার সেফ টাইমার এখন চালু আছে।'
            : ' Your safe timer is currently active.')
        : '';
    final alertNote = (alertSummary == null || alertSummary!.trim().isEmpty)
        ? ''
        : (LocaleController.instance.languageCode == 'bn'
            ? '\nখোলা সতর্কতা: $alertSummary'
            : '\nOpen alert context: $alertSummary');
    final intro = LocaleController.instance.languageCode == 'bn'
        ? 'আজকের সংক্ষিপ্ত ব্রিফ:\n$digest$timerNote$alertNote'
        : 'Today\'s brief:\n$digest$timerNote$alertNote';
    return AssistantReply(
      text: intro,
      sources: const ['Community reports'],
      provider: 'brief',
      actions: const [
        AssistantAction('Am I safe here?', 'chip', {'prompt': 'Am I safe here?'}),
        AssistantAction('Nearest police', 'chip', {'prompt': 'Nearest police'}),
        AssistantAction('Open SOS', 'sos'),
      ],
    );
  }

  Future<AssistantReply> ask(
    String question, {
    String modelName = _defaultModel,
    int? dailyCap,
  }) async {
    final cap = dailyCap ?? (FairDemo.enabled ? 500 : 30);
    final trimmed = question.trim();
    if (trimmed.isEmpty) {
      return AssistantReply(text: L10n.t('Ask in Bangla or English'), provider: 'Offline notes');
    }

    final local = classifyAlertText(trimmed);
    if (local.isEmergencyNow || looksLikeCrisis(trimmed)) {
      return _crisisReply();
    }

    // Run tool shortcut FIRST for place & location safety queries so KB doesn't intercept tool calls
    final toolShortcut = await _localToolShortcut(trimmed);
    if (toolShortcut != null) {
      return toolShortcut;
    }

    final refused = answerFromKb(trimmed);
    if (refused.refused) {
      return AssistantReply(text: refused.text, sources: refused.sources, provider: 'local');
    }

    // Dedicated scam path (paste box or scam-like question).
    final scamBody = scamDraft?.trim();
    if ((scamBody != null && scamBody.isNotEmpty && looksLikeScamQuery(trimmed)) ||
        trimmed.length > 40 && looksLikeScamQuery(trimmed)) {
      final message = (scamBody != null && scamBody.isNotEmpty) ? scamBody : trimmed;
      final scam = await checkScam(message);
      return _scamToReply(scam);
    }

    if (!cloudAllowed) {
      return _offline(trimmed);
    }

    try {
      if (!await _underDailyCap(cap)) {
        final fallback = await _tryFallback(trimmed);
        return fallback ?? _offline(trimmed);
      }
      _pendingActions.clear();
      final text = (await _askBackendAssistant(_augmentQuestion(trimmed))) ?? '';
      if (text.isNotEmpty && _numbersGrounded(text)) {
        return AssistantReply(
          text: text,
          sources: const ['Verified notes'],
          actions: [
            const AssistantAction('Call 999', 'call', {'number': '999'}),
            ..._pendingActions,
          ],
          fromLlm: true,
          provider: 'Pashe Achi Assistant',
        );
      }
    } catch (_) {}
    final fallback = await _tryFallback(trimmed);
    return fallback ?? _offline(trimmed);
  }

  String _augmentQuestion(String question) {
    if (_contextBlock.isEmpty) return question;
    return '$question\n\n(Context for you only, do not repeat verbatim unless useful):\n$_contextBlock';
  }

  bool _isSafeHereQuery(String text) {
    final t = text.toLowerCase();
    return t.contains('am i safe') ||
        t.contains('safe here') ||
        t.contains('area risk') ||
        t.contains('নিরাপদ') ||
        t.contains('এলাকা');
  }

  bool _isNearestPoliceQuery(String text) {
    final t = text.toLowerCase();
    return t.contains('police') || t.contains('পুলিশ');
  }

  bool _isNearestHospitalQuery(String text) {
    final t = text.toLowerCase();
    return t.contains('hospital') || t.contains('হাসপাতাল') || t.contains('clinic') || t.contains('one-stop');
  }

  bool _isNearestFireQuery(String text) {
    final t = text.toLowerCase();
    return t.contains('fire') || t.contains('ফায়ার') || t.contains('দমকল');
  }

  bool _isNearestPharmacyQuery(String text) {
    final t = text.toLowerCase();
    return t.contains('pharmacy') || t.contains('ফার্মেসি') || t.contains('medicine');
  }

  bool _isNearestShelterQuery(String text) {
    final t = text.toLowerCase();
    return t.contains('shelter') || t.contains('আশ্রয়');
  }

  Future<AssistantReply?> _localToolShortcut(String trimmed) async {
    if (toolRunner == null) return null;

    try {
      String? kind;
      String? labelEn;
      String? labelBn;
      if (_isNearestPoliceQuery(trimmed)) {
        kind = 'police';
        labelEn = 'Nearest Police Station';
        labelBn = 'নিকটস্থ পুলিশ স্টেশন';
      } else if (_isNearestHospitalQuery(trimmed)) {
        kind = 'hospital';
        labelEn = 'Nearest Hospital & Emergency Care';
        labelBn = 'নিকটস্থ হাসপাতাল ও জরুরি চিকিৎসা';
      } else if (_isNearestFireQuery(trimmed)) {
        kind = 'fire_station';
        labelEn = 'Nearest Fire Station';
        labelBn = 'নিকটস্থ ফায়ার সার্ভিস স্টেশন';
      } else if (_isNearestPharmacyQuery(trimmed)) {
        kind = 'pharmacy';
        labelEn = 'Nearest Pharmacy';
        labelBn = 'নিকটস্থ ফার্মেসি';
      } else if (_isNearestShelterQuery(trimmed)) {
        kind = 'shelter';
        labelEn = 'Nearest Shelter Point';
        labelBn = 'নিকটস্থ আশ্রয়কেন্দ্র';
      }

      if (kind != null) {
        _pendingActions.clear();
        final out = await toolRunner!('nearest_safe_places', {'kind': kind});
        final places = out['places'];
        final bn = LocaleController.instance.languageCode == 'bn';
        if (places is List && places.isNotEmpty) {
          final lines = places.take(5).map((p) {
            if (p is Map) {
              final dist = p['distance_m'];
              final distStr = (dist is num && dist >= 1000)
                  ? '${(dist / 1000).toStringAsFixed(1)} km'
                  : '$dist m';
              return '• ${p['name']} ($distStr)';
            }
            return '• $p';
          }).join('\n');

          return AssistantReply(
            text: bn
                ? '$labelBn (আপনার GPS থেকে):\n$lines'
                : '$labelEn (from your GPS):\n$lines',
            sources: const ['OpenStreetMap live'],
            provider: 'Tools',
            actions: [
              ..._pendingActions,
              const AssistantAction('Open Safe Route', 'open_route'),
              const AssistantAction('Call 999', 'call', {'number': '999'}),
              const AssistantAction('Open SOS', 'sos'),
            ],
          );
        }
        return AssistantReply(
          text: bn
              ? 'আপনার কাছাকাছি লাইভ $labelBn পাওয়া যায়নি। ইন্টারনেট চেক করে আবার চেষ্টা করুন, অথবা 999-এ কল করুন।'
              : 'No live $labelEn found near your GPS. Check internet and try again, or call 999.',
          sources: const ['OpenStreetMap live'],
          provider: 'Tools',
          actions: const [
            AssistantAction('Call 999', 'call', {'number': '999'}),
            AssistantAction('Open SOS', 'sos'),
          ],
        );
      }

      if (_isSafeHereQuery(trimmed)) {
        _pendingActions.clear();
        final risk = await toolRunner!('area_risk', {});
        final hazards = await toolRunner!('hazards_now', {});
        final band = risk['band']?.toString() ?? 'Low';
        final dominant = risk['dominant_type']?.toString() ?? 'Monsoon flood / traffic';
        final bn = LocaleController.instance.languageCode == 'bn';
        final hazardBits = <String>[];
        final components = hazards['components'];
        if (components is List) {
          for (final item in components.take(4)) {
            if (item is Map) {
              hazardBits.add('${item['id']}: ${item['band'] ?? item['score']}');
            }
          }
        }
        final hazardLine = hazardBits.isEmpty
            ? ''
            : (bn ? '\n• উপাদান: ${hazardBits.join(', ')}' : '\n• Factors: ${hazardBits.join(', ')}');
        final text = bn
            ? 'এলাকা নিরাপত্তা মূল্যায়ন:\n• স্থানীয় ঝুঁকি লেভেল: $band\n• প্রধান বিষয়: $dominant$hazardLine\n\nবিপদে মনে হলে SOS বোতাম চাপুন বা 999-এ কল করুন।'
            : 'Area safety brief:\n• Area risk level: $band\n• Main factors: $dominant$hazardLine\n\nIf you feel unsafe, move to a busier place, use SOS, or call 999.';
        return AssistantReply(
          text: text,
          sources: const ['Community reports & weather hazards'],
          provider: 'Tools',
          actions: const [
            AssistantAction('Open Map', 'open_route'),
            AssistantAction('Call 999', 'call', {'number': '999'}),
            AssistantAction('Open SOS', 'sos'),
          ],
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  AssistantReply _scamToReply(Map<String, dynamic> scam) {
    final verdict = scam['verdict']?.toString() ?? 'suspicious';
    final advice = scam['advice']?.toString() ?? '';
    final reasons = scam['reasons'];
    final reasonText = reasons is List
        ? reasons.map((e) => e.toString()).where((e) => e.isNotEmpty).map((e) => '• $e').join('\n')
        : '';
    final bn = LocaleController.instance.languageCode == 'bn';
    final header = bn ? 'স্ক্যাম যাচাই: ${verdict.toUpperCase()}' : 'Scam check: ${verdict.toUpperCase()}';
    final body = [
      header,
      if (advice.isNotEmpty) advice,
      if (reasonText.isNotEmpty) reasonText,
      bn
          ? 'PIN বা OTP কখনো শেয়ার করবেন না। সন্দেহ হলে 999-এ কল করুন।'
          : 'Never share a PIN or OTP. If money was taken by force, call 999.',
    ].join('\n');
    return AssistantReply(
      text: body,
      sources: [scam['source']?.toString() == 'gemini' ? 'Scam check' : 'Local scam rules'],
      fromLlm: scam['source']?.toString() == 'gemini',
      provider: scam['source']?.toString() ?? 'local',
      actions: const [
        AssistantAction('Call 999', 'call', {'number': '999'}),
        AssistantAction('Open SOS', 'sos'),
      ],
    );
  }

  Future<AssistantReply?> _tryFallback(String question) async {
    if (!cloudAllowed || !LlmFallback.instance.isConfigured) return null;
    final result = await LlmFallback.instance.completeWithProvider(
      question,
      contextBlock: _contextBlock,
    );
    if (result == null || result.text.isEmpty || !_numbersGrounded(result.text)) return null;
    final label = result.provider == 'groq'
        ? 'Groq'
        : result.provider == 'openrouter'
            ? 'OpenRouter'
            : 'Fallback LLM';
    return AssistantReply(
      text: result.text,
      sources: const ['Verified notes'],
      actions: const [
        AssistantAction('Call 999', 'call', {'number': '999'}),
        AssistantAction('Open SOS', 'sos'),
      ],
      fromLlm: true,
      provider: label,
    );
  }

  Future<AssistantReply> askSupport(String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) {
      return AssistantReply(
        text: L10n.t('You can call 999 or 109. The steps on this screen work without internet.'),
        provider: 'local',
      );
    }
    final local = classifyAlertText(trimmed);
    if (local.isEmergencyNow || looksLikeCrisis(trimmed)) {
      return _crisisReply();
    }
    if (!cloudAllowed) return _offline(trimmed);
    try {
      if (!await _underDailyCap(FairDemo.enabled ? 500 : 30)) {
        final fallback = await _tryFallback(trimmed);
        return fallback ?? _offline(trimmed);
      }
      final text = (await _askBackendAssistant(trimmed, mode: 'support')) ?? '';
      if (text.isNotEmpty && _numbersGrounded(text)) {
        return AssistantReply(text: text, sources: const ['Verified notes'], fromLlm: true, provider: 'Pashe Achi Assistant');
      }
    } catch (_) {}
    final fallback = await _tryFallback(trimmed);
    return fallback ?? _offline(trimmed);
  }

  void addAction(AssistantAction action) => _pendingActions.add(action);
  void resetChat() {}
}
