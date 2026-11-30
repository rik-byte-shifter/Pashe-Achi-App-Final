import 'on_device/bangla_safety_classifier.dart';

/// Offline / fallback scam heuristics for Bangladesh mobile-money and SMS tricks.
/// Used when Gemini is unavailable so Scam check still returns a useful result.
Map<String, dynamic> checkScamLocal(String message) {
  return checkScamLocalHeuristic(message);
}

/// Prefer on-device BanglaSafety TFLite when loaded; else heuristics.
Future<Map<String, dynamic>> checkScamLocalAsync(String message) {
  return BanglaSafetyClassifier.instance.classifyScam(message);
}
