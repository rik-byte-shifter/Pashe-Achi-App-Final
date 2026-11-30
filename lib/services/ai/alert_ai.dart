import 'linear_text_model.dart';
import 'rules_classifier.dart';

class AlertAi {
  AlertAi._();
  static final AlertAi instance = AlertAi._();
  LinearTextModel? _type;
  LinearTextModel? _severity;

  Future<void> init() async {
    try {
      _type = await LinearTextModel.loadAsset('assets/ml/alert_type.json');
      _severity = await LinearTextModel.loadAsset('assets/ml/alert_severity.json');
    } catch (_) {
      _type = null;
      _severity = null;
    }
  }

  /// Rules when the wording is obvious, otherwise the trained model.
  AlertSuggestion suggest(String text) {
    final rules = classifyAlertText(text);
    // Any clear keyword hit wins over the trained model.
    if (rules.isEmergencyNow || rules.confidence >= 0.85 || rules.alertType != 'Other') {
      return rules;
    }
    final typeModel = _type;
    final severityModel = _severity;
    if (typeModel == null || severityModel == null) return rules;
    final type = typeModel.predict(text);
    if (type.confidence < 0.55) return rules;
    final severity = severityModel.predict(text);
    final severityValue = int.tryParse(severity.label) ?? rules.severity;
    return AlertSuggestion(
      alertType: type.label,
      severity: severityValue.clamp(1, 5),
      confidence: type.confidence,
      language: rules.language,
      summary: rules.summary,
      isEmergencyNow: severityValue >= 5,
      reasons: ['Trained model ${(type.confidence * 100).round()}%'],
    );
  }
}
