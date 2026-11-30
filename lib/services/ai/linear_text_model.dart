import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

class TextPrediction {
  const TextPrediction(this.label, this.confidence, this.probs);
  final String label;
  final double confidence;
  final Map<String, double> probs;
}

/// TF-IDF (char_wb 2-4 grams) + multinomial logistic regression, exported from scikit-learn.
class LinearTextModel {
  LinearTextModel._(this._vocab, this._idf, this.classes, this._coef, this._intercept);

  final Map<String, int> _vocab;
  final List<double> _idf;
  final List<String> classes;
  final List<List<double>> _coef;
  final List<double> _intercept;

  static Future<LinearTextModel> loadAsset(String path) async =>
      LinearTextModel.fromJson(jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>);

  factory LinearTextModel.fromJson(Map<String, dynamic> j) => LinearTextModel._(
        (j['vocab'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toInt())),
        (j['idf'] as List).map((e) => (e as num).toDouble()).toList(),
        (j['classes'] as List).map((e) => e.toString()).toList(),
        (j['coef'] as List).map((r) => (r as List).map((e) => (e as num).toDouble()).toList()).toList(),
        (j['intercept'] as List).map((e) => (e as num).toDouble()).toList(),
      );

  /// Re-implementation of scikit-learn's `_char_wb_ngrams`.
  static Iterable<String> charWbNgrams(String text, {int minN = 2, int maxN = 4}) sync* {
    final doc = text.toLowerCase().replaceAll(RegExp(r'\s\s+'), ' ');
    for (final raw in doc.split(RegExp(r'\s+'))) {
      if (raw.isEmpty) continue;
      final w = ' $raw ';
      final len = w.length;
      for (var n = minN; n <= maxN; n++) {
        var offset = 0;
        yield w.substring(offset, math.min(offset + n, len));
        while (offset + n < len) {
          offset++;
          yield w.substring(offset, offset + n);
        }
        if (offset == 0) break;
      }
    }
  }

  TextPrediction predict(String text) {
    final counts = <int, double>{};
    for (final g in charWbNgrams(text)) {
      final i = _vocab[g];
      if (i != null) counts[i] = (counts[i] ?? 0) + 1;
    }
    final feats = <int, double>{};
    var norm = 0.0;
    counts.forEach((i, c) {
      final v = (1 + math.log(c)) * _idf[i];
      feats[i] = v;
      norm += v * v;
    });
    norm = norm == 0 ? 1 : math.sqrt(norm);

    final logits = List<double>.generate(classes.length, (k) {
      var s = _intercept[k];
      feats.forEach((i, v) => s += _coef[k][i] * v / norm);
      return s;
    });
    final maxLogit = logits.reduce(math.max);
    final exps = logits.map((l) => math.exp(l - maxLogit)).toList();
    final sum = exps.fold<double>(0, (a, b) => a + b);
    final probs = {for (var k = 0; k < classes.length; k++) classes[k]: exps[k] / sum};
    final best = probs.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return TextPrediction(best.key, best.value, probs);
  }
}
