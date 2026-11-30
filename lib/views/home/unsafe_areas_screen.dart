import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_colors.dart';
import '../../core/geo/bangladesh_bounds.dart';
import '../../core/geo/geohash.dart';
import '../../services/ai/risk_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class UnsafeAreasScreen extends StatefulWidget {
  const UnsafeAreasScreen({super.key});

  @override
  State<UnsafeAreasScreen> createState() => _UnsafeAreasScreenState();
}

class _UnsafeAreasScreenState extends State<UnsafeAreasScreen> {
  int _hour = DateTime.now().hour;
  bool _harassmentOnly = false;
  LatLng _center = BangladeshBounds.center;
  final MapController _mapController = MapController();
  late Future<Map<String, RiskCell>> _cells;

  static const _bandRank = {'high': 0, 'moderate': 1, 'few': 2, 'unknown': 3};

  @override
  void initState() {
    super.initState();
    _cells = _load();
  }

  Future<Map<String, RiskCell>> _load() async {
    try {
      final position = await Geolocator.getCurrentPosition();
      final clamped = BangladeshBounds.clamp(position.latitude, position.longitude);
      _center = clamped;
      return RiskService.instance.loadAround(clamped.latitude, clamped.longitude);
    } catch (_) {
      _center = BangladeshBounds.center;
      return RiskService.instance.loadAround(
        BangladeshBounds.center.latitude,
        BangladeshBounds.center.longitude,
      );
    }
  }

  Color _color(String band) {
    final b = band.toLowerCase();
    if (b == 'unknown') return Colors.grey;
    if (b == 'few' || b == 'low') return AppColors.skyAqua;
    if (b == 'moderate') return Colors.orange;
    return AppColors.neonPink;
  }

  String _band(RiskCell cell) {
    if (!_harassmentOnly) return cell.band.toLowerCase();
    if (cell.hScore <= 0) return 'unknown';
    if (cell.hScore < 8) return 'few';
    if (cell.hScore < 24) return 'moderate';
    return 'high';
  }

  String _label(String band) {
    switch (band.toLowerCase()) {
      case 'few':
      case 'low':
        return 'Few reports';
      case 'moderate':
        return 'Moderate';
      case 'high':
        return 'High';
      default:
        return 'No reports yet';
    }
  }

  List<LatLng> _ring(String hash) {
    final bounds = GeoHash.decode(hash);
    return [
      LatLng(bounds.south, bounds.west),
      LatLng(bounds.north, bounds.west),
      LatLng(bounds.north, bounds.east),
      LatLng(bounds.south, bounds.east),
    ];
  }

  int _score(RiskCell cell) => _harassmentOnly ? cell.hScore.round() : cell.score.round();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        title: Text(context.tr('Community report areas')),
      ),
      body: FutureBuilder<Map<String, RiskCell>>(
        future: _cells,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final cells = (snapshot.data ?? {}).values.where((cell) {
            if (_harassmentOnly) return cell.hScore > 0;
            return cell.band.toLowerCase() != 'unknown';
          }).toList()
            ..sort((a, b) {
              final bandCmp = (_bandRank[_band(a)] ?? 9).compareTo(_bandRank[_band(b)] ?? 9);
              if (bandCmp != 0) return bandCmp;
              return _score(b).compareTo(_score(a));
            });
          final visible = cells.take(200).toList();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            try {
              _mapController.move(_center, 13);
            } catch (_) {}
          });
          return Column(
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(context.tr('Based on community reports, not official crime data. Empty areas are "No reports yet", not safe.'),
                  style: TextStyle(color: Colors.white70),
                ),
              ),
              SwitchListTile(
                value: _harassmentOnly,
                title: Text(context.tr('Harassment only'), style: TextStyle(color: Colors.white)),
                subtitle: Text(context.tr('Empty cells are still "No reports yet".'), style: TextStyle(color: Colors.white54)),
                onChanged: (value) => setState(() => _harassmentOnly = value),
              ),
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(value: 8, label: Text(context.tr('Morning'))),
                  ButtonSegment(value: 14, label: Text(context.tr('Afternoon'))),
                  ButtonSegment(value: 19, label: Text(context.tr('Evening'))),
                  ButtonSegment(value: 22, label: Text(context.tr('Night'))),
                ],
                selected: {_hour < 11 ? 8 : _hour < 16 ? 14 : _hour < 20 ? 19 : 22},
                onSelectionChanged: (value) => setState(() => _hour = value.first),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Wrap(
                  spacing: 10,
                  children: [
                    for (final entry in [('few', 'Few'), ('moderate', 'Moderate'), ('high', 'High')])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(width: 12, height: 12, color: _color(entry.$1)),
                          const SizedBox(width: 4),
                          Text(entry.$2, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                  ],
                ),
              ),
              Expanded(
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: 13,
                    minZoom: 6.2,
                    maxZoom: 17,
                    cameraConstraint: CameraConstraint.containCenter(
                      bounds: BangladeshBounds.flutterMapBounds,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.pashe_achi_app_project',
                    ),
                    PolygonLayer(
                      polygons: [
                        for (final cell in visible)
                          Polygon(
                            points: _ring(cell.geohash),
                            color: _color(_band(cell)).withValues(alpha: 0.45),
                            borderColor: _color(_band(cell)),
                            borderStrokeWidth: 1.5,
                          ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _center,
                          width: 28,
                          height: 28,
                          child: const Icon(Icons.my_location, color: Colors.white, size: 22),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 160,
                child: ListView(
                  children: [
                    if (visible.isEmpty)
                      ListTile(
                        title: Text(context.tr('No reports yet'), style: TextStyle(color: Colors.white)),
                        subtitle: Text(context.tr('Areas with no reports are unlabeled — never shown as safe.'),
                          style: TextStyle(color: Colors.white54),
                        ),
                      ),
                    for (final cell in visible.take(12))
                      ListTile(
                        leading: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: _color(_band(cell)),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        title: Text('${_label(_band(cell))} · score ${_score(cell)}', style: const TextStyle(color: Colors.white)),
                        subtitle: Text(
                          '${cell.dominantType} · hour factor ${cell.hourFactor(_hour).toStringAsFixed(2)}',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        onTap: () {
                          try {
                            final bounds = GeoHash.decode(cell.geohash);
                            _mapController.move(
                              LatLng(
                                (bounds.north + bounds.south) / 2,
                                (bounds.east + bounds.west) / 2,
                              ),
                              14,
                            );
                          } catch (_) {}
                          showModalBottomSheet(
                            context: context,
                            backgroundColor: AppColors.surfaceCard,
                            builder: (_) => Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_label(_band(cell)), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                  Text('Dominant type: ${cell.dominantType}', style: const TextStyle(color: Colors.white70)),
                                  Text('Cell ${cell.geohash}', style: const TextStyle(color: Colors.white54)),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    height: 48,
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        for (var i = 0; i < 24; i++)
                                          Expanded(
                                            child: Container(
                                              height: 8 + 40 * (cell.hourly.length == 24 ? cell.hourly[i] : 0),
                                              margin: const EdgeInsets.symmetric(horizontal: 0.5),
                                              color: i == _hour ? AppColors.neonPink : Colors.white24,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
