import '../../models/hazard_snapshot.dart';

class ResilienceWeights {
  const ResilienceWeights({
    this.flood = 30,
    this.heat = 20,
    this.air = 15,
    this.storm = 15,
    this.community = 20,
  });

  final double flood;
  final double heat;
  final double air;
  final double storm;
  final double community;

  double get total => flood + heat + air + storm + community;

  Map<String, double> toMap() => {
        'flood': flood,
        'heat': heat,
        'air': air,
        'storm': storm,
        'community': community,
      };

  factory ResilienceWeights.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const ResilienceWeights();
    return ResilienceWeights(
      flood: (map['flood'] as num?)?.toDouble() ?? 30,
      heat: (map['heat'] as num?)?.toDouble() ?? 20,
      air: (map['air'] as num?)?.toDouble() ?? 15,
      storm: (map['storm'] as num?)?.toDouble() ?? 15,
      community: (map['community'] as num?)?.toDouble() ?? 20,
    );
  }
}

class ResilienceResult {
  const ResilienceResult({required this.score, required this.band, required this.why, required this.used});
  final int? score;
  final String band;
  final String why;
  final Map<String, int> used;
}

ResilienceResult computeResilience(HazardSnapshot snapshot, ResilienceWeights weights) {
  final pairs = <(String, int, double)>[
    ('flood', snapshot.byId('flood')?.score ?? -1, weights.flood),
    ('heat', snapshot.byId('heat')?.score ?? -1, weights.heat),
    ('air', snapshot.byId('air')?.score ?? -1, weights.air),
    ('storm', snapshot.byId('storm')?.score ?? -1, weights.storm),
    ('community', snapshot.byId('community')?.score ?? -1, weights.community),
  ];
  final used = <String, int>{};
  var numerator = 0.0;
  var denom = 0.0;
  for (final (id, score, weight) in pairs) {
    if (score < 0) continue;
    used[id] = score;
    numerator += score * weight;
    denom += weight;
  }
  if (denom <= 0) {
    return const ResilienceResult(score: null, band: 'insufficient data', why: 'No hazard sources responded.', used: {});
  }
  final value = (numerator / denom).round();
  final band = value < 25
      ? 'Low'
      : value < 50
          ? 'Moderate'
          : value < 75
              ? 'High'
              : 'Severe';
  final top = used.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final why = 'Highest driver: ${top.first.key} (${top.first.value}/100). Weights use available sources only.';
  return ResilienceResult(score: value, band: band, why: why, used: used);
}
