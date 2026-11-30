import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/locale_controller.dart';
import 'assistant_local.dart';

/// Fast text-only fallback when Gemini is slow or unavailable.
/// Keys come from `--dart-define=GROQ_API_KEY=...` or `OPENROUTER_API_KEY=...`.
class LlmFallback {
  LlmFallback._();
  static final LlmFallback instance = LlmFallback._();

  static const _groqKey = String.fromEnvironment('GROQ_API_KEY');
  static const _openRouterKey = String.fromEnvironment('OPENROUTER_API_KEY');

  bool get isConfigured => _groqKey.isNotEmpty || _openRouterKey.isNotEmpty;

  String get _kbBlock => kOfflineKb
      .where((c) => c.id != 'refuse-harm')
      .map((c) => '[${c.title}] ${c.text}')
      .join('\n');

  String _system({String? contextBlock}) {
    final bn = LocaleController.instance.languageCode == 'bn';
    final lang = bn
        ? 'Reply ONLY in Bangla script (বাংলা). English only for proper nouns like 999 or bKash.'
        : 'Reply ONLY in clear English.';
    final ctx = (contextBlock == null || contextBlock.trim().isEmpty)
        ? ''
        : '\nCURRENT CONTEXT\n$contextBlock\n';
    return '''
You are "Pashe Achi Assistant", a calm safety guide for people in Bangladesh.
RULES
1. If anyone may be in immediate danger, your FIRST sentence tells them to press SOS in the app or call 999.
2. For facts and phone numbers use ONLY the VERIFIED NOTES. Never invent a phone number.
3. $lang
4. At most 6 short lines. No medical diagnosis, no legal advice.
5. Refuse anything that helps hurt people, stalk someone, or avoid police.
6. Never claim you contacted emergency services.
$ctx
VERIFIED NOTES
$_kbBlock
''';
  }

  /// Returns reply text plus which free provider answered.
  Future<({String text, String provider})?> completeWithProvider(
    String question, {
    String? contextBlock,
  }) async {
    final system = _system(contextBlock: contextBlock);
    if (_groqKey.isNotEmpty) {
      final text = await _openAiCompatible(
        uri: Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        apiKey: _groqKey,
        model: 'llama-3.1-8b-instant',
        system: system,
        question: question,
      );
      if (text != null && text.isNotEmpty) {
        return (text: text, provider: 'groq');
      }
    }
    if (_openRouterKey.isNotEmpty) {
      final text = await _openAiCompatible(
        uri: Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
        apiKey: _openRouterKey,
        model: 'meta-llama/llama-3.1-8b-instruct:free',
        system: system,
        question: question,
        extraHeaders: {
          'HTTP-Referer': 'https://pasheachi.app',
          'X-Title': 'Pashe Achi',
        },
      );
      if (text != null && text.isNotEmpty) {
        return (text: text, provider: 'openrouter');
      }
    }
    return null;
  }

  Future<String?> complete(String question, {String? contextBlock}) async {
    final result = await completeWithProvider(question, contextBlock: contextBlock);
    return result?.text;
  }

  Future<String?> _openAiCompatible({
    required Uri uri,
    required String apiKey,
    required String model,
    required String system,
    required String question,
    Map<String, String>? extraHeaders,
  }) async {
    try {
      final response = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
              ...?extraHeaders,
            },
            body: jsonEncode({
              'model': model,
              'temperature': 0.3,
              'max_tokens': 400,
              'messages': [
                {'role': 'system', 'content': system},
                {'role': 'user', 'content': question},
              ],
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final body = jsonDecode(response.body);
      if (body is! Map) return null;
      final choices = body['choices'];
      if (choices is! List || choices.isEmpty) return null;
      final message = choices.first['message'];
      if (message is! Map) return null;
      final content = message['content']?.toString().trim();
      return (content == null || content.isEmpty) ? null : content;
    } catch (_) {
      return null;
    }
  }
}
