class HazardComponent {
  const HazardComponent({
    required this.id,
    required this.label,
    required this.score,
    required this.band,
    required this.source,
    required this.kind,
    required this.detail,
    required this.fetchedAt,
  });

  final String id;
  final String label;
  final int score; // -1 = unavailable
  final String band;
  final String source;
  final String kind; // Observed | Forecast | Model estimate | Community report | Scheduled (static)
  final String detail;
  final DateTime fetchedAt;
}

class HazardSnapshot {
  const HazardSnapshot({
    required this.latitude,
    required this.longitude,
    required this.components,
    required this.hourlyRainMm,
    required this.fetchedAt,
    this.hourlyRainLabels = const [],
    this.hourlyPrecipProbability = const [],
    this.rainSource = 'unknown',
  });

  final double latitude;
  final double longitude;
  final List<HazardComponent> components;
  final List<double> hourlyRainMm;
  final DateTime fetchedAt;

  /// Short hour labels for chart (e.g. 15, 16, 17).
  final List<String> hourlyRainLabels;

  /// Optional % chance of rain per hour.
  final List<int> hourlyPrecipProbability;

  /// open-meteo | openweather | none
  final String rainSource;

  HazardComponent? byId(String id) {
    for (final item in components) {
      if (item.id == id) return item;
    }
    return null;
  }

  double get rainNext12hTotal {
    var sum = 0.0;
    final n = hourlyRainMm.length < 12 ? hourlyRainMm.length : 12;
    for (var i = 0; i < n; i++) {
      sum += hourlyRainMm[i];
    }
    return sum;
  }
}
