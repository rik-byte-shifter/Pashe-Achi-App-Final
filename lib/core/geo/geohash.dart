import 'haversine.dart';

/// Geohash encode/decode, neighbors, and radius covering prefixes.
///
/// Precision 5 is about 4.9 km. Precision 6 is about 1.2 km.
/// Precision 9 is about 5 m and is what alert documents store.
class GeoHash {
  static const String alphabet = '0123456789bcdefghjkmnpqrstuvwxyz';

  static String encode(double latitude, double longitude, {int precision = 9}) {
    if (precision <= 0) {
      throw ArgumentError.value(precision, 'precision', 'must be positive');
    }
    var latMin = -90.0;
    var latMax = 90.0;
    var lngMin = -180.0;
    var lngMax = 180.0;
    var evenBit = true;
    var bit = 0;
    var index = 0;
    final buffer = StringBuffer();

    while (buffer.length < precision) {
      if (evenBit) {
        final mid = (lngMin + lngMax) / 2;
        if (longitude >= mid) {
          index = index * 2 + 1;
          lngMin = mid;
        } else {
          index *= 2;
          lngMax = mid;
        }
      } else {
        final mid = (latMin + latMax) / 2;
        if (latitude >= mid) {
          index = index * 2 + 1;
          latMin = mid;
        } else {
          index *= 2;
          latMax = mid;
        }
      }
      evenBit = !evenBit;
      bit++;
      if (bit == 5) {
        buffer.write(alphabet[index]);
        bit = 0;
        index = 0;
      }
    }
    return buffer.toString();
  }

  static GeoHashBounds decode(String hash) {
    if (hash.isEmpty) {
      throw ArgumentError.value(hash, 'hash', 'must not be empty');
    }
    var latMin = -90.0;
    var latMax = 90.0;
    var lngMin = -180.0;
    var lngMax = 180.0;
    var evenBit = true;

    for (final char in hash.split('')) {
      final index = alphabet.indexOf(char);
      if (index < 0) {
        throw ArgumentError.value(hash, 'hash', 'contains an invalid character');
      }
      for (var mask = 16; mask > 0; mask ~/= 2) {
        if (evenBit) {
          final mid = (lngMin + lngMax) / 2;
          if (index & mask != 0) {
            lngMin = mid;
          } else {
            lngMax = mid;
          }
        } else {
          final mid = (latMin + latMax) / 2;
          if (index & mask != 0) {
            latMin = mid;
          } else {
            latMax = mid;
          }
        }
        evenBit = !evenBit;
      }
    }
    return GeoHashBounds(
      south: latMin,
      north: latMax,
      west: lngMin,
      east: lngMax,
    );
  }

  static List<String> neighbors(String hash) {
    final bounds = decode(hash);
    final lat = (bounds.south + bounds.north) / 2;
    final lng = (bounds.west + bounds.east) / 2;
    final dLat = bounds.north - bounds.south;
    final dLng = bounds.east - bounds.west;
    final result = <String>{};
    for (final dy in const [-1, 0, 1]) {
      for (final dx in const [-1, 0, 1]) {
        if (dx == 0 && dy == 0) continue;
        final nextLat = lat + dy * dLat;
        if (nextLat > 90 || nextLat < -90) continue;
        var nextLng = lng + dx * dLng;
        if (nextLng > 180) nextLng -= 360;
        if (nextLng < -180) nextLng += 360;
        result.add(encode(nextLat, nextLng, precision: hash.length));
      }
    }
    result.remove(hash);
    return result.toList();
  }

  /// Prefixes that cover a circle. Precision 6 when the radius is small,
  /// otherwise precision 5 so a 5 km query stays a handful of range reads.
  static List<String> coverRadius(double latitude, double longitude, double radiusKm) {
    if (radiusKm <= 0) {
      return [encode(latitude, longitude, precision: 6)];
    }
    final precision = radiusKm <= 1.2 ? 6 : 5;
    final center = encode(latitude, longitude, precision: precision);
    final visited = <String>{center};
    final queue = <String>[center];

    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      for (final neighbor in neighbors(current)) {
        if (!visited.add(neighbor)) continue;
        if (_intersects(neighbor, latitude, longitude, radiusKm)) {
          queue.add(neighbor);
        } else {
          visited.remove(neighbor);
        }
      }
    }
    return visited.toList()..sort();
  }

  static bool _intersects(String hash, double lat, double lng, double radiusKm) {
    final bounds = decode(hash);
    final closestLat = lat.clamp(bounds.south, bounds.north);
    final closestLng = lng.clamp(bounds.west, bounds.east);
    return haversineKm(lat, lng, closestLat.toDouble(), closestLng.toDouble()) <= radiusKm;
  }

  /// Exclusive end bound for a prefix range query: `startAt(prefix)`, `endBefore(successor)`.
  static String successor(String hash) {
    if (hash.isEmpty) return alphabet[0];
    final chars = hash.split('');
    for (var i = chars.length - 1; i >= 0; i--) {
      final index = alphabet.indexOf(chars[i]);
      if (index < 0) {
        throw ArgumentError.value(hash, 'hash', 'contains an invalid character');
      }
      if (index < alphabet.length - 1) {
        chars[i] = alphabet[index + 1];
        return chars.join();
      }
      chars[i] = alphabet[0];
    }
    return '$hash${alphabet[alphabet.length - 1]}';
  }

  static ({double latitude, double longitude}) centerOf(String hash) {
    final bounds = decode(hash);
    return (
      latitude: (bounds.south + bounds.north) / 2,
      longitude: (bounds.west + bounds.east) / 2,
    );
  }
}

class GeoHashBounds {
  final double south;
  final double north;
  final double west;
  final double east;

  const GeoHashBounds({
    required this.south,
    required this.north,
    required this.west,
    required this.east,
  });

  double get latitude => (south + north) / 2;
  double get longitude => (west + east) / 2;

  double diagonalKm() {
    return haversineKm(south, west, north, east);
  }
}
