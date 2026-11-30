import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
import '../core/app_colors.dart';
import '../core/di/backend_locator.dart';
import '../core/models/geo_types.dart';
import '../core/geo/bangladesh_bounds.dart';
import '../models/danger_alert.dart';
import '../models/chat_contact.dart';
import '../services/chat_service.dart';
import '../views/chat/chat_thread_screen.dart';
import '../views/home/safe_route_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class GoogleMapWidget extends StatefulWidget {
  final LatLng? initialCenter;
  final List<DangerAlert>? alerts;
  final double initialZoom;
  final bool showUserLocation;
  final bool followUserLocation;
  final int recenterRequestId;

  const GoogleMapWidget({
    Key? key,
    this.initialCenter,
    this.alerts,
    this.initialZoom = 13.0,
    this.showUserLocation = true,
    this.followUserLocation = false,
    this.recenterRequestId = 0,
  }) : super(key: key);

  @override
  State<GoogleMapWidget> createState() => _GoogleMapWidgetState();
}

class _GoogleMapWidgetState extends State<GoogleMapWidget> {
  GoogleMapController? _controller;
  final ChatService _chatService = ChatService();
  BitmapDescriptor? _userMarkerIcon;
  Map<String, dynamic> _userProfile = {};
  final Map<int, BitmapDescriptor> _severityMarkerCache = {};

  @override
  void initState() {
    super.initState();
    _loadUserProfileAndMarker();
    _buildSeverityMarkers();
  }

  Future<void> _buildSeverityMarkers() async {
    for (int s = 1; s <= 5; s++) {
      try {
        final icon = await _createRoundSeverityMarker(s);
        if (!mounted) return;
        setState(() => _severityMarkerCache[s] = icon);
      } catch (_) {}
    }
  }

  Future<void> _loadUserProfileAndMarker() async {
    try {
      final user = BackendLocator.instance.authRepository.currentUser;
      if (user == null) return;
      final data = await BackendLocator.instance.apiClient.get<Map<String, dynamic>>('/users/me');
      if (!mounted) return;
      final photoUrl = (data['photo_url'] as String?) ??
          (data['photoUrl'] as String?) ??
          (data['profileImage'] as String?);
      setState(() {
        _userProfile = {
          'name': ((data['display_name'] ?? data['name']) as String?)?.trim() ??
              user.displayName ??
              'You',
          'email': (data['email'] as String?) ?? user.email ?? '',
          'phoneNumber': (data['phone_number'] as String?) ??
              (data['phoneNumber'] as String?) ??
              (data['phone'] as String?) ??
              '',
          'alternativePhoneNumber': (data['alternativePhoneNumber'] as String?) ?? '',
          'ageRange': (data['ageRange'] as String?) ?? '',
          'gender': (data['gender'] as String?) ?? '',
          'bloodGroup': (data['bloodGroup'] as String?) ?? '',
          'cityArea': (data['cityArea'] as String?) ?? '',
          'occupationType': (data['occupationType'] as String?) ?? '',
          'workplaceInstitutionName': (data['workplaceInstitutionName'] as String?) ?? '',
          'emergencyNote': (data['emergencyNote'] as String?) ?? '',
          'photoUrl': photoUrl,
        };
      });
      BitmapDescriptor? icon;
      if (photoUrl != null && photoUrl.isNotEmpty) {
        try {
          icon = await _bitmapDescriptorCircleFromUrl(photoUrl, size: 112);
        } catch (_) {
          icon = await _createRoundPlaceholderMarker();
        }
      } else {
        icon = await _createRoundPlaceholderMarker();
      }
      if (!mounted) return;
      setState(() => _userMarkerIcon = icon);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant GoogleMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newCenter = widget.initialCenter;
    if (newCenter == null || _controller == null) return;
    final centerChanged = oldWidget.initialCenter == null ||
        oldWidget.initialCenter!.latitude != newCenter.latitude ||
        oldWidget.initialCenter!.longitude != newCenter.longitude;
    final manualRecenter = oldWidget.recenterRequestId != widget.recenterRequestId;

    if ((widget.followUserLocation && centerChanged) || manualRecenter) {
      _controller!.animateCamera(
        CameraUpdate.newLatLng(newCenter),
      );
    }
  }

  Set<Marker> _buildMarkers() {
    final Set<Marker> markers = {};
    if (widget.showUserLocation &&
        widget.initialCenter != null &&
        _userMarkerIcon != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('user_location'),
          position: widget.initialCenter!,
          icon: _userMarkerIcon!,
          zIndex: 10,
          onTap: () => _showProfilePopup(context),
        ),
      );
    }
    if (widget.alerts != null) {
      for (final alert in widget.alerts!) {
        final severity = alert.severity.clamp(1, 5);
        final icon = _severityMarkerCache[severity] ??
            BitmapDescriptor.defaultMarkerWithHue(_severityToHue(severity));
        markers.add(
          Marker(
            markerId: MarkerId(alert.id),
            position: LatLng(
              alert.location.latitude,
              alert.location.longitude,
            ),
            icon: icon,
            infoWindow: InfoWindow(
              title: alert.title,
              snippet: alert.alertType,
            ),
            onTap: () => _showAlertDetails(context, alert),
          ),
        );
      }
    }
    return markers;
  }

  Future<BitmapDescriptor> _bitmapDescriptorCircleFromUrl(String url, {int size = 112}) async {
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200) throw Exception('Failed to load image');
    final bytes = response.bodyBytes;
    final codec = await ui.instantiateImageCodec(
      Uint8List.fromList(bytes),
      targetWidth: size,
      targetHeight: size,
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;
    const ringWidth = 4.0;
    const totalSize = 120.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(totalSize / 2, totalSize / 2);
    final radius = (totalSize / 2) - ringWidth;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: radius)));
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final dst = Rect.fromCircle(center: center, radius: radius);
    canvas.drawImageRect(image, src, dst, Paint());
    canvas.restore();
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth
      ..color = Colors.white;
    canvas.drawCircle(center, radius, borderPaint);
    final shadowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.black26;
    canvas.drawCircle(center, radius + ringWidth - 1, shadowPaint);
    final picture = recorder.endRecording();
    final img = await picture.toImage(totalSize.toInt(), totalSize.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw Exception('Could not encode');
    return BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
  }

  Future<BitmapDescriptor> _createRoundPlaceholderMarker() async {
    const size = 56.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(size / 2, size / 2);
    final radius = size / 2 - 3;
    canvas.drawCircle(center, radius, Paint()..color = AppColors.primary);
    canvas.drawCircle(center, radius, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white);
    final paragraph = _buildParagraph('?', 24, Colors.white);
    paragraph.layout(ui.ParagraphConstraints(width: size));
    canvas.drawParagraph(paragraph, Offset(
      center.dx - paragraph.width / 2,
      center.dy - paragraph.height / 2,
    ));
    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw Exception('Could not encode');
    return BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
  }

  Future<BitmapDescriptor> _createRoundSeverityMarker(int severity) async {
    const size = 56.0;
    final color = _getSeverityColor(severity);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(size / 2, size / 2);
    final radius = size / 2 - 3;
    canvas.drawCircle(center, radius, Paint()..color = color);
    canvas.drawCircle(center, radius, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white);
    final paragraph = _buildParagraph('$severity', 22, Colors.white);
    paragraph.layout(ui.ParagraphConstraints(width: size));
    canvas.drawParagraph(paragraph, Offset(
      center.dx - paragraph.width / 2,
      center.dy - paragraph.height / 2,
    ));
    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw Exception('Could not encode');
    return BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
  }

  ui.Paragraph _buildParagraph(String text, double fontSize, Color color) {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.bold,
      fontFamily: 'Roboto',
    ));
    builder.pushStyle(ui.TextStyle(color: ui.Color(color.value)));
    builder.addText(text);
    return builder.build();
  }

  void _showProfilePopup(BuildContext context) {
    final name = (_userProfile['name'] as String?)?.trim().isNotEmpty == true
        ? _userProfile['name'] as String
        : 'You';
    final email = _userProfile['email'] as String? ?? '';
    final phone = _userProfile['phoneNumber'] as String? ?? '';
    final altPhone = _userProfile['alternativePhoneNumber'] as String? ?? '';
    final age = _userProfile['ageRange'] as String? ?? '';
    final gender = _userProfile['gender'] as String? ?? '';
    final blood = _userProfile['bloodGroup'] as String? ?? '';
    final city = _userProfile['cityArea'] as String? ?? '';
    final occupation = _userProfile['occupationType'] as String? ?? '';
    final workplace = _userProfile['workplaceInstitutionName'] as String? ?? '';
    final note = _userProfile['emergencyNote'] as String? ?? '';
    final photoUrl = _userProfile['photoUrl'] as String?;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Column(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: CircleAvatar(
                        radius: 44,
                        backgroundColor: AppColors.indigoBloom,
                        backgroundImage: (photoUrl != null && photoUrl.isNotEmpty)
                            ? NetworkImage(photoUrl)
                            : null,
                        child: (photoUrl == null || photoUrl.isEmpty)
                            ? Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'Y',
                                style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(context.tr('Your profile (from Edit Profile)'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _profileRow(Icons.email_outlined, 'Email', email),
              if (phone.isNotEmpty) _profileRow(Icons.phone_outlined, 'Phone', phone),
              if (altPhone.isNotEmpty) _profileRow(Icons.phone_android_outlined, 'Alt. phone', altPhone),
              if (age.isNotEmpty || gender.isNotEmpty)
                _profileRow(Icons.person_outline, 'Age • Gender', [age, gender].where((e) => e.isNotEmpty).join(' • ')),
              if (blood.isNotEmpty) _profileRow(Icons.bloodtype_outlined, 'Blood group', blood),
              if (city.isNotEmpty) _profileRow(Icons.location_on_outlined, 'Area', city),
              if (occupation.isNotEmpty || workplace.isNotEmpty)
                _profileRow(Icons.work_outline, 'Occupation', workplace.isNotEmpty ? '$occupation @ $workplace' : occupation),
              if (note.isNotEmpty) _profileRow(Icons.info_outline, 'If found, please contact', note, maxLines: 3),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileRow(IconData icon, String label, String value, {int maxLines = 1}) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.white,
                    height: 1.3,
                  ),
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  double _severityToHue(int severity) {
    switch (severity) {
      case 1:
        return BitmapDescriptor.hueAzure;
      case 2:
        return BitmapDescriptor.hueGreen;
      case 3:
        return BitmapDescriptor.hueOrange;
      case 4:
      case 5:
      default:
        return BitmapDescriptor.hueRed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final initialPosition = widget.initialCenter ??
        const LatLng(23.8103, 90.4125); // Default Dhaka, Bangladesh

    final clamped = BangladeshBounds.contains(
          initialPosition.latitude,
          initialPosition.longitude,
        )
        ? initialPosition
        : LatLng(BangladeshBounds.center.latitude, BangladeshBounds.center.longitude);

    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: clamped,
        zoom: widget.initialZoom,
      ),
      onMapCreated: (GoogleMapController c) {
        _controller = c;
      },
      cameraTargetBounds: BangladeshBounds.googleCameraTargetBounds,
      minMaxZoomPreference: const MinMaxZoomPreference(6.2, 18),
      myLocationEnabled: false,
      myLocationButtonEnabled: false,
      markers: _buildMarkers(),
      mapType: MapType.normal,
    );
  }

  Future<void> _showAlertDetails(BuildContext context, DangerAlert alert) async {
    Map<String, dynamic> publicData = <String, dynamic>{};
    try {
      publicData = await BackendLocator.instance.apiClient
          .get<Map<String, dynamic>>('/users/${alert.userId}');
    } catch (_) {}
    if (!mounted) return;
    final publicEmail = (publicData['email'] as String?) ?? '';
    final publicPhone = (publicData['phoneNumber'] as String?) ?? '';
    final publicAltPhone = (publicData['alternativePhoneNumber'] as String?) ?? '';
    final publicAge = (publicData['ageRange'] as String?) ?? '';
    final publicGender = (publicData['gender'] as String?) ?? '';
    final publicBlood = (publicData['bloodGroup'] as String?) ?? '';
    final publicCity = (publicData['cityArea'] as String?) ?? '';
    final publicOccupation = (publicData['occupationType'] as String?) ?? '';
    final publicWorkplace = (publicData['workplaceInstitutionName'] as String?) ?? '';
    final publicNote = (publicData['emergencyNote'] as String?) ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.92,
        expand: false,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _getSeverityColor(alert.severity).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _getAlertTypeIcon(alert.alertType),
                    color: _getSeverityColor(alert.severity),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alert.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        alert.alertType,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _getSeverityColor(alert.severity),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Level ${alert.severity}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            if (alert.isDemo) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Sample — demo data, not a live community alert',
                  style: TextStyle(color: Colors.amber, fontSize: 13),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              alert.description,
              style: const TextStyle(
                fontSize: 16,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.location_on, size: 16, color: Colors.white60),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    alert.locationName,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 14,
                    ),
                  ),
                ),
                const Icon(Icons.access_time, size: 16, color: Colors.white60),
                const SizedBox(width: 4),
                Text(
                  _formatTimestamp(alert.timestamp),
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            if (alert.userName.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.person, size: 16, color: Colors.white60),
                  SizedBox(width: 4),
                  Text(context.tr('Reported by:'),
                    style: TextStyle(fontSize: 14, color: Colors.white60),
                  ),
                ],
              ),
              Text(
                '  ${alert.userName}',
                style: const TextStyle(fontSize: 14, color: Colors.white60),
              ),
            ],
            if (publicEmail.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                publicEmail,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            if (publicPhone.isNotEmpty || publicAltPhone.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (publicPhone.isNotEmpty) publicPhone,
                  if (publicAltPhone.isNotEmpty) 'Alt: $publicAltPhone',
                ].join(' • '),
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            if (publicAge.isNotEmpty || publicGender.isNotEmpty || publicBlood.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (publicAge.isNotEmpty) publicAge,
                  if (publicGender.isNotEmpty) publicGender,
                  if (publicBlood.isNotEmpty) 'BG: $publicBlood',
                ].join(' • '),
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            if (publicCity.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                publicCity,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            if (publicOccupation.isNotEmpty || publicWorkplace.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                publicWorkplace.isNotEmpty
                    ? '$publicOccupation @ $publicWorkplace'
                    : publicOccupation,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            if (publicNote.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                publicNote,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _openInAppRoute(alert),
                    icon: const Icon(Icons.directions),
                    label: Text(context.tr('Route')),
                  ),
                ),
                const SizedBox(width: 8),
                if (alert.userId.isNotEmpty &&
                    alert.userId != BackendLocator.instance.authRepository.currentUser?.id)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final navigator = Navigator.of(context);
                        final messenger = ScaffoldMessenger.of(context);
                        final contact = ChatContact(
                          uid: alert.userId,
                          name: alert.userName.isNotEmpty ? alert.userName : 'Reporter',
                          email: publicEmail,
                          photoUrl: (publicData['photoUrl'] as String?) ??
                              (publicData['profileImage'] as String?),
                        );
                        Navigator.pop(context);
                        try {
                          final thread =
                              await _chatService.getOrCreateDirectThread(contact);
                          if (!mounted) return;
                          navigator.push(
                            MaterialPageRoute(
                              builder: (_) => ChatThreadScreen(
                                threadId: thread.id,
                                peerId: contact.uid,
                                peerName: contact.name,
                                peerPhotoUrl: contact.photoUrl,
                              ),
                            ),
                          );
                        } catch (_) {
                          if (!mounted) return;
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(context.tr('Unable to connect to reporter chat.')),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.chat_bubble),
                      label: Text(context.tr('Chat with reporter')),
                    ),
                  ),
              ],
            ),
            TextButton(
              onPressed: () => _openExternalMaps(alert),
              child: Text(context.tr('Open in Google Maps')),
            ),
            const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  void _openInAppRoute(DangerAlert alert) {
    final navigator = Navigator.of(context);
    Navigator.pop(context);
    navigator.push(
      MaterialPageRoute(
        builder: (_) => SafeRouteScreen(
          destLat: alert.location.latitude,
          destLng: alert.location.longitude,
          destName: alert.locationName.isNotEmpty ? alert.locationName : alert.title,
        ),
      ),
    );
  }

  Future<void> _openExternalMaps(DangerAlert alert) async {
    final lat = alert.location.latitude;
    final lng = alert.location.longitude;
    final mapsUrl = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=walking',
    );
    final launched = await launchUrl(mapsUrl, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Could not open Google Maps route'))),
      );
    }
  }

  Color _getSeverityColor(int severity) {
    switch (severity) {
      case 1:
        return AppColors.blueEnergy;
      case 2:
        return AppColors.success;
      case 3:
        return AppColors.raspberryPlum;
      case 4:
      case 5:
        return AppColors.neonPink;
      default:
        return Colors.grey;
    }
  }

  IconData _getAlertTypeIcon(String alertType) {
    switch (alertType) {
      case 'Robbery':
        return Icons.money_off;
      case 'Assault':
        return Icons.personal_injury;
      case 'Suspicious Activity':
        return Icons.visibility;
      case 'Harassment':
        return Icons.person_off;
      case 'Traffic Accident':
        return Icons.car_crash;
      case 'Fire':
        return Icons.local_fire_department;
      case 'Natural Disaster':
        return Icons.storm;
      case 'Emergency SOS':
        return Icons.sos;
      default:
        return Icons.warning_amber_rounded;
    }
  }

  String _formatTimestamp(Timestamp timestamp) {
    final dateTime = timestamp.toDate();
    final now = DateTime.now();
    final difference = now.difference(dateTime);
    if (difference.inDays > 0) {
      return '${difference.inDays} ${difference.inDays == 1 ? 'day' : 'days'} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} ${difference.inHours == 1 ? 'hour' : 'hours'} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} ${difference.inMinutes == 1 ? 'minute' : 'minutes'} ago';
    } else {
      return 'Just now';
    }
  }
}
