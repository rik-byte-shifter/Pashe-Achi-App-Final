import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/geo/haversine.dart';
import '../../core/logger.dart';
import '../synthetic_data_service.dart';

class SafePlace {
  SafePlace(this.name, this.lat, this.lng, this.distanceM, this.kind, {this.note, this.isDemo = false});
  final String name;
  final double lat;
  final double lng;
  final double distanceM;
  final String kind;
  final String? note;
  final bool isDemo;
}

class SafePlacesService {
  static final Map<String, List<SafePlace>> _cache = {};
  static final Map<String, DateTime> _at = {};

  /// Public Overpass mirrors (free). Tried in order on failure / empty.
  /// kumi first — overpass-api.de often returns 406 / rate-limits mobile clients.
  static const _endpoints = <String>[
    'https://overpass.kumi.systems/api/interpreter',
    'https://overpass.openstreetmap.ru/api/interpreter',
    'https://overpass-api.de/api/interpreter',
  ];

  /// Expanding search rings so rural districts (e.g. Bagerhat) still find local POIs.
  static const _radiiM = <int>[6000, 15000, 35000, 60000];

  static const _tags = {
    'police': [
      ['amenity', 'police'],
      ['police', 'station'],
      ['police', 'yes'],
      ['office', 'police'],
    ],
    'hospital': [
      ['amenity', 'hospital'],
      ['amenity', 'clinic'],
      ['healthcare', 'hospital'],
      ['healthcare', 'clinic'],
      ['amenity', 'doctors'],
    ],
    'fire_station': [
      ['amenity', 'fire_station'],
      ['emergency', 'fire_hydrant'], // last resort nearby signal; filtered by name below
    ],
    'pharmacy': [
      ['amenity', 'pharmacy'],
      ['healthcare', 'pharmacy'],
      ['shop', 'chemist'],
    ],
    'shelter': [
      ['amenity', 'shelter'],
      ['emergency', 'assembly_point'],
      ['social_facility', 'shelter'],
      ['amenity', 'community_centre'],
    ],
    'school': [
      ['amenity', 'school'],
      ['amenity', 'college'],
      ['amenity', 'university'],
    ],
  };

  /// Drops stale demo / far-away caches from older builds.
  static Future<void> clearCaches() async {
    _cache.clear();
    _at.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith('safe_places_')).toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }

  Future<List<SafePlace>> nearest(double lat, double lng, String kind, {int radiusM = 6000}) async {
    final key = 'v3:$kind:${lat.toStringAsFixed(3)}:${lng.toStringAsFixed(3)}';
    final cachedAt = _at[key];
    if (_cache[key] != null && cachedAt != null && DateTime.now().difference(cachedAt) < const Duration(hours: 6)) {
      return _filterLocal(_cache[key]!, lat, lng);
    }

    final prefs = await SharedPreferences.getInstance();
    final diskKey = 'safe_places_$key';
    final diskAt = prefs.getInt('${diskKey}_at');
    if (diskAt != null && DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(diskAt)) < const Duration(hours: 6)) {
      final raw = prefs.getString(diskKey);
      if (raw != null) {
        final decoded = (jsonDecode(raw) as List)
            .map((item) => SafePlace(
                  item['name'] as String,
                  (item['lat'] as num).toDouble(),
                  (item['lng'] as num).toDouble(),
                  (item['distanceM'] as num).toDouble(),
                  item['kind'] as String,
                  note: item['note'] as String?,
                  isDemo: item['isDemo'] == true,
                ))
            .toList();
        final local = _filterLocal(decoded, lat, lng);
        if (local.isNotEmpty && !local.every((p) => p.isDemo)) {
          _cache[key] = local;
          _at[key] = DateTime.now();
          return local;
        }
      }
    }

    // Nominatim first for Bangladesh districts — Overpass public mirrors are flaky.
    List<SafePlace> best = await _queryNominatim(lat, lng, kind);

    if (best.isEmpty) {
      final rings = <int>{radiusM, ..._radiiM}.toList()..sort();
      for (final ring in rings) {
        final found = await _queryOverpass(lat, lng, kind, ring);
        if (found.isNotEmpty) {
          best = found;
          break;
        }
      }
    }

    best = _filterLocal(best, lat, lng);
    best.sort((a, b) => a.distanceM.compareTo(b.distanceM));

    if (best.isEmpty && SyntheticDataService.allowSamples) {
      best = SyntheticDataService.instance.getNearestPlaces(lat, lng, kind);
    }

    if (best.isNotEmpty) {
      _cache[key] = best;
      _at[key] = DateTime.now();
      await prefs.setString(
        diskKey,
        jsonEncode([
          for (final place in best)
            {
              'name': place.name,
              'lat': place.lat,
              'lng': place.lng,
              'distanceM': place.distanceM,
              'kind': place.kind,
              'note': place.note,
              'isDemo': place.isDemo,
            },
        ]),
      );
      await prefs.setInt('${diskKey}_at', DateTime.now().millisecondsSinceEpoch);
    }

    return best;
  }

  /// Never return “nearest” places that are actually in another division.
  List<SafePlace> _filterLocal(List<SafePlace> places, double lat, double lng) {
    const maxKm = 70.0;
    final refreshed = places
        .map(
          (p) => SafePlace(
            p.name,
            p.lat,
            p.lng,
            haversineKm(lat, lng, p.lat, p.lng) * 1000,
            p.kind,
            note: p.note,
            isDemo: p.isDemo,
          ),
        )
        .where((p) => p.distanceM <= maxKm * 1000)
        .where((p) => !_isUselessHydrant(p))
        .toList();
    refreshed.sort((a, b) => a.distanceM.compareTo(b.distanceM));
    return refreshed;
  }

  bool _isUselessHydrant(SafePlace place) {
    if (place.kind != 'fire_station') return false;
    final n = place.name.toLowerCase();
    return n.contains('hydrant') || n == 'fire station';
  }

  Future<List<SafePlace>> _queryOverpass(double lat, double lng, String kind, int radiusM) async {
    final tagSets = _tags[kind] ?? _tags['police']!;
    final parts = <String>[];
    for (final tag in tagSets) {
      // Skip bare hydrants unless we are truly desperate — queried only in fire ring via tag list.
      if (kind == 'fire_station' && tag[1] == 'fire_hydrant') continue;
      parts.add('node["${tag[0]}"="${tag[1]}"](around:$radiusM,$lat,$lng);');
      parts.add('way["${tag[0]}"="${tag[1]}"](around:$radiusM,$lat,$lng);');
      parts.add('relation["${tag[0]}"="${tag[1]}"](around:$radiusM,$lat,$lng);');
    }
    // Fire stations: also try emergency=fire_station / building=fire_station
    if (kind == 'fire_station') {
      parts.add('node["emergency"="fire_station"](around:$radiusM,$lat,$lng);');
      parts.add('way["building"="fire_station"](around:$radiusM,$lat,$lng);');
    }
    final query = '[out:json][timeout:25];(${parts.join()});out center tags 40;';

    for (final endpoint in _endpoints) {
      try {
        final response = await http
            .post(
              Uri.parse(endpoint),
              body: {'data': query},
              headers: {
                'User-Agent': 'PasheAchiStudentApp/1.0 (community-safety; Bangladesh)',
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 28));
        if (response.statusCode != 200) {
          appLog('Overpass HTTP ${response.statusCode} at $endpoint');
          continue;
        }
        final body = jsonDecode(response.body);
        if (body is! Map || body['elements'] is! List) continue;
        final out = <SafePlace>[];
        final seen = <String>{};
        for (final element in body['elements'] as List) {
          if (element is! Map) continue;
          final latitude = (element['lat'] ?? element['center']?['lat']) as num?;
          final longitude = (element['lon'] ?? element['center']?['lon']) as num?;
          if (latitude == null || longitude == null) continue;
          final tags = element['tags'];
          final tagMap = tags is Map ? tags.cast<String, dynamic>() : <String, dynamic>{};
          final name = _displayName(tagMap, kind);
          final dedupe = '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)},$name';
          if (!seen.add(dedupe)) continue;
          out.add(SafePlace(
            name,
            latitude.toDouble(),
            longitude.toDouble(),
            haversineKm(lat, lng, latitude.toDouble(), longitude.toDouble()) * 1000,
            kind,
            note: 'Live OpenStreetMap · ${ (haversineKm(lat, lng, latitude.toDouble(), longitude.toDouble())).toStringAsFixed(1) } km',
          ));
        }
        if (out.isNotEmpty) {
          out.sort((a, b) => a.distanceM.compareTo(b.distanceM));
          return out;
        }
      } catch (error, stack) {
        appLog('Overpass failed at $endpoint', error, stack);
      }
    }
    return const [];
  }

  Future<List<SafePlace>> _queryNominatim(double lat, double lng, String kind) async {
    final queries = switch (kind) {
      'police' => ['police', 'thana', 'থানা', 'police station'],
      'hospital' => ['hospital', 'clinic', 'হাসপাতাল', 'upazila health'],
      'fire_station' => ['fire station', 'fire service', 'ফায়ার সার্ভিস'],
      'pharmacy' => ['pharmacy', 'medicine', 'ফার্মেসি'],
      'shelter' => ['cyclone shelter', 'community centre', 'আশ্রয় কেন্দ্র'],
      'school' => ['school', 'college', 'বিদ্যালয়'],
      _ => [kind.replaceAll('_', ' ')],
    };

    // ~60–70 km box around the user (works for Bagerhat / rural BD).
    final viewbox = '${lng - 0.6},${lat + 0.5},${lng + 0.6},${lat - 0.5}';
    final out = <SafePlace>[];
    final seen = <String>{};

    for (final q in queries) {
      try {
        final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
          'q': q,
          'format': 'json',
          'limit': '20',
          'countrycodes': 'bd',
          'viewbox': viewbox,
          'bounded': '1',
          'addressdetails': '0',
        });
        final response = await http
            .get(
              uri,
              headers: {'User-Agent': 'PasheAchiStudentApp/1.0 (community-safety; Bangladesh)'},
            )
            .timeout(const Duration(seconds: 18));
        if (response.statusCode != 200) continue;
        // Be polite to Nominatim free tier.
        await Future<void>.delayed(const Duration(milliseconds: 1100));
        final list = jsonDecode(response.body);
        if (list is! List) continue;
        for (final item in list) {
          if (item is! Map) continue;
          final latitude = double.tryParse('${item['lat']}');
          final longitude = double.tryParse('${item['lon']}');
          if (latitude == null || longitude == null) continue;
          final name = (item['display_name'] as String?)?.split(',').first.trim() ?? q;
          final dedupe = '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';
          if (!seen.add(dedupe)) continue;
          final distM = haversineKm(lat, lng, latitude, longitude) * 1000;
          out.add(SafePlace(
            name,
            latitude,
            longitude,
            distM,
            kind,
            note: 'Live map · ${(distM / 1000).toStringAsFixed(1)} km from you',
          ));
        }
        // Keep gathering a few queries so we get more local options.
        if (out.length >= 8) break;
      } catch (error, stack) {
        appLog('Nominatim safe-place search failed', error, stack);
      }
    }
    out.sort((a, b) => a.distanceM.compareTo(b.distanceM));
    return out;
  }

  String _displayName(Map<String, dynamic> tags, String kind) {
    final name = (tags['name:en'] ?? tags['name'] ?? tags['name:bn'] ?? tags['operator'] ?? tags['official_name'])
        ?.toString()
        .trim();
    if (name != null && name.isNotEmpty) return name;
    return switch (kind) {
      'police' => 'Police station',
      'hospital' => 'Hospital / clinic',
      'fire_station' => 'Fire station',
      'pharmacy' => 'Pharmacy',
      'shelter' => 'Shelter / assembly',
      'school' => 'School / relief centre',
      _ => kind.replaceAll('_', ' '),
    };
  }
}
