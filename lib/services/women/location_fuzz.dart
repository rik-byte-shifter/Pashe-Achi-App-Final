import 'dart:math';

import '../../core/geo/geohash.dart';

/// Approximate area for people outside the trusted circle, about 0.5–1 km, not the exact point.
({double lat, double lng}) fuzzForStrangers(double lat, double lng) {
  final cell = GeoHash.decode(GeoHash.encode(lat, lng, precision: 6));
  final random = Random.secure();
  return (
    lat: (cell.south + cell.north) / 2 + (random.nextDouble() - 0.5) * 0.002,
    lng: (cell.west + cell.east) / 2 + (random.nextDouble() - 0.5) * 0.002,
  );
}
