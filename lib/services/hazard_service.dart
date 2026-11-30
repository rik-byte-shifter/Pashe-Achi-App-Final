import 'dart:convert';

import 'package:http/http.dart' as http;

import 'weather/openweather_service.dart';

class Hazard {
  Hazard(this.title, this.detail, this.level);
  final String title;
  final String detail;
  final int level;
}

class HazardService {
  HazardService({OpenWeatherService? weather})
      : _weather = weather ?? OpenWeatherService();

  final OpenWeatherService _weather;

  Future<List<Hazard>> check(double lat, double lng) async {
    final out = <Hazard>[];
    try {
      final slots = await _weather.forecast(lat, lng);
      final near = slots.take(2).toList();
      if (near.any((slot) => OpenWeatherService.isThunderstorm(slot.weatherId))) {
        out.add(Hazard(
          'Thunderstorm / lightning likely soon',
          'Go into a solid building. Stay away from open fields, trees, tall poles and water.',
          3,
        ));
      }
      final gust = near.fold<double>(
        0,
        (max, slot) => slot.windGustKmh > max ? slot.windGustKmh : max,
      );
      if (gust > 60) {
        out.add(Hazard(
          'Strong wind gusts',
          'Gusts up to ${gust.round()} km/h expected. Avoid riverbanks and boats.',
          2,
        ));
      }
    } catch (_) {}
    try {
      final since = DateTime.now().toUtc().subtract(const Duration(hours: 24)).toIso8601String();
      final quake = await http
          .get(Uri.parse(
            'https://earthquake.usgs.gov/fdsnws/event/1/query?format=geojson'
            '&latitude=$lat&longitude=$lng&maxradiuskm=300&minmagnitude=4&starttime=$since',
          ))
          .timeout(const Duration(seconds: 12));
      final features = jsonDecode(quake.body)['features'] as List;
      if (features.isNotEmpty) {
        final magnitude = (features.first['properties']['mag'] as num).toDouble();
        out.add(Hazard(
          'Earthquake M${magnitude.toStringAsFixed(1)} nearby in the last 24 h',
          'Be alert for aftershocks. Drop, cover, and hold on.',
          2,
        ));
      }
    } catch (_) {}
    return out;
  }
}

const Map<String, (double, double)> kDivisions = {
  'dhaka': (23.81, 90.41),
  'rajshahi': (24.37, 88.60),
  'khulna': (22.82, 89.55),
  'chattogram': (22.36, 91.78),
  'sylhet': (24.90, 91.87),
  'barishal': (22.70, 90.37),
  'rangpur': (25.74, 89.25),
  'mymensingh': (24.75, 90.40),
};
