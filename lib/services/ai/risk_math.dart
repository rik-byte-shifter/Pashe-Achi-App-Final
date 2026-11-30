import 'dart:math' as math;

/// Community-report risk. Never returns a "safe" label.
enum RiskBand { unknown, few, moderate, high }

const List<int> kSeverityWeights = [0, 1, 2, 4, 7, 10];

double severityWeight(int severity) {
  if (severity < 1 || severity >= kSeverityWeights.length) return 1;
  return kSeverityWeights[severity].toDouble();
}

double timeDecay({required double ageDays, double halfLifeDays = 30}) {
  if (halfLifeDays <= 0) return 0;
  return math.exp(-ageDays / halfLifeDays);
}

double alertRiskContribution({
  required int severity,
  required double trust,
  required double ageDays,
  required bool held,
  required bool duplicateSuppressed,
  double halfLifeDays = 30,
}) {
  if (held || duplicateSuppressed) return 0;
  final boundedTrust = trust.clamp(0.5, 1.0);
  return severityWeight(severity) * boundedTrust * timeDecay(ageDays: ageDays, halfLifeDays: halfLifeDays);
}

/// Cells with fewer than 3 weighted reports stay unknown.
RiskBand riskBand({required double score, required double weightedCount}) {
  if (weightedCount < 3) return RiskBand.unknown;
  if (score < 8) return RiskBand.few;
  if (score < 24) return RiskBand.moderate;
  return RiskBand.high;
}

String riskLabel(RiskBand band) {
  switch (band) {
    case RiskBand.unknown:
      return 'No reports yet';
    case RiskBand.few:
      return 'Few reports';
    case RiskBand.moderate:
      return 'Moderate';
    case RiskBand.high:
      return 'High';
  }
}

class RiskCellScore {
  const RiskCellScore({
    required this.geohash,
    required this.score,
    required this.weightedCount,
    required this.band,
    required this.dominantType,
  });

  final String geohash;
  final double score;
  final double weightedCount;
  final RiskBand band;
  final String dominantType;
}

RiskCellScore scoreCell({
  required String geohash,
  required List<({int severity, double trust, double ageDays, bool held, bool duplicate, String type})> alerts,
}) {
  var score = 0.0;
  var weighted = 0.0;
  final types = <String, double>{};
  for (final alert in alerts) {
    final contribution = alertRiskContribution(
      severity: alert.severity,
      trust: alert.trust,
      ageDays: alert.ageDays,
      held: alert.held,
      duplicateSuppressed: alert.duplicate,
    );
    score += contribution;
    if (contribution > 0) {
      weighted += 1;
      types[alert.type] = (types[alert.type] ?? 0) + contribution;
    }
  }
  var dominant = 'Other';
  var best = 0.0;
  for (final entry in types.entries) {
    if (entry.value > best) {
      best = entry.value;
      dominant = entry.key;
    }
  }
  final band = riskBand(score: score, weightedCount: weighted);
  return RiskCellScore(
    geohash: geohash,
    score: score,
    weightedCount: weighted,
    band: band,
    dominantType: dominant,
  );
}
