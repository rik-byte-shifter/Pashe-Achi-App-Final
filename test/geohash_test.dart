import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/geo/geohash.dart';
import 'package:pashe_achi_app_project/core/geo/haversine.dart';

void main() {
  test('encodes the Wikipedia geohash vector', () {
    expect(GeoHash.encode(57.64911, 10.40744, precision: 11), 'u4pruydqqvj');
  });

  test('round-trips Dhaka, Rajshahi and Khulna at precision 6', () {
    const samples = <(double, double)>[
      (23.8103, 90.4125),
      (24.3745, 88.6042),
      (22.8456, 89.5403),
    ];
    for (final sample in samples) {
      final hash = GeoHash.encode(sample.$1, sample.$2, precision: 6);
      final center = GeoHash.centerOf(hash);
      expect(GeoHash.encode(center.latitude, center.longitude, precision: 6), hash);
      expect(hash, GeoHash.encode(sample.$1, sample.$2, precision: 9).substring(0, 6));
    }
  });

  test('neighbors stay off the original cell', () {
    const hash = 'wh0r3p';
    final nearby = GeoHash.neighbors(hash);
    expect(nearby, isNot(contains(hash)));
    expect(nearby.length, greaterThanOrEqualTo(3));
  });

  test('successor is the exclusive range end', () {
    expect(GeoHash.successor('u4pru'), 'u4prv');
  });

  test('a 5 km cover around Dhaka includes the center prefix', () {
    final prefixes = GeoHash.coverRadius(23.8103, 90.4125, 5);
    expect(prefixes, contains(GeoHash.encode(23.8103, 90.4125, precision: 5)));
    expect(prefixes.every((prefix) => prefix.length == 5), isTrue);
  });

  test('haversine is near zero at one point and far between cities', () {
    expect(haversineKm(23.81, 90.41, 23.81, 90.41), closeTo(0, 0.001));
    final km = haversineKm(23.8103, 90.4125, 24.3745, 88.6042);
    expect(km, greaterThan(150));
    expect(km, lessThan(250));
  });
}
