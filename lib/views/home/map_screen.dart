import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart' as latlong2;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/app_colors.dart';
import 'package:geolocator/geolocator.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import '../../widgets/google_map_widget.dart';
import '../../widgets/osm_map_widget.dart';
import '../../models/danger_alert.dart';
import '../../services/danger_alert_service.dart';
import '../../services/synthetic_data_service.dart';
import '../../core/geo/alert_filter.dart';
import '../../core/logger.dart';
import '../../services/app_state_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class MapScreen extends StatefulWidget {
  final latlong2.LatLng? focusLocation;
  final String? focusAlertId;
  final int initialMinSeverity;

  const MapScreen({
    super.key,
    this.focusLocation,
    this.focusAlertId,
    this.initialMinSeverity = 1,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final DangerAlertService _alertService = DangerAlertService();
  latlong2.LatLng? _currentLocation;
  bool _isLoadingLocation = true;
  bool _followMyLocation = false;
  bool _useGoogleMap = false;
  bool _showOnlyUnresolved = true;
  bool _showFilterPanel = false;
  late int _minSeverity;
  double _radiusKm = 12.0;
  String _timeFilter = '24h';
  int _recenterRequestId = 0;
  List<DangerAlert> _liveAlerts = [];
  List<DangerAlert> _alerts = [];
  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<List<DangerAlert>>? _alertsSubscription;

  @override
  void initState() {
    super.initState();
    _minSeverity = widget.initialMinSeverity;
    final cachedPosition = context.read<AppStateService>().currentLocation;
    if (cachedPosition != null) {
      _currentLocation = latlong2.LatLng(cachedPosition.latitude, cachedPosition.longitude);
      _isLoadingLocation = false;
    }
    _getCurrentLocation();
    _startLocationTracking();
    _loadAlerts();
    if (widget.focusLocation != null) {
      _currentLocation = widget.focusLocation;
      _isLoadingLocation = false;
      _recenterRequestId++;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final suffix = (widget.focusAlertId != null && widget.focusAlertId!.isNotEmpty)
            ? ' (${widget.focusAlertId})'
            : '';
        Fluttertoast.showToast(msg: 'Opened alert from notification$suffix');
      });
    }
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _alertsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _getCurrentLocation({
    bool highAccuracy = false,
    bool recenterOnUpdate = false,
  }) async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        Fluttertoast.showToast(msg: context.tr('Location services are disabled'));
        setState(() {
          _isLoadingLocation = false;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          Fluttertoast.showToast(msg: context.tr('Location permissions are denied'));
          setState(() {
            _isLoadingLocation = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        Fluttertoast.showToast(
            msg: context.tr('Location permissions are permanently denied'));
        setState(() {
          _isLoadingLocation = false;
        });
        return;
      }

      final lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null && mounted) {
        _applyLocation(
          latlong2.LatLng(lastKnown.latitude, lastKnown.longitude),
          recenter: recenterOnUpdate,
        );
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 7),
        ),
      );
      if (mounted) {
        _applyLocation(
          latlong2.LatLng(position.latitude, position.longitude),
          recenter: recenterOnUpdate,
        );
      }
    } catch (e) {
      appLog('Error getting location', e);
      if (mounted) {
        setState(() {
          _isLoadingLocation = false;
        });
      }
      Fluttertoast.showToast(msg: 'Could not get location: $e');
    }
  }

  void _applyLocation(latlong2.LatLng location, {bool recenter = false}) {
    if (!mounted) return;
    setState(() {
      _currentLocation = location;
      _isLoadingLocation = false;
      if (recenter) _recenterRequestId++;
      // Remount GPS-relative Sample alerts whenever the center moves.
      _alerts = _withProxyAroundMe(_liveAlerts);
    });
  }

  void _loadAlerts() {
    _alertsSubscription?.cancel();
    _alertsSubscription =
        _alertService.getAlerts(includeResolved: !_showOnlyUnresolved).listen((alerts) {
      if (!mounted) return;
      setState(() {
        _liveAlerts = alerts;
        _alerts = _withProxyAroundMe(alerts);
      });
    }, onError: (_) {
      if (!mounted) return;
      setState(() {
        _liveAlerts = const [];
        _alerts = _withProxyAroundMe(const []);
      });
    });
  }

  /// Always drop labeled Sample alerts around the user's current GPS so the
  /// booth map stays populated wherever you stand in Bangladesh.
  List<DangerAlert> _withProxyAroundMe(List<DangerAlert> live) {
    final merged = <String, DangerAlert>{
      for (final a in live)
        if (!a.id.startsWith('syn_') && !a.id.startsWith('seed_')) a.id: a,
    };
    if (!SyntheticDataService.allowSamples) return merged.values.toList();
    final center = _currentLocation;
    if (center == null) {
      for (final seed in SyntheticDataService.instance.getDefaultSeedAlerts()) {
        merged[seed.id] = seed;
      }
      return merged.values.toList();
    }
    for (final seed in SyntheticDataService.instance
        .getSyntheticAlerts(center.latitude, center.longitude)) {
      merged[seed.id] = seed;
    }
    return merged.values.toList();
  }

  List<DangerAlert> get _filteredAlerts {
    final center = _currentLocation;
    return filterAlerts(
      alerts: _alerts,
      minSeverity: _minSeverity,
      unresolvedOnly: _showOnlyUnresolved,
      timeFilter: _timeFilter,
      now: DateTime.now(),
      centerLat: center?.latitude,
      centerLng: center?.longitude,
      radiusKm: _radiusKm,
    );
  }

  Future<void> _recenterToMyLocation() async {
    final cachedPosition = context.read<AppStateService>().currentLocation;
    if (cachedPosition != null && mounted) {
      _applyLocation(
        latlong2.LatLng(cachedPosition.latitude, cachedPosition.longitude),
        recenter: true,
      );
      Fluttertoast.showToast(msg: context.tr('Centered on your location'));
      unawaited(_getCurrentLocation(highAccuracy: true, recenterOnUpdate: true));
      return;
    }

    final lastKnown = await Geolocator.getLastKnownPosition();
    if (lastKnown != null && mounted) {
      _applyLocation(
        latlong2.LatLng(lastKnown.latitude, lastKnown.longitude),
        recenter: true,
      );
      Fluttertoast.showToast(msg: context.tr('Centered on your location'));
      unawaited(_getCurrentLocation(highAccuracy: true, recenterOnUpdate: true));
      return;
    }

    Fluttertoast.showToast(msg: context.tr('Finding your location...'));
    await _getCurrentLocation(highAccuracy: true, recenterOnUpdate: true);
    if (!mounted || _currentLocation == null) {
      Fluttertoast.showToast(msg: context.tr('Unable to center map right now'));
    }
  }

  void _toggleFollowMyLocation() {
    setState(() {
      _followMyLocation = !_followMyLocation;
      if (_followMyLocation) {
        _recenterRequestId++;
      }
    });
    if (_followMyLocation) {
      _getCurrentLocation(highAccuracy: true);
      Fluttertoast.showToast(msg: context.tr('Follow my location enabled'));
    } else {
      Fluttertoast.showToast(msg: context.tr('Follow my location disabled'));
    }
  }

  void _startLocationTracking() {
    _positionSubscription?.cancel();
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).listen((position) {
      _applyLocation(latlong2.LatLng(position.latitude, position.longitude));
    }, onError: (error) {
      debugPrint('Location stream error: $error');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceDark,
      appBar: AppBar(
        title: Text(context.tr('Danger Alert Map'),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 18,
            color: Colors.white,
          ),
        ),
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: Icon(_useGoogleMap ? Icons.public : Icons.map_outlined, size: 20),
            tooltip: _useGoogleMap ? 'Switch to OpenStreetMap' : 'Switch to Google Map',
            onPressed: () => setState(() => _useGoogleMap = !_useGoogleMap),
          ),
          IconButton(
            icon: Icon(
              _followMyLocation ? Icons.gps_fixed : Icons.gps_not_fixed,
              size: 20,
              color: _followMyLocation ? AppColors.success : Colors.white,
            ),
            tooltip: _followMyLocation ? 'Disable follow mode' : 'Enable follow mode',
            onPressed: _toggleFollowMyLocation,
          ),
          IconButton(
            icon: const Icon(Icons.my_location, size: 20),
            tooltip: context.tr('Center on my location'),
            onPressed: _recenterToMyLocation,
          ),
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: _loadAlerts,
          ),
          IconButton(
            icon: Icon(
              _showFilterPanel ? Icons.tune : Icons.tune_outlined,
              size: 20,
            ),
            tooltip: context.tr('Filters'),
            onPressed: () {
              setState(() {
                _showFilterPanel = !_showFilterPanel;
              });
            },
          ),
        ],
      ),
      body: Column(
              children: [
                if (_isLoadingLocation)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(context.tr('Getting your location in background...'),
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_showFilterPanel)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _showOnlyUnresolved,
                          title: Text(context.tr('Show only unresolved'),
                            style: TextStyle(color: Colors.white),
                          ),
                          onChanged: (value) {
                            setState(() {
                              _showOnlyUnresolved = value;
                            });
                            _loadAlerts();
                          },
                        ),
                        Row(
                          children: [
                            Text(context.tr('Min severity'), style: TextStyle(color: Colors.white70)),
                            const SizedBox(width: 12),
                            DropdownButton<int>(
                              value: _minSeverity,
                              dropdownColor: AppColors.surfaceCard,
                              items: const [
                                DropdownMenuItem(value: 1, child: Text('1')),
                                DropdownMenuItem(value: 2, child: Text('2')),
                                DropdownMenuItem(value: 3, child: Text('3')),
                                DropdownMenuItem(value: 4, child: Text('4')),
                                DropdownMenuItem(value: 5, child: Text('5')),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() => _minSeverity = v);
                              },
                            ),
                            const Spacer(),
                            Text(context.tr('Time'), style: TextStyle(color: Colors.white70)),
                            const SizedBox(width: 12),
                            DropdownButton<String>(
                              value: _timeFilter,
                              dropdownColor: AppColors.surfaceCard,
                              items: [
                                DropdownMenuItem(value: '24h', child: Text(context.tr('24h'))),
                                DropdownMenuItem(value: '7d', child: Text(context.tr('7d'))),
                                DropdownMenuItem(value: '30d', child: Text(context.tr('30d'))),
                                DropdownMenuItem(value: 'all', child: Text(context.tr('All'))),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() => _timeFilter = v);
                              },
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Text(
                              'Radius: ${_radiusKm.toStringAsFixed(0)} km',
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                        Slider(
                          value: _radiusKm,
                          min: 1,
                          max: 50,
                          divisions: 49,
                          label: '${_radiusKm.toStringAsFixed(0)} km',
                          onChanged: (value) {
                            setState(() => _radiusKm = value);
                          },
                        ),
                      ],
                    ),
                  ),
                // Map Statistics
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildStatCard(
                        'Total Alerts',
                        '${_filteredAlerts.length}',
                        Icons.warning_amber_rounded,
                        AppColors.raspberryPlum,
                      ),
                      _buildStatCard(
                        'High Priority',
                        '${_filteredAlerts.where((a) => a.severity >= 4).length}',
                        Icons.priority_high,
                        AppColors.neonPink,
                      ),
                      _buildStatCard(
                        'Recent',
                        '${_filteredAlerts.where((a) => DateTime.now().difference(a.timestamp.toDate()).inHours < 24).length}',
                        Icons.schedule,
                        AppColors.primary,
                      ),
                    ],
                  ),
                ),
                
                // Map
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _useGoogleMap
                          ? GoogleMapWidget(
                              initialCenter: _currentLocation != null
                                  ? LatLng(
                                      _currentLocation!.latitude,
                                      _currentLocation!.longitude,
                                    )
                                  : null,
                              alerts: _filteredAlerts,
                              initialZoom: 13.0,
                              showUserLocation: true,
                              followUserLocation: _followMyLocation,
                              recenterRequestId: _recenterRequestId,
                            )
                          : OSMMapWidget(
                              initialCenter: _currentLocation,
                              alerts: _filteredAlerts,
                              initialZoom: 13.0,
                              showUserLocation: true,
                              followUserLocation: _followMyLocation,
                              recenterRequestId: _recenterRequestId,
                            ),
                    ),
                  ),
                ),
                
                // Legend
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCard,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr('Legend'),
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildLegendItem('Low', Colors.blue),
                          _buildLegendItem('Medium', Colors.orange),
                          _buildLegendItem('High', Colors.red),
                          _buildLegendItem('You', Colors.blue),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}