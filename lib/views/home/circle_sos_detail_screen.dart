import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_colors.dart';
import '../../core/di/backend_locator.dart';
import '../../models/chat_contact.dart';
import '../../services/chat_service.dart';
import '../chat/chat_thread_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class CircleSosDetailScreen extends StatefulWidget {
  const CircleSosDetailScreen({
    super.key,
    required this.sosId,
    this.initialData,
  });

  final String sosId;
  final Map<String, dynamic>? initialData;

  @override
  State<CircleSosDetailScreen> createState() => _CircleSosDetailScreenState();
}

class _CircleSosDetailScreenState extends State<CircleSosDetailScreen> {
  final MapController _mapController = MapController();
  Map<String, dynamic>? _detail;
  bool _loading = true;
  bool _acknowledging = false;
  String? _error;
  StreamSubscription? _wsSub;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _detail = widget.initialData;
    _loadDetail();
    _subscribeLive();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_detail?['status'] != 'resolved') {
        _loadDetail(silent: true);
      }
    });
  }

  Future<void> _subscribeLive() async {
    try {
      await BackendLocator.instance.wsClient.connect();
      BackendLocator.instance.wsClient.subscribe('sos:${widget.sosId}');
      _wsSub = BackendLocator.instance.wsClient.events.listen((event) {
        if (event.resourceId == widget.sosId &&
            (event.eventType == 'sos.location.updated' ||
                event.eventType == 'sos.status.updated' ||
                event.eventType == 'sos.resolved')) {
          _loadDetail(silent: true);
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    BackendLocator.instance.wsClient.unsubscribe('sos:${widget.sosId}');
    _wsSub?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDetail({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await BackendLocator.instance.apiClient
          .get<Map<String, dynamic>>('/sos/${widget.sosId}/detail');
      if (!mounted) return;
      setState(() {
        _detail = data;
        _loading = false;
        _error = null;
      });
      final lat = (data['latitude'] as num?)?.toDouble();
      final lng = (data['longitude'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        try {
          _mapController.move(LatLng(lat, lng), _mapController.camera.zoom);
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_detail == null) _error = e.toString();
      });
    }
  }

  Future<void> _acknowledge({String? customNote}) async {
    setState(() => _acknowledging = true);
    try {
      await BackendLocator.instance.apiClient.post<Map<String, dynamic>>(
        '/sos/${widget.sosId}/acknowledge',
        data: {'note': customNote ?? 'On my way to help!'},
      );
      Fluttertoast.showToast(msg: context.tr('SOS acknowledged'));
      await _loadDetail(silent: true);
    } catch (e) {
      Fluttertoast.showToast(msg: 'Failed to acknowledge: $e');
    } finally {
      if (mounted) setState(() => _acknowledging = false);
    }
  }

  Future<void> _promptAcknowledge() async {
    final controller = TextEditingController(text: 'On my way! Stay safe.');
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceCard,
        title: Text(context.tr('Respond to SOS'), style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          maxLines: 2,
          decoration: InputDecoration(
            labelText: context.tr('Message to sender'),
            labelStyle: const TextStyle(color: Colors.white70),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(context.tr('Send & Acknowledge')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (note != null) {
      await _acknowledge(customNote: note.isEmpty ? 'On my way!' : note);
    }
  }

  Future<void> _callSender(String? phone) async {
    if (phone == null || phone.trim().isEmpty) {
      Fluttertoast.showToast(msg: context.tr('No phone number available'));
      return;
    }
    final uri = Uri(scheme: 'tel', path: phone.trim());
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      Fluttertoast.showToast(msg: context.tr('Cannot open dialer'));
    }
  }

  Future<void> _openDirections(double lat, double lng) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _openChat() async {
    final senderId = _detail?['user_id']?.toString() ?? '';
    final senderName = _detail?['sender_name']?.toString() ?? 'User';
    final senderPhoto = _detail?['sender_photo_url']?.toString();
    if (senderId.isEmpty) return;
    try {
      final thread = await ChatService().getOrCreateDirectThread(
        ChatContact(uid: senderId, name: senderName, email: '', photoUrl: senderPhoto),
      );
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            threadId: thread.id,
            peerId: senderId,
            peerName: senderName,
            peerPhotoUrl: senderPhoto,
          ),
        ),
      );
    } catch (e) {
      Fluttertoast.showToast(msg: 'Could not open chat: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final senderName = d?['sender_name']?.toString() ?? 'Close Circle Member';
    final senderPhone = d?['sender_phone']?.toString();
    final bloodGroup = d?['sender_blood_group']?.toString();
    final emergencyNote = d?['sender_emergency_note']?.toString();
    final status = d?['status']?.toString() ?? 'active';
    final eventType = d?['event_type']?.toString() ?? 'manual';
    final description = d?['description']?.toString();
    final lat = (d?['latitude'] as num?)?.toDouble();
    final lng = (d?['longitude'] as num?)?.toDouble();
    final acks = (d?['acknowledgements'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final trail = (d?['locations'] as List? ?? const [])
        .whereType<Map>()
        .map((e) {
          final la = (e['latitude'] as num?)?.toDouble();
          final ln = (e['longitude'] as num?)?.toDouble();
          return (la != null && ln != null) ? LatLng(la, ln) : null;
        })
        .whereType<LatLng>()
        .toList();

    final isResolved = status == 'resolved';
    final myUid = BackendLocator.instance.authRepository.currentUser?.id;
    final iAlreadyAcked = myUid != null && acks.any((a) => a['user_id'] == myUid);

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: isResolved ? AppColors.surfaceDark : Colors.red.shade900,
        title: Text(
          isResolved ? '$senderName · Resolved' : '🚨 SOS · $senderName',
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _loadDetail(),
          ),
        ],
      ),
      body: _loading && d == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && d == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, style: const TextStyle(color: Colors.white70)),
                  ),
                )
              : ListView(
                  children: [
                    if (lat != null && lng != null)
                      SizedBox(
                        height: 280,
                        child: FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: LatLng(lat, lng),
                            initialZoom: 15.5,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.example.pashe_achi_app_project',
                            ),
                            if (trail.length > 1)
                              PolylineLayer(
                                polylines: [
                                  Polyline(
                                    points: trail,
                                    color: Colors.redAccent,
                                    strokeWidth: 4,
                                  ),
                                ],
                              ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: LatLng(lat, lng),
                                  width: 60,
                                  height: 60,
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: isResolved ? Colors.green : Colors.red,
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                        child: const Icon(Icons.sos, color: Colors.white, size: 22),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        height: 120,
                        color: AppColors.surfaceCard,
                        alignment: Alignment.center,
                        child: Text(
                          context.tr('Waiting for GPS location...'),
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceCard,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isResolved ? Colors.green.withValues(alpha: 0.5) : Colors.redAccent,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: isResolved ? Colors.green : Colors.red,
                                      child: Text(
                                        senderName.isNotEmpty ? senderName[0].toUpperCase() : '?',
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            senderName,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          Text(
                                            'Type: ${eventType.toUpperCase()} · Status: ${status.toUpperCase()}',
                                            style: TextStyle(
                                              color: isResolved ? Colors.greenAccent : Colors.orangeAccent,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (description != null && description.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(description, style: const TextStyle(color: Colors.white)),
                                ],
                                if (lat != null && lng != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Coordinates: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                  ),
                                ],
                                if (bloodGroup != null && bloodGroup.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Blood Group: $bloodGroup',
                                    style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600),
                                  ),
                                ],
                                if (emergencyNote != null && emergencyNote.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Medical/Emergency Note: $emergencyNote',
                                    style: const TextStyle(color: Colors.amberAccent, fontSize: 13),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (!isResolved)
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: iAlreadyAcked ? Colors.green.shade700 : AppColors.primary,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                ),
                                onPressed: _acknowledging ? null : _promptAcknowledge,
                                icon: const Icon(Icons.check_circle_outline),
                                label: Text(
                                  iAlreadyAcked
                                      ? context.tr('Update Response / Note')
                                      : context.tr('Acknowledge SOS ("On my way")'),
                                ),
                              ),
                            ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _callSender(senderPhone),
                                  icon: const Icon(Icons.phone, color: Colors.greenAccent),
                                  label: Text(context.tr('Call')),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _openChat,
                                  icon: const Icon(Icons.chat_bubble_outline, color: Colors.lightBlueAccent),
                                  label: Text(context.tr('Chat')),
                                ),
                              ),
                              if (lat != null && lng != null) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _openDirections(lat, lng),
                                    icon: const Icon(Icons.directions, color: Colors.amber),
                                    label: Text(context.tr('Navigate')),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'Circle Responses (${acks.length})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (acks.isEmpty)
                            Text(
                              context.tr('No circle member has acknowledged yet.'),
                              style: const TextStyle(color: Colors.white54),
                            )
                          else
                            for (final ack in acks)
                              Card(
                                color: AppColors.surfaceCard,
                                child: ListTile(
                                  leading: const Icon(Icons.verified_user, color: Colors.greenAccent),
                                  title: Text(
                                    ack['display_name']?.toString() ?? 'Member',
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                  subtitle: Text(
                                    ack['note']?.toString() ?? 'Acknowledged',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}
