import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/services/ai/linear_text_model.dart';

void main() {
  test('Dart model matches scikit-learn when export files exist', () {
    final modelFile = File('assets/ml/alert_type.json');
    final parityFile = File('ml/text_classifier/parity.json');
    if (!modelFile.existsSync() || !parityFile.existsSync()) return;
    final model = LinearTextModel.fromJson(jsonDecode(modelFile.readAsStringSync()) as Map<String, dynamic>);
    final cases = jsonDecode(parityFile.readAsStringSync()) as List;
    for (final item in cases) {
      final prediction = model.predict(item['text'] as String);
      expect(prediction.label, item['label']);
      expect((prediction.confidence - (item['confidence'] as num)).abs(), lessThan(1e-3));
    }
  });
}
