import '../../core/di/backend_locator.dart';
import 'scam_check_local.dart';

Future<Map<String, dynamic>?> describePhoto(String path, String alertType) async {
  return null;
}

Future<Map<String, dynamic>> checkScam(String message) async {
  final trimmed = message.trim();
  final local = await checkScamLocalAsync(trimmed);
  if (trimmed.isEmpty || local['verdict'] == 'likely_ok') {
    return local;
  }
  try {
    final res = await BackendLocator.instance.apiClient.post<Map<String, dynamic>>(
      '/assistant/chat',
      data: {
        'message': 'Check if this Bangladesh SMS is a scam (never ask for PIN/OTP): $trimmed',
        'language': 'en',
      },
    );
    if (res['reply'] != null) {
      return {
        ...local,
        'advice': res['reply'].toString(),
        'source': res['provider']?.toString() ?? 'backend',
      };
    }
  } catch (_) {}
  return local;
}
