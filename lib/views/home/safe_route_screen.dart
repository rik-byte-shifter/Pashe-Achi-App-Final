import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_colors.dart';
import '../../core/geo/bangladesh_bounds.dart';
import '../../services/ai/risk_math.dart';
import '../../services/ai/safe_walk_monitor.dart';
import '../../services/routing/nominatim_service.dart';
import '../../services/routing/route_planner.dart';
import 'notify_contacts_screen.dart';
import 'sos_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class SafeRouteScreen extends StatefulWidget {
  const SafeRouteScreen({super.key, this.destLat, this.destLng, this.destName, this.destination, this.womenMode = false});

  final double? destLat;
  final double? destLng;
  final String? destName;
  final LatLng? destination;
  final bool womenMode;

  @override
  State<SafeRouteScreen> createState() => _SafeRouteScreenState();
}

class _SafeRouteScreenState extends State<SafeRouteScreen> {
  final _query = TextEditingController();
  final _map = MapController();
  List<Place> _results = [];
  List<ScoredRoute> _routes = [];
  LatLng? _from;
  double _safer = 0.6;
  late bool _women = widget.womenMode;
  bool _busy = false;
  String? _error;
  SafeWalkMonitor? _walk;
  bool _walking = false;
  LatLng? _walkPoint;
  bool _onRoute = true;
  double _remainingM = 0;
  int _etaSeconds = 0;
  List<LatLng> _remainingPoly = const [];

  @override
  void initState() {
    super.initState();
    Geolocator.getCurrentPosition().then((position) {
      if (!mounted) return;
      setState(() => _from = LatLng(position.latitude, position.longitude));
      final lat = widget.destLat ?? widget.destination?.latitude;
      final lng = widget.destLng ?? widget.destination?.longitude;
      if (lat != null && lng != null) {
        _plan(Place(widget.destName ?? 'Destination', LatLng(lat, lng)));
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _walk?.stop();
    _query.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    _results = await NominatimService().search(_query.text.trim());
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _plan(Place destination) async {
    final from = _from;
    if (from == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _results = [];
    });
    try {
      final routes = await RoutePlanner().plan(from, destination.point, saferWeight: _safer, womenMode: _women);
      if (!mounted) return;
      setState(() => _routes = routes);
      if (routes.isNotEmpty) {
        _map.fitCamera(CameraFit.coordinates(
          coordinates: routes.first.route.points,
          padding: const EdgeInsets.all(40),
        ));
      } else {
        setState(() => _error = 'No route returned. Check your OpenRouteService key (ORS_KEY).');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().contains('ORS')
            ? 'Routing failed. Pass a free ORS_KEY via --dart-define=ORS_KEY=...'
            : 'Could not calculate route. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Color _color(RiskBand band) {
    switch (band) {
      case RiskBand.unknown:
        return Colors.grey;
      case RiskBand.few:
        return AppColors.skyAqua;
      case RiskBand.moderate:
        return Colors.orange;
      case RiskBand.high:
        return AppColors.neonPink;
    }
  }

  void _confirmAnomaly(WalkAnomaly reason) {
    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _WalkCheckDialog(message: _reasonText(reason)),
    ).then((send) {
      if (!mounted) return;
      if (send == true) {
        _openSos();
      } else {
        _walk?.acknowledge();
      }
    });
  }

  void _openSos() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen()));
    final here = _walkPoint ?? _from;
    if (here != null) {
      showNotifyContactsSheet(context, latitude: here.latitude, longitude: here.longitude);
    }
  }

  List<LatLng> _remainingFrom(LatLng point, List<LatLng> full) {
    if (full.isEmpty) return const [];
    var nearestIdx = 0;
    var best = double.infinity;
    for (var i = 0; i < full.length; i++) {
      final d = Geolocator.distanceBetween(
        point.latitude,
        point.longitude,
        full[i].latitude,
        full[i].longitude,
      );
      if (d < best) {
        best = d;
        nearestIdx = i;
      }
    }
    return [point, ...full.sublist(nearestIdx)];
  }

  Future<void> _startWalk() async {
    if (_routes.isEmpty) return;
    final route = _routes.first.route;
    _walk?.stop();
    setState(() {
      _walking = true;
      _walkPoint = _from;
      _onRoute = true;
      _remainingM = route.distanceM;
      _etaSeconds = route.durationS.round();
      _remainingPoly = route.points;
    });
    _walk = SafeWalkMonitor(
      route: route.points,
      expectedSeconds: route.durationS,
      onAnomaly: (reason) {
        if (!mounted) return;
        _confirmAnomaly(reason);
      },
      onPosition: (point, {required onRoute, required remainingM, required etaSeconds}) {
        if (!mounted) return;
        setState(() {
          _walkPoint = point;
          _onRoute = onRoute;
          _remainingM = remainingM;
          _etaSeconds = etaSeconds;
          _remainingPoly = _remainingFrom(point, route.points);
          _from = point;
        });
        try {
          _map.move(point, _map.camera.zoom);
        } catch (_) {}
      },
    )..start();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Check-in walk started. You can stop it any time.'))),
      );
    }
  }

  void _stopWalk() {
    _walk?.stop();
    setState(() {
      _walking = false;
      _walkPoint = null;
      _remainingPoly = const [];
    });
  }

  String _reasonText(WalkAnomaly reason) {
    switch (reason) {
      case WalkAnomaly.offRoute:
        return 'You left the planned route. Sending SOS stays in your hands.';
      case WalkAnomaly.stopped:
        return 'You have been still for a while. Sending SOS stays in your hands.';
      case WalkAnomaly.tooSlow:
        return 'This walk is taking much longer than expected. Sending SOS stays in your hands.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        title: Text(context.tr('Route suggestions')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _query,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(hintText: context.tr('Where to?')),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                IconButton(onPressed: _busy ? null : _search, icon: const Icon(Icons.search, color: Colors.white)),
              ],
            ),
          ),
          for (final place in _results)
            ListTile(
              title: Text(place.name, maxLines: 2, style: const TextStyle(color: Colors.white)),
              onTap: () => _plan(place),
            ),
          Row(
            children: [
              Padding(padding: EdgeInsets.only(left: 12), child: Text(context.tr('Faster'), style: TextStyle(color: Colors.white70))),
              Expanded(
                child: Slider(
                  value: _safer,
                  onChanged: (value) => setState(() => _safer = value),
                ),
              ),
              Padding(padding: EdgeInsets.only(right: 12), child: Text(context.tr('Safer'), style: TextStyle(color: Colors.white70))),
            ],
          ),
          SwitchListTile(
            value: _women,
            title: Text(context.tr('Fewer harassment reports'), style: TextStyle(color: Colors.white70)),
            subtitle: Text(context.tr('Lit roads count only where OpenStreetMap has lighting. Unknown is not treated as dark.'), style: TextStyle(color: Colors.white54)),
            onChanged: (value) => setState(() => _women = value),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
            ),
          if (_busy) const LinearProgressIndicator(),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: _from ?? BangladeshBounds.center,
                    initialZoom: 13,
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
                    PolylineLayer(
                      polylines: [
                        if (!_walking)
                          for (var i = _routes.length - 1; i >= 0; i--)
                            Polyline(
                              points: _routes[i].route.points,
                              strokeWidth: i == 0 ? 6 : 3,
                              color: _color(_routes[i].risk.band).withValues(alpha: i == 0 ? 1 : 0.5),
                            ),
                        if (_walking && _remainingPoly.length > 1)
                          Polyline(
                            points: _remainingPoly,
                            strokeWidth: 6,
                            color: _onRoute ? AppColors.skyAqua : Colors.orange,
                          ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        if (_from != null && !_walking)
                          Marker(
                            point: _from!,
                            width: 36,
                            height: 36,
                            child: const Icon(Icons.my_location, color: Colors.lightBlueAccent, size: 28),
                          ),
                        if (_walkPoint != null && _walking)
                          Marker(
                            point: _walkPoint!,
                            width: 44,
                            height: 44,
                            child: Icon(
                              Icons.directions_walk,
                              color: _onRoute ? Colors.lightBlueAccent : Colors.orange,
                              size: 36,
                            ),
                          ),
                        if (_routes.isNotEmpty)
                          Marker(
                            point: _routes.first.route.points.last,
                            width: 36,
                            height: 36,
                            child: const Icon(Icons.flag, color: Colors.redAccent, size: 30),
                          ),
                      ],
                    ),
                  ],
                ),
                if (_walking)
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 12,
                    child: Material(
                      elevation: 2,
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.black.withValues(alpha: 0.75),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Text(
                          '${_onRoute ? 'On route' : 'Off route'} · '
                          '${(_remainingM / 1000).toStringAsFixed(1)} km left · '
                          '${(_etaSeconds / 60).ceil()} min ETA',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _onRoute ? Colors.lightBlueAccent : Colors.orangeAccent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 170,
            child: ListView(
              children: [
                for (var i = 0; i < _routes.length; i++)
                  ListTile(
                    title: Text(
                      '${_routes[i].route.label}${i == 0 ? ' (recommended)' : ''}'
                      '${_routes[i].isFallback ? ' · sample geometry' : ''}',
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      '${(_routes[i].route.durationS / 60).round()} min · ${(_routes[i].route.distanceM / 1000).toStringAsFixed(1)} km · ${riskLabel(_routes[i].risk.band)}'
                      '${_routes[i].litKnown ? ' · ${(_routes[i].litFraction * 100).round()}% mapped as lit (OSM may be incomplete)' : ''}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(context.tr('Suggestions use community reports. They are not a promise that a road is safe.'),
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
                if (_routes.isNotEmpty && !_walking)
                  TextButton(onPressed: _startWalk, child: Text(context.tr('Start check-in walk'))),
                if (_walking)
                  TextButton(
                    onPressed: _stopWalk,
                    child: Text(context.tr('Stop walk')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalkCheckDialog extends StatefulWidget {
  const _WalkCheckDialog({required this.message});

  final String message;

  @override
  State<_WalkCheckDialog> createState() => _WalkCheckDialogState();
}

class _WalkCheckDialogState extends State<_WalkCheckDialog> {
  int _seconds = 20;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_seconds <= 1) {
        _timer?.cancel();
        Navigator.pop(context, true);
        return;
      }
      setState(() => _seconds -= 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Are you OK?')),
      content: Text('${widget.message}\nSending SOS in $_seconds s unless you cancel.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('I\'m OK'))),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.tr('Send SOS now'))),
      ],
    );
  }
}
