import '../../core/feature_flags.dart';
import 'ai_result.dart';
import 'rules_classifier.dart';

/// On-device alert classification wrapper (zero FirebaseFunctions).
class AiClient {
  Future<AiResult<AlertSuggestion>> classifyAlert(String text) async {
    if (!FeatureFlags.instance.aiAlertAssist) return const AiDisabled();
    return AiSuccess(classifyAlertText(text));
  }
}
