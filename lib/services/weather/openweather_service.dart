import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/openweather_config.dart';

class OpenWeatherCurrent {
  const OpenWeatherCurrent({
    required this.tempC,
    required this.feelsLikeC,
    required this.humidity,
    required this.weatherId,
    required this.description,
    required this.windGustKmh,
  });

  final double tempC;
  final double feelsLikeC;
  final double humidity;
  final int weatherId;
  final String description;
  final double windGustKmh;
}

class OpenWeatherSlot {
  const OpenWeatherSlot({
    required this.at,
    required this.tempC,
    required this.feelsLikeC,
    required this.humidity,
    required this.weatherId,
    required this.rainMm3h,
    required this.windGustKmh,
  });

  final DateTime at;
  final double tempC;
  final double feelsLikeC;
  final double humidity;
  final int weatherId;
  final double rainMm3h;
  final double windGustKmh;
}

class OpenWeatherAir {
  const OpenWeatherAir({
    required this.index,
    required this.pm25,
    required this.approxUsAqi,
  });

  /// OpenWeather 1–5 air quality index.
  final int index;
  final double pm25;

  /// Rough US AQI midpoint used by existing risk banding.
  final int approxUsAqi;
}

class OpenWeatherService {
  OpenWeatherService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Uri _uri(String path, Map<String, String> query) {
    return Uri.parse('${OpenWeatherConfig.baseUrl}$path').replace(
      queryParameters: {
        ...query,
        'appid': OpenWeatherConfig.apiKey,
        'units': OpenWeatherConfig.units,
      },
    );
  }

  Future<OpenWeatherCurrent> current(double lat, double lng) async {
    final response = await _client
        .get(_uri('/weather', {
          'lat': lat.toString(),
          'lon': lng.toString(),
        }))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('OpenWeather current failed (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final main = body['main'] as Map<String, dynamic>? ?? const {};
    final wind = body['wind'] as Map<String, dynamic>? ?? const {};
    final weather = (body['weather'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final first = weather.isNotEmpty ? weather.first : const <String, dynamic>{};
    final gustMs = (wind['gust'] as num?)?.toDouble() ?? (wind['speed'] as num?)?.toDouble() ?? 0;
    return OpenWeatherCurrent(
      tempC: (main['temp'] as num?)?.toDouble() ?? 0,
      feelsLikeC: (main['feels_like'] as num?)?.toDouble() ?? 0,
      humidity: (main['humidity'] as num?)?.toDouble() ?? 0,
      weatherId: (first['id'] as num?)?.toInt() ?? 800,
      description: (first['description'] as String?)?.trim().isNotEmpty == true
          ? _titleCase(first['description'] as String)
          : 'Clear',
      windGustKmh: gustMs * 3.6,
    );
  }

  /// 5-day / 3-hour forecast slots (free tier).
  Future<List<OpenWeatherSlot>> forecast(double lat, double lng) async {
    final response = await _client
        .get(_uri('/forecast', {
          'lat': lat.toString(),
          'lon': lng.toString(),
        }))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('OpenWeather forecast failed (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final list = (body['list'] as List?) ?? const [];
    return list.map((raw) {
      final item = raw as Map<String, dynamic>;
      final main = item['main'] as Map<String, dynamic>? ?? const {};
      final wind = item['wind'] as Map<String, dynamic>? ?? const {};
      final rain = item['rain'] as Map<String, dynamic>? ?? const {};
      final weather = (item['weather'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
      final first = weather.isNotEmpty ? weather.first : const <String, dynamic>{};
      final gustMs = (wind['gust'] as num?)?.toDouble() ?? (wind['speed'] as num?)?.toDouble() ?? 0;
      return OpenWeatherSlot(
        at: DateTime.fromMillisecondsSinceEpoch(
          ((item['dt'] as num?)?.toInt() ?? 0) * 1000,
          isUtc: true,
        ).toLocal(),
        tempC: (main['temp'] as num?)?.toDouble() ?? 0,
        feelsLikeC: (main['feels_like'] as num?)?.toDouble() ?? 0,
        humidity: (main['humidity'] as num?)?.toDouble() ?? 0,
        weatherId: (first['id'] as num?)?.toInt() ?? 800,
        rainMm3h: (rain['3h'] as num?)?.toDouble() ?? 0,
        windGustKmh: gustMs * 3.6,
      );
    }).toList();
  }

  Future<OpenWeatherAir> airPollution(double lat, double lng) async {
    final response = await _client
        .get(_uri('/air_pollution', {
          'lat': lat.toString(),
          'lon': lng.toString(),
        }))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('OpenWeather air failed (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final list = (body['list'] as List?) ?? const [];
    if (list.isEmpty) {
      throw Exception('OpenWeather air empty');
    }
    final first = list.first as Map<String, dynamic>;
    final main = first['main'] as Map<String, dynamic>? ?? const {};
    final components = first['components'] as Map<String, dynamic>? ?? const {};
    final index = (main['aqi'] as num?)?.toInt() ?? 1;
    return OpenWeatherAir(
      index: index,
      pm25: (components['pm2_5'] as num?)?.toDouble() ?? 0,
      approxUsAqi: _openWeatherAqiToUs(index),
    );
  }

  /// Spread each 3-hour rain total across three hourly buckets for UI charts.
  static List<double> hourlyRainFromSlots(List<OpenWeatherSlot> slots, {int hours = 12}) {
    final out = <double>[];
    for (final slot in slots) {
      final perHour = slot.rainMm3h / 3;
      out.addAll([perHour, perHour, perHour]);
      if (out.length >= hours) break;
    }
    while (out.length < hours) {
      out.add(0);
    }
    return out.take(hours).toList();
  }

  static bool isThunderstorm(int weatherId) => weatherId >= 200 && weatherId < 300;

  static int _openWeatherAqiToUs(int index) {
    switch (index) {
      case 1:
        return 25;
      case 2:
        return 75;
      case 3:
        return 125;
      case 4:
        return 175;
      default:
        return 300;
    }
  }

  static String _titleCase(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}
