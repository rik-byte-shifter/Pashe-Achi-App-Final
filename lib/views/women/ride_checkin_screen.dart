import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../core/di/backend_locator.dart';

import '../../core/geo/bangladesh_bounds.dart';
import '../../core/logger.dart';
import '../../services/ai/safe_walk_monitor.dart';
import '../../services/cloudinary_storage_service.dart';
import '../../services/routing/nominatim_service.dart';
import '../../services/routing/ors_service.dart';
import '../../services/women/circle_service.dart';
import '../../services/women/live_share_service.dart';
import '../home/sos_screen.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class RideCheckInScreen extends StatefulWidget {
  const RideCheckInScreen({super.key});

  @override
  State<RideCheckInScreen> createState() => _RideCheckInScreenState();
}

class _RideCheckInScreenState extends State<RideCheckInScreen> {
  final _plate = TextEditingController();
  final _place = TextEditingController();
  final _share = LiveShareService();
  final _map = MapController();
  String _vehicle = 'CNG';
  XFile? _photo;
  bool _busy = false;
  bool _sharing = false;
  SafeWalkMonitor? _walk;
  Timer? _countdown;
  int _seconds = 20;
  List<LatLng> _routePoints = const [];
  LatLng? _livePoint;
  LatLng? _destination;
  StreamSubscription<Position>? _posSub;

  Future<void> _start() async {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      final members = await CircleService().members(user.id);
      if (members.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('Add a circle member first.'))));
        }
        return;
      }
      final here = await Geolocator.getCurrentPosition();
      final places = await NominatimService().search(_place.text.trim());
      if (places.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('No destination found.'))));
        }
        return;
      }
      final destination = places.first.point;
      final rideLabel = mounted ? context.tr('Ride') : 'Ride';
      final routes = await OrsService().route(
        LatLng(here.latitude, here.longitude),
        destination,
        profile: 'driving-car',
        label: rideLabel,
      );
      if (routes.isEmpty) return;
      String? photoUrl;
      if (_photo != null) photoUrl = await CloudinaryStorageService.uploadDangerAlertImage(_photo!);
      await _share.start(members, vehicle: {
        'vehicleType': _vehicle,
        'plate': _plate.text.trim(),
        'photoUrl': photoUrl,
        'startedAt': DateTime.now().toUtc().toIso8601String(),
      });
      setState(() {
        _routePoints = routes.first.points;
        _destination = destination;
        _livePoint = LatLng(here.latitude, here.longitude);
        _sharing = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _routePoints.isEmpty) return;
        try {
          _map.fitCamera(CameraFit.coordinates(coordinates: _routePoints, padding: const EdgeInsets.all(36)));
        } catch (_) {}
      });
      _walk = SafeWalkMonitor(
        route: routes.first.points,
        expectedSeconds: routes.first.durationS,
        offRouteMeters: 300,
        stopSeconds: 300,
        onAnomaly: _ask,
        onPosition: (point, {required onRoute, required remainingM, required etaSeconds}) {
          if (!mounted) return;
          setState(() => _livePoint = point);
        },
      )..start();
      _watchArrival(destination);
    } catch (error) {
      appLog('Ride start failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Could not start the ride. Check location permission and internet, then try again.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _watchArrival(LatLng destination) {
    const distance = Distance();
    _posSub?.cancel();
    _posSub = Geolocator.getPositionStream().listen((position) async {
      if (!mounted || _walk == null) return;
      final here = LatLng(position.latitude, position.longitude);
      setState(() => _livePoint = here);
      final metres = distance(here, destination);
      if (metres < 100) {
        _walk?.stop();
        _walk = null;
        final stop = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.tr('Arrived?')),
            content: Text(context.tr('If you are there, sharing can stop.')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('Not yet'))),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.tr('Stop sharing'))),
            ],
          ),
        );
        if (stop == true) {
          await _share.stop();
          if (mounted) setState(() => _sharing = false);
        }
      }
    });
  }

  void _ask(WalkAnomaly reason) {
    if (!mounted) return;
    _seconds = 20;
    _countdown?.cancel();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
          _seconds -= 1;
          if (_seconds <= 0) {
            _countdown?.cancel();
            Navigator.pop(dialogContext);
            _sos();
          }
        });
        return AlertDialog(
          title: Text(context.tr('Are you OK?')),
          content: Text(reason == WalkAnomaly.offRoute
              ? 'The ride left the expected path. Sending SOS in $_seconds s unless you cancel.'
              : 'The ride has been stopped for a while. Sending SOS in $_seconds s unless you cancel.'),
          actions: [
            TextButton(
              onPressed: () {
                _countdown?.cancel();
                _walk?.acknowledge();
                Navigator.pop(dialogContext);
              },
              child: Text(context.tr('I\'m OK')),
            ),
            FilledButton(
              onPressed: () {
                _countdown?.cancel();
                Navigator.pop(dialogContext);
                _sos();
              },
              child: Text(context.tr('Send SOS now')),
            ),
          ],
        );
      },
    );
  }

  void _sos() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen()));
  }

  Future<void> _stopShare() async {
    _walk?.stop();
    _walk = null;
    await _posSub?.cancel();
    await _share.stop();
    if (mounted) {
      setState(() {
        _sharing = false;
        _routePoints = const [];
      });
    }
  }

  @override
  void dispose() {
    _walk?.stop();
    _countdown?.cancel();
    _posSub?.cancel();
    _plate.dispose();
    _place.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Ride check-in'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('The photo and plate are visible only to your circle. Deviation or a stop longer than 5 minutes asks if you are OK before any SOS.')),
        DropdownButton<String>(
          value: _vehicle,
          items: [
            DropdownMenuItem(value: 'CNG', child: Text(context.tr('CNG'))),
            DropdownMenuItem(value: 'Rickshaw', child: Text(context.tr('Rickshaw'))),
            DropdownMenuItem(value: 'Ride-share', child: Text(context.tr('Ride-share'))),
          ],
          onChanged: (value) => setState(() => _vehicle = value ?? 'CNG'),
        ),
        TextField(controller: _plate, decoration: InputDecoration(labelText: context.tr('Plate, as you type it'))),
        TextField(controller: _place, decoration: InputDecoration(labelText: context.tr('Destination'))),
        TextButton(
          onPressed: () async {
            final image = await ImagePicker().pickImage(source: ImageSource.camera);
            if (image != null) setState(() => _photo = image);
          },
          child: Text(_photo == null ? 'Photo of the vehicle' : 'Photo saved on this phone until upload'),
        ),
        FilledButton(onPressed: _busy || _sharing ? null : _start, child: Text(context.tr('Start ride check-in'))),
        if (_sharing) TextButton(onPressed: _stopShare, child: Text(context.tr('Stop sharing'))),
        if (_routePoints.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            _sharing ? 'Live ride route' : 'Planned ride route',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _livePoint ?? _routePoints.first,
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
                      Polyline(points: _routePoints, strokeWidth: 5, color: Colors.indigo),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      if (_livePoint != null)
                        Marker(
                          point: _livePoint!,
                          width: 40,
                          height: 40,
                          child: const Icon(Icons.directions_car, color: Colors.indigo, size: 32),
                        ),
                      if (_destination != null)
                        Marker(
                          point: _destination!,
                          width: 36,
                          height: 36,
                          child: const Icon(Icons.flag, color: Colors.redAccent, size: 30),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ]),
    );
  }
}
