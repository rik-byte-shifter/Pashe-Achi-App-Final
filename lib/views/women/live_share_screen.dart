import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/di/backend_locator.dart';
import '../../core/geo/bangladesh_bounds.dart';
import '../../core/models/geo_types.dart';
import '../../services/women/circle_service.dart';
import '../../services/women/live_share_service.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class LiveShareScreen extends StatefulWidget {
  const LiveShareScreen({super.key});

  @override
  State<LiveShareScreen> createState() => _LiveShareScreenState();
}

class _LiveShareScreenState extends State<LiveShareScreen> {
  final _share = LiveShareService();
  String? _activeId;

  Future<void> _start() async {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    if (uid == null) return;
    final members = await CircleService().members(uid);
    if (members.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('Add someone to your circle first.'))));
      return;
    }
    final id = await _share.start(members);
    if (mounted) setState(() => _activeId = id);
  }

  @override
  void dispose() {
    if (_activeId != null) _share.stop();
    super.dispose();
  }

  bool _isLiveShareVisible(Map<String, dynamic> data) {
    if (data['active'] == false) return false;
    final expires = data['expiresAt'];
    if (expires is Timestamp && expires.toDate().isBefore(DateTime.now())) {
      return false;
    }
    return true;
  }

  Future<List<Map<String, dynamic>>> _loadVisibleShares() async {
    try {
      final res = await BackendLocator.instance.apiClient.get<dynamic>('/rides');
      if (res is List) {
        return res
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where(_isLiveShareVisible)
            .toList();
      }
    } catch (_) {}
    return const <Map<String, dynamic>>[];
  }

  @override
  Widget build(BuildContext context) {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    return WomenScaffold(
      title: context.tr('Live location'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('Exact location goes only to your circle. Updates about every 15 seconds, for up to 2 hours.')),
        const SizedBox(height: 12),
        FilledButton(onPressed: _activeId == null ? _start : null, child: Text(context.tr('Start sharing'))),
        if (_activeId != null)
          TextButton(
            onPressed: () async {
              await _share.stop();
              if (mounted) setState(() => _activeId = null);
            },
            child: Text(context.tr('Stop sharing')),
          ),
        const Divider(),
        Text(context.tr('Shares you can see')),
        if (uid == null) Text(context.tr('Sign in to view a share.')),
        if (uid != null)
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _loadVisibleShares(),
            builder: (context, snapshot) {
              final docs = snapshot.data ?? const <Map<String, dynamic>>[];
              if (docs.isEmpty) return Text(context.tr('No active share from your circle.'));
              return Column(children: [
                for (final doc in docs)
                  _ShareTile(id: (doc['id'] ?? '').toString(), data: doc),
              ]);
            },
          ),
      ]),
    );
  }
}

class _ShareTile extends StatelessWidget {
  const _ShareTile({required this.id, required this.data});
  final String id;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final updated = (data['updatedAt'] as Timestamp?)?.toDate();
    final stale = updated == null || DateTime.now().difference(updated).inSeconds > 90;
    final lat = (data['lat'] as num?)?.toDouble();
    final lng = (data['lng'] as num?)?.toDouble();
    final age = updated == null ? null : DateTime.now().difference(updated);
    final ageLabel = age == null
        ? 'Waiting for first fix'
        : age.inSeconds < 60
            ? '${age.inSeconds}s ago'
            : '${age.inMinutes}m ago';
    return ListTile(
      title: Text(stale ? 'No update for a while' : 'Live · $ageLabel'),
      subtitle: Text(stale ? 'The phone may be offline or out of battery.' : 'Tap for live map'),
      onTap: lat == null || lng == null
          ? null
          : () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => _LiveShareMap(shareId: id)),
              ),
    );
  }
}

class _LiveShareMap extends StatefulWidget {
  const _LiveShareMap({required this.shareId});
  final String shareId;

  @override
  State<_LiveShareMap> createState() => _LiveShareMapState();
}

class _LiveShareMapState extends State<_LiveShareMap> {
  final _mapController = MapController();
  final List<LatLng> _trail = [];
  LatLng? _lastPoint;

  Stream<Map<String, dynamic>?> _watchShare() async* {
    while (mounted) {
      try {
        final data = await BackendLocator.instance.apiClient
            .get<Map<String, dynamic>>('/rides/${widget.shareId}');
        yield data;
      } catch (_) {}
      await Future<void>.delayed(const Duration(seconds: 15));
    }
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Live location'),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _watchShare(),
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final active = data['active'] != false;
          final expires = data['expiresAt'];
          final expired = expires is Timestamp && expires.toDate().isBefore(DateTime.now());
          final lat = (data['lat'] as num?)?.toDouble();
          final lng = (data['lng'] as num?)?.toDouble();
          final updated = (data['updatedAt'] as Timestamp?)?.toDate();
          if (lat == null || lng == null) {
            return const Center(child: Text('Waiting for GPS…'));
          }
          final point = LatLng(lat, lng);
          if (_lastPoint == null ||
              _lastPoint!.latitude != point.latitude ||
              _lastPoint!.longitude != point.longitude) {
            _lastPoint = point;
            _trail.add(point);
            if (_trail.length > 80) {
              _trail.removeRange(0, _trail.length - 80);
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                try {
                  _mapController.move(point, _mapController.camera.zoom);
                } catch (_) {}
              }
            });
          }
          final age = updated == null ? null : DateTime.now().difference(updated);
          final status = !active || expired
              ? 'Share ended'
              : age == null
                  ? 'Live'
                  : age.inSeconds < 60
                      ? 'Updated ${age.inSeconds}s ago'
                      : 'Updated ${age.inMinutes}m ago';

          return Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: 16,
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
                  if (_trail.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(points: List<LatLng>.from(_trail), strokeWidth: 4, color: Colors.redAccent),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: point,
                        width: 44,
                        height: 44,
                        child: const Icon(Icons.navigation, color: Colors.red, size: 36),
                      ),
                    ],
                  ),
                ],
              ),
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                child: Material(
                  elevation: 2,
                  borderRadius: BorderRadius.circular(10),
                  color: Colors.white.withValues(alpha: 0.95),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Text(
                      status,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: (!active || expired) ? Colors.grey[700] : Colors.red[800],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
