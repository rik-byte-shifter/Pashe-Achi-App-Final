import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_colors.dart';
import '../../core/geo/bangladesh_bounds.dart';
import '../../services/routing/safe_places_service.dart';
import 'safe_route_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class NearestHelpScreen extends StatefulWidget {
  const NearestHelpScreen({super.key});

  @override
  State<NearestHelpScreen> createState() => _NearestHelpScreenState();
}

class _NearestHelpScreenState extends State<NearestHelpScreen> {
  String? _activeKind;
  bool _loading = false;
  String? _error;
  LatLng? _here;
  List<SafePlace> _places = const [];

  Future<void> _open(String kind) async {
    setState(() {
      _activeKind = kind;
      _loading = true;
      _error = null;
      _places = const [];
    });
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'Location permission is required to find places near you.';
        });
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final places = await SafePlacesService().nearest(position.latitude, position.longitude, kind);
      if (!mounted) return;
      setState(() {
        _here = LatLng(position.latitude, position.longitude);
        _places = places;
        _loading = false;
        if (places.isEmpty) {
          _error = 'No live $kind found within ~70 km. Call 999, or try again with better signal.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not look up places. Check internet and try again, or call 999.';
      });
    }
  }

  void _routeTo(SafePlace place) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SafeRouteScreen(
          destination: LatLng(place.lat, place.lng),
          destName: place.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final facilities = [
      ('police', context.tr('Police Station'), Icons.local_police, AppColors.electricSapphire),
      ('hospital', context.tr('Hospital & ER'), Icons.local_hospital, AppColors.neonPink),
      ('fire_station', context.tr('Fire Station'), Icons.fire_truck, Colors.orange),
      ('pharmacy', context.tr('Pharmacy'), Icons.medical_services, AppColors.skyAqua),
      ('shelter', context.tr('Shelter & Assembly'), Icons.night_shelter, AppColors.raspberryPlum),
      ('school', context.tr('Relief Center'), Icons.school, Colors.teal),
    ];

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
        title: Text(
          context.tr('Nearest help'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await SafePlacesService.clearCaches();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Place cache cleared. Tap a facility again.')),
              );
            },
            child: const Text('Refresh', style: TextStyle(color: Colors.white70)),
          ),
          Container(
            margin: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.neonPink,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => launchUrl(Uri.parse('tel:999')),
              icon: const Icon(Icons.phone_in_talk, size: 16),
              label: Text(context.tr('Call 999'), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            context.tr('Tap any facility to find the nearest location and open walking/driving route.'),
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (kind, label, icon, color) in facilities)
                ActionChip(
                  avatar: Icon(icon, color: color, size: 18),
                  label: Text(label, style: const TextStyle(color: Colors.white)),
                  backgroundColor: _activeKind == kind ? color.withValues(alpha: 0.35) : AppColors.surfaceCard,
                  onPressed: _loading ? null : () => _open(kind),
                ),
            ],
          ),
          if (_loading) ...[
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            const Text(
              'Searching live OpenStreetMap near your GPS…',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
          ],
          if (_here != null && _places.isNotEmpty) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: _here!,
                    initialZoom: 12,
                    minZoom: 6.2,
                    maxZoom: 18,
                    cameraConstraint: CameraConstraint.containCenter(
                      bounds: BangladeshBounds.flutterMapBounds,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.pashe_achi_app_project',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _here!,
                          width: 40,
                          height: 40,
                          child: const Icon(Icons.my_location, color: Colors.lightBlueAccent, size: 32),
                        ),
                        for (final place in _places.take(8))
                          Marker(
                            point: LatLng(place.lat, place.lng),
                            width: 40,
                            height: 40,
                            child: const Icon(Icons.location_on, color: Colors.redAccent, size: 34),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Live results near you (${_places.length})',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (final place in _places.take(12))
              Card(
                color: AppColors.surfaceCard,
                child: ListTile(
                  title: Text(place.name, style: const TextStyle(color: Colors.white)),
                  subtitle: Text(
                    '${(place.distanceM / 1000).toStringAsFixed(1)} km'
                    '${place.note != null ? ' · ${place.note}' : ''}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  trailing: const Icon(Icons.directions, color: AppColors.skyAqua),
                  onTap: () => _routeTo(place),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
