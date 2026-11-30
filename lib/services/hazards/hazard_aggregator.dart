import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/logger.dart';
import '../../models/hazard_snapshot.dart';
import '../ai/on_device/flood_lstm_predictor.dart';
import '../ai/risk_service.dart';
import '../weather/open_meteo_service.dart';
import '../weather/openweather_service.dart';
import 'heat_index.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class HazardAggregator {
  HazardAggregator({
    OpenWeatherService? weather,
    OpenMeteoService? openMeteo,
  })  : _weather = weather ?? OpenWeatherService(),
        _openMeteo = openMeteo ?? OpenMeteoService();

  final OpenWeatherService _weather;
  final OpenMeteoService _openMeteo;

  Future<HazardSnapshot> load(double lat, double lng) async {
    final now = DateTime.now();
    final components = <HazardComponent>[];
    var hourlyRain = <double>[];
    var hourlyLabels = <String>[];
    var hourlyProb = <int>[];
    var rainSource = 'none';

    OpenMeteoHourly? meteo;
    try {
      meteo = await _openMeteo.hourly(lat, lng, hours: 24);
      hourlyRain = meteo.precipitationMm.take(12).toList();
      while (hourlyRain.length < 12) {
        hourlyRain.add(0);
      }
      hourlyLabels = OpenMeteoService.hourLabels(meteo.times, hours: 12);
      hourlyProb = meteo.precipProbability.take(12).toList();
      rainSource = 'open-meteo';
    } catch (error, stack) {
      appLog('Open-Meteo hourly failed', error, stack);
    }

    OpenWeatherCurrent? current;
    List<OpenWeatherSlot> slots = const [];
    try {
      current = await _weather.current(lat, lng);
      slots = await _weather.forecast(lat, lng);
      if (rainSource == 'none') {
        hourlyRain = OpenWeatherService.hourlyRainFromSlots(slots);
        hourlyLabels = [
          for (var i = 0; i < hourlyRain.length; i++)
            DateTime.now().add(Duration(hours: i)).hour.toString().padLeft(2, '0'),
        ];
        rainSource = 'openweather';
      }
    } catch (error, stack) {
      appLog('OpenWeather forecast failed', error, stack);
    }

    // —— Flood / rain (prefer true hourly precip from Open-Meteo) ——
    try {
      final rain3 = meteo?.rainNext3h ??
          (slots.isEmpty ? 0.0 : slots.first.rainMm3h);
      final rain6 = meteo?.rainNext6h ??
          FloodLstmPredictor.sumRain(hourlyRain, 6);
      final rain12 = meteo?.rainNext12h ??
          FloodLstmPredictor.sumRain(hourlyRain, 12);
      final rain24 = meteo?.rainNext24h ??
          slots.take(8).fold<double>(0, (a, b) => a + b.rainMm3h);
      final humidity = meteo?.humidityNow ?? current?.humidity ?? 70;
      final apiFlood = rainRiskScore(next3hMm: rain3, next24hMm: rain24);

      final floodModel = FloodLstmPredictor.instance;
      await floodModel.init();
      double elev = floodModel.elevationProxy(lat, lng);
      try {
        final liveElev = await _openMeteo.elevationMeters(lat, lng);
        if (liveElev != null) elev = liveElev;
      } catch (_) {}

      final lstm = await floodModel.predict(
        rain3hMm: rain3,
        rain6hMm: rain6,
        rain12hMm: rain12,
        humidityPct: humidity,
        elevationM: elev,
      );
      final flood = FloodLstmPredictor.fuseScore(
        apiScore: apiFlood,
        probability: lstm.probability,
      );
      final peakHour = hourlyRain.isEmpty
          ? 0.0
          : hourlyRain.reduce((a, b) => a > b ? a : b);
      final sourceLabel = rainSource == 'open-meteo'
          ? (lstm.source == 'tflite'
              ? 'Open-Meteo hourly + on-device flood model'
              : 'Open-Meteo hourly + local flood heuristic')
          : (lstm.source == 'tflite'
              ? 'OpenWeather + on-device flood model'
              : 'OpenWeather Forecast + local flood heuristic');
      components.add(HazardComponent(
        id: 'flood',
        label: L10n.t('Flood / rain'),
        score: flood,
        band: FloodLstmPredictor.bandForScore(flood),
        source: sourceLabel,
        kind: 'Forecast',
        detail:
            'Next 12 h ${rain12.toStringAsFixed(1)} mm · peak ${peakHour.toStringAsFixed(1)} mm/h · '
            'elev ${elev.round()} m · P(flood)=${(lstm.probability * 100).round()}% (${lstm.source}).',
        fetchedAt: now,
      ));
    } catch (error, stack) {
      appLog('Flood score failed', error, stack);
      components.add(_missing('flood', 'Flood / rain', 'Open-Meteo / OpenWeather'));
    }

    // —— Heat ——
    try {
      final temp = current?.tempC ?? meteo?.tempNow;
      final humidity = current?.humidity ?? meteo?.humidityNow;
      if (temp == null || humidity == null) {
        throw Exception('No temperature/humidity');
      }
      final hi = heatIndexC(tempC: temp, relativeHumidity: humidity);
      final heat = heatRiskScore(hi);
      final feels = current?.feelsLikeC ?? hi;
      components.add(HazardComponent(
        id: 'heat',
        label: L10n.t('Heat'),
        score: heat,
        band: heatBand(hi),
        source: current != null ? 'OpenWeather + NWS heat index' : 'Open-Meteo + NWS heat index',
        kind: 'Observed',
        detail: 'Heat index ${hi.toStringAsFixed(1)}°C · feels like ${feels.toStringAsFixed(1)}°C',
        fetchedAt: now,
      ));
    } catch (error, stack) {
      appLog('Heat score failed', error, stack);
      components.add(_missing('heat', 'Heat', 'OpenWeather / Open-Meteo'));
    }

    // —— Cold Wave (শৈত্যপ্রবাহ — BMD thresholds: <=10°C mild, <=8°C moderate, <=6°C severe, <=4°C extreme) ——
    try {
      final nowTemp = current?.tempC ?? meteo?.tempNow;
      final min24 = meteo?.minTemp24h ?? nowTemp;
      if (nowTemp == null || min24 == null) {
        throw Exception('No temperature');
      }
      final refTemp = min24 < nowTemp ? min24 : nowTemp;
      int coldScore;
      String coldBand;
      String bmdLevel;
      if (refTemp <= 4.0) {
        coldScore = 95;
        coldBand = 'Severe';
        bmdLevel = 'Extreme cold wave (≤4°C)';
      } else if (refTemp <= 6.0) {
        coldScore = 80;
        coldBand = 'Severe';
        bmdLevel = 'Severe cold wave (≤6°C)';
      } else if (refTemp <= 8.0) {
        coldScore = 65;
        coldBand = 'High';
        bmdLevel = 'Moderate cold wave (≤8°C)';
      } else if (refTemp <= 10.0) {
        coldScore = 45;
        coldBand = 'Moderate';
        bmdLevel = 'Mild cold wave (≤10°C)';
      } else if (refTemp <= 14.0) {
        coldScore = 20;
        coldBand = 'Low';
        bmdLevel = 'Cool weather';
      } else {
        coldScore = 5;
        coldBand = 'Low';
        bmdLevel = 'No cold wave';
      }
      components.add(HazardComponent(
        id: 'cold_wave',
        label: L10n.t('Cold Wave'),
        score: coldScore,
        band: coldBand,
        source: meteo != null ? 'Open-Meteo + OpenWeather (BMD)' : 'OpenWeather (BMD)',
        kind: 'Observed + 24h min',
        detail: '$bmdLevel · Now ${nowTemp.toStringAsFixed(1)}°C · 24h min ${min24.toStringAsFixed(1)}°C',
        fetchedAt: now,
      ));
    } catch (error, stack) {
      appLog('Cold wave score failed', error, stack);
      components.add(_missing('cold_wave', 'Cold Wave', 'Open-Meteo / OpenWeather'));
    }

    // —— Storm ——
    try {
      final near = slots.take(4).toList();
      final stormyOw = near.any((slot) => OpenWeatherService.isThunderstorm(slot.weatherId)) ||
          (current != null && OpenWeatherService.isThunderstorm(current.weatherId));
      final stormyOm = meteo?.hasThunderSoon ?? false;
      final stormy = stormyOw || stormyOm;
      final gustOw = [
        if (current != null) current.windGustKmh,
        ...near.map((slot) => slot.windGustKmh),
      ].fold<double>(0, (a, b) => a > b ? a : b);
      final gust = [gustOw, meteo?.peakGustKmh ?? 0].fold<double>(0, (a, b) => a > b ? a : b);
      final storm = stormy ? 80 : gust > 60 ? 55 : gust > 40 ? 30 : 10;
      components.add(HazardComponent(
        id: 'storm',
        label: L10n.t('Storm'),
        score: storm,
        band: storm >= 70 ? 'High' : storm >= 40 ? 'Moderate' : 'Low',
        source: meteo != null ? 'Open-Meteo + OpenWeather' : 'OpenWeather conditions',
        kind: 'Forecast',
        detail: stormy ? 'Thunderstorm conditions in the next hours.' : 'Peak gust ${gust.round()} km/h',
        fetchedAt: now,
      ));
    } catch (error, stack) {
      appLog('Storm score failed', error, stack);
      components.add(_missing('storm', 'Storm', 'OpenWeather / Open-Meteo'));
    }

    try {
      final air = await _weather.airPollution(lat, lng);
      final score = aqiRiskScore(air.approxUsAqi);
      components.add(HazardComponent(
        id: 'air',
        label: L10n.t('Air'),
        score: score,
        band: score >= 85 ? 'Severe' : score >= 70 ? 'High' : score >= 50 ? 'Moderate' : 'Low',
        source: 'OpenWeather Air Pollution',
        kind: 'Observed',
        detail: 'OW AQI ${air.index}/5 (~US ${air.approxUsAqi}) · PM2.5 ${air.pm25.toStringAsFixed(1)}',
        fetchedAt: now,
      ));
    } catch (error, stack) {
      appLog('Air quality failed', error, stack);
      components.add(_missing('air', 'Air', 'OpenWeather Air Pollution'));
    }

    try {
      await RiskService.instance.loadAround(lat, lng);
      final cell = RiskService.instance.cellAt(lat, lng);
      final score = cell == null || cell.band == 'unknown'
          ? -1
          : cell.band == 'high'
              ? 80
              : cell.band == 'moderate'
                  ? 50
                  : 20;
      components.add(HazardComponent(
        id: 'community',
        label: L10n.t('Community reports'),
        score: score,
        band: score < 0
            ? 'insufficient data'
            : cell!.band == 'high'
                ? 'High'
                : cell.band == 'moderate'
                    ? 'Moderate'
                    : 'Low',
        source: 'risk_cells',
        kind: 'Community report',
        detail: score < 0 ? 'No reports yet in this cell.' : 'Dominant: ${cell!.dominantType}',
        fetchedAt: now,
      ));
    } catch (error, stack) {
      appLog('Community risk failed', error, stack);
      components.add(_missing('community', 'Community reports', 'risk_cells'));
    }

    try {
      final flood = await http
          .get(Uri.parse(
            'https://flood-api.open-meteo.com/v1/flood?latitude=$lat&longitude=$lng'
            '&daily=river_discharge&forecast_days=3',
          ))
          .timeout(const Duration(seconds: 12));
      if (flood.statusCode == 200) {
        final daily = jsonDecode(flood.body)['daily'] as Map<String, dynamic>?;
        final discharge = (daily?['river_discharge'] as List?)?.cast<num>();
        if (discharge != null && discharge.isNotEmpty) {
          final peak = discharge.fold<num>(0, (a, b) => a > b ? a : b).toDouble();
          final score = peak > 1000 ? 70 : peak > 400 ? 45 : 15;
          components.add(HazardComponent(
            id: 'river',
            label: L10n.t('River flood outlook'),
            score: score,
            band: score >= 70 ? 'High' : score >= 45 ? 'Moderate' : 'Low',
            source: 'Open-Meteo Flood (GloFAS)',
            kind: 'Model estimate',
            detail: 'Peak modelled river discharge ${peak.toStringAsFixed(0)} m³/s (next days).',
            fetchedAt: now,
          ));
        }
      }
    } catch (error, stack) {
      appLog('Flood outlook failed', error, stack);
    }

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
        final mag = (features.first['properties']['mag'] as num).toDouble();
        components.add(HazardComponent(
          id: 'quake',
          label: L10n.t('Earthquake'),
          score: mag >= 5 ? 75 : 45,
          band: mag >= 5 ? 'High' : 'Moderate',
          source: 'USGS',
          kind: 'Observed',
          detail: 'M${mag.toStringAsFixed(1)} within 300 km in the last 24 h',
          fetchedAt: now,
        ));
      }
    } catch (error, stack) {
      appLog('USGS failed', error, stack);
    }

    try {
      final gdacs = await http
          .get(Uri.parse('https://www.gdacs.org/gdacsapi/api/events/geteventlist/SEARCH?alertlevel=Orange;Red'))
          .timeout(const Duration(seconds: 12));
      if (gdacs.statusCode == 200) {
        final body = jsonDecode(gdacs.body);
        final features = body is Map && body['features'] is List ? body['features'] as List : const [];
        final hit = features.any((feature) {
          final props = feature['properties'] as Map<String, dynamic>?;
          final name =
              '${props?['name'] ?? ''} ${props?['country'] ?? ''} ${props?['htmldescription'] ?? ''}'.toLowerCase();
          return name.contains('bangladesh') || name.contains('bay of bengal');
        });
        if (hit) {
          components.add(HazardComponent(
            id: 'cyclone',
            label: L10n.t('Cyclone / major alert'),
            score: 85,
            band: 'Severe',
            source: 'GDACS',
            kind: 'Observed',
            detail: 'An Orange/Red GDACS event mentions Bangladesh or the Bay of Bengal.',
            fetchedAt: now,
          ));
        }
      }
    } catch (error, stack) {
      appLog('GDACS failed', error, stack);
    }

    return HazardSnapshot(
      latitude: lat,
      longitude: lng,
      components: components,
      hourlyRainMm: hourlyRain,
      hourlyRainLabels: hourlyLabels,
      hourlyPrecipProbability: hourlyProb,
      rainSource: rainSource,
      fetchedAt: now,
    );
  }

  HazardComponent _missing(String id, String label, String source) {
    return HazardComponent(
      id: id,
      label: label,
      score: -1,
      band: 'insufficient data',
      source: source,
      kind: 'Forecast',
      detail: 'Data unavailable',
      fetchedAt: DateTime.now(),
    );
  }
}
