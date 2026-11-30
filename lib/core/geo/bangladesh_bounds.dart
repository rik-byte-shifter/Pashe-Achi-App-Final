import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';

/// Approximate geographic envelope for Bangladesh (mainland + coastal belt).
class BangladeshBounds {
  BangladeshBounds._();

  static const double south = 20.55;
  static const double north = 26.75;
  static const double west = 88.00;
  static const double east = 92.75;

  static const LatLng center = LatLng(23.6850, 90.3563);

  /// Bounds for flutter_map camera constraints.
  static LatLngBounds get flutterMapBounds => LatLngBounds(
        const LatLng(south, west),
        const LatLng(north, east),
      );

  static gmaps.LatLngBounds get googleMapsBounds => gmaps.LatLngBounds(
        southwest: const gmaps.LatLng(south, west),
        northeast: const gmaps.LatLng(north, east),
      );

  static gmaps.CameraTargetBounds get googleCameraTargetBounds =>
      gmaps.CameraTargetBounds(googleMapsBounds);

  static bool contains(double lat, double lng) =>
      lat >= south && lat <= north && lng >= west && lng <= east;

  static LatLng clamp(double lat, double lng) => LatLng(
        lat.clamp(south, north).toDouble(),
        lng.clamp(west, east).toDouble(),
      );
}
