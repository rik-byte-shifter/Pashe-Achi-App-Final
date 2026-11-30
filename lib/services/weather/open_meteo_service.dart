import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/logger.dart';

class OpenMeteoHourly {
  const OpenMeteoHourly({
    required this.times,
    required this.precipitationMm,
    required this.humidityPct,
    required this.precipProbability,
    required this.temperatureC,
    required this.weatherCodes,
    required this.windGustKmh,
  });

  final List<DateTime> times;
  final List<double> precipitationMm;
  final List<double> humidityPct;
  final List<int> precipProbability;
  final List<double> temperatureC;
  final List<int> weatherCodes;
  final List<double> windGustKmh;

  double get rainNext3h => _sum(precipitationMm, 3);
  double get rainNext6h => _sum(precipitationMm, 6);
  double get rainNext12h => _sum(precipitationMm, 12);
  double get rainNext24h => _sum(precipitationMm, 24);

  double get humidityNow => humidityPct.isEmpty ? 70 : humidityPct.first;
  double get tempNow => temperatureC.isEmpty ? 28 : temperatureC.first;
  double get minTemp24h => temperatureC.isEmpty
      ? 28
      : temperatureC.reduce((a, b) => a < b ? a : b);
  int get weatherCodeNow => weatherCodes.isEmpty ? 0 : weatherCodes.first;
  double get peakGustKmh =>
      windGustKmh.isEmpty ? 0 : windGustKmh.take(8).fold<double>(0, (a, b) => a > b ? a : b);

  bool get hasThunderSoon => weatherCodes.take(8).any((c) => c >= 95);

  static double _sum(List<double> values, int n) {
    if (values.isEmpty) return 0;
    final take = n > values.length ? values.length : n;
    var sum = 0.0;
    for (var i = 0; i < take; i++) {
      sum += values[i];
    }
    return sum;
  }
}

/// Free realtime weather for Bangladesh (no API key). Prefer this for rain charts.
class OpenMeteoService {
  OpenMeteoService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<OpenMeteoHourly> hourly(double lat, double lng, {int hours = 24}) async {
    final uri = Uri.parse('https://api.open-meteo.com/v1/forecast').replace(queryParameters: {
      'latitude': lat.toStringAsFixed(4),
      'longitude': lng.toStringAsFixed(4),
      'hourly':
          'precipitation,relative_humidity_2m,precipitation_probability,temperature_2m,weathercode,windgusts_10m',
      'forecast_hours': hours.toString(),
      'timezone': 'Asia/Dhaka',
    });
    final response = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Open-Meteo failed (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final hourly = body['hourly'] as Map<String, dynamic>?;
    if (hourly == null) {
      throw Exception('Open-Meteo hourly missing');
    }

    List<double> asDouble(String key) {
      final list = hourly[key] as List? ?? const [];
      return [
        for (final v in list) (v as num?)?.toDouble() ?? 0.0,
      ];
    }

    List<int> asInt(String key) {
      final list = hourly[key] as List? ?? const [];
      return [
        for (final v in list) (v as num?)?.toInt() ?? 0,
      ];
    }

    final timesRaw = (hourly['time'] as List? ?? const []).cast<dynamic>();
    final times = [
      for (final t in timesRaw) DateTime.tryParse(t.toString()) ?? DateTime.now(),
    ];

    final result = OpenMeteoHourly(
      times: times,
      precipitationMm: asDouble('precipitation'),
      humidityPct: asDouble('relative_humidity_2m'),
      precipProbability: asInt('precipitation_probability'),
      temperatureC: asDouble('temperature_2m'),
      weatherCodes: asInt('weathercode'),
      windGustKmh: asDouble('windgusts_10m'),
    );
    appLog(
      'Open-Meteo hourly ok rain12=${result.rainNext12h.toStringAsFixed(2)} '
      'hum=${result.humidityNow.toStringAsFixed(0)}',
    );
    return result;
  }

  /// SRTM-based elevation (metres) for flood ML.
  Future<double?> elevationMeters(double lat, double lng) async {
    final uri = Uri.parse('https://api.open-meteo.com/v1/elevation').replace(queryParameters: {
      'latitude': lat.toStringAsFixed(4),
      'longitude': lng.toStringAsFixed(4),
    });
    final response = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return null;
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final elev = body['elevation'];
    if (elev is List && elev.isNotEmpty) {
      return (elev.first as num?)?.toDouble();
    }
    if (elev is num) return elev.toDouble();
    return null;
  }

  static List<String> hourLabels(List<DateTime> times, {int hours = 12}) {
    final n = times.length < hours ? times.length : hours;
    return [
      for (var i = 0; i < n; i++) times[i].hour.toString().padLeft(2, '0'),
    ];
  }

  /// WMO weathercode ≥ 95 ≈ thunderstorm / severe convection.
  static bool isThunderCode(int code) => code >= 95;
}
