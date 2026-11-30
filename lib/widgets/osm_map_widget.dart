import 'package:flutter/material.dart';
import '../core/app_colors.dart';
import '../core/di/backend_locator.dart';
import '../core/models/geo_types.dart';
import '../core/geo/bangladesh_bounds.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import '../models/danger_alert.dart';
import '../models/chat_contact.dart';
import '../services/chat_service.dart';
import '../views/chat/chat_thread_screen.dart';
import '../views/home/safe_route_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class OSMMapWidget extends StatefulWidget {
  final LatLng? initialCenter;
  final List<DangerAlert>? alerts;
  final double initialZoom;
  final bool showUserLocation;
  final bool followUserLocation;
  final int recenterRequestId;
  final Function(LatLng)? onTap;

  const OSMMapWidget({
    Key? key,
    this.initialCenter,
    this.alerts,
    this.initialZoom = 13.0,
    this.showUserLocation = true,
    this.followUserLocation = false,
    this.recenterRequestId = 0,
    this.onTap,
  }) : super(key: key);

  @override
  State<OSMMapWidget> createState() => _OSMMapWidgetState();
}

class _OSMMapWidgetState extends State<OSMMapWidget> {
  final MapController _mapController = MapController();
  final ChatService _chatService = ChatService();
  Timer? _mapAnimationTimer;
  String _currentUserName = 'You';
  String _currentUserEmail = '';
  String _currentUserPhone = '';
  String? _currentUserPhotoUrl;
  String _currentUserAltPhone = '';
  String _currentUserAgeRange = '';
  String _currentUserGender = '';
  String _currentUserBloodGroup = '';
  String _currentUserCityArea = '';
  String _currentUserOccupationType = '';
  String _currentUserWorkplace = '';
  String _currentUserEmergencyNote = '';
  bool _showCurrentUserPopup = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentUserProfile();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.initialCenter == null) return;
      _animateMapMove(widget.initialCenter!, zoom: widget.initialZoom);
    });
  }

  @override
  void didUpdateWidget(covariant OSMMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldCenter = oldWidget.initialCenter;
    final newCenter = widget.initialCenter;
    if (newCenter == null) return;
    final centerChanged = oldCenter == null ||
        oldCenter.latitude != newCenter.latitude ||
        oldCenter.longitude != newCenter.longitude;
    final manualRecenterRequested =
        oldWidget.recenterRequestId != widget.recenterRequestId;

    if ((widget.followUserLocation && centerChanged) || manualRecenterRequested) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final currentZoom = _mapController.camera.zoom;
        _animateMapMove(newCenter, zoom: currentZoom);
      });
    }
  }

  void _animateMapMove(
    LatLng destination, {
    double? zoom,
    Duration duration = const Duration(milliseconds: 280),
  }) {
    if (!mounted) return;

    final startCenter = _mapController.camera.center;
    final startZoom = _mapController.camera.zoom;
    final targetZoom = zoom ?? startZoom;

    const frameMs = 16; // ~60fps
    final totalFrames = (duration.inMilliseconds / frameMs).round().clamp(1, 120);
    int frame = 0;

    _mapAnimationTimer?.cancel();
    _mapAnimationTimer = Timer.periodic(const Duration(milliseconds: frameMs), (timer) {
      frame++;
      final t = (frame / totalFrames).clamp(0.0, 1.0);
      final eased = Curves.easeOutCubic.transform(t);

      final lat = startCenter.latitude +
          (destination.latitude - startCenter.latitude) * eased;
      final lng = startCenter.longitude +
          (destination.longitude - startCenter.longitude) * eased;
      final z = startZoom + (targetZoom - startZoom) * eased;

      _mapController.move(LatLng(lat, lng), z);

      if (frame >= totalFrames) {
        timer.cancel();
        _mapController.move(destination, targetZoom);
      }
    });
  }

  @override
  void dispose() {
    _mapAnimationTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCurrentUserProfile() async {
    try {
      final user = BackendLocator.instance.authRepository.currentUser;
      if (user == null) return;

      final data = await BackendLocator.instance.apiClient.get<Map<String, dynamic>>('/users/me');

      if (!mounted) return;
      final nameVal = ((data['display_name'] ?? data['name']) as String?)?.trim();
      setState(() {
        _currentUserName = (nameVal != null && nameVal.isNotEmpty)
            ? nameVal
            : (user.displayName ?? 'You');
        _currentUserEmail = (data['email'] as String?)?.trim() ?? (user.email ?? '');
        _currentUserPhone =
            (data['phone_number'] as String?) ?? (data['phoneNumber'] as String?) ?? (data['phone'] as String?) ?? '';
        _currentUserPhotoUrl =
            (data['photo_url'] as String?) ?? (data['photoUrl'] as String?) ?? (data['profileImage'] as String?);
        _currentUserAltPhone = (data['alternativePhoneNumber'] as String?) ?? '';
        _currentUserAgeRange = (data['ageRange'] as String?) ?? '';
        _currentUserGender = (data['gender'] as String?) ?? '';
        _currentUserBloodGroup = (data['bloodGroup'] as String?) ?? '';
        _currentUserCityArea = (data['cityArea'] as String?) ?? '';
        _currentUserOccupationType = (data['occupationType'] as String?) ?? '';
        _currentUserWorkplace = (data['workplaceInstitutionName'] as String?) ?? '';
        _currentUserEmergencyNote = (data['emergencyNote'] as String?) ?? '';
      });
    } catch (_) {
      // Keep defaults if profile cannot be fetched.
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawCenter = widget.initialCenter ?? BangladeshBounds.center;
    final center = BangladeshBounds.contains(rawCenter.latitude, rawCenter.longitude)
        ? rawCenter
        : BangladeshBounds.center;
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: center,
        initialZoom: widget.initialZoom,
        minZoom: 6.2,
        maxZoom: 18,
        cameraConstraint: CameraConstraint.containCenter(
          bounds: BangladeshBounds.flutterMapBounds,
        ),
        onTap: (tapPosition, point) {
          if (_showCurrentUserPopup) {
            setState(() {
              _showCurrentUserPopup = false;
            });
          }
          if (widget.onTap != null) {
            widget.onTap!(point);
          }
        },
      ),
      children: [
        // OpenStreetMap Tile Layer
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.pasheAchiAppProject',
          maxZoom: 19,
        ),
        
        // Danger Alert Markers with clustering
        if (widget.alerts != null && widget.alerts!.isNotEmpty)
          MarkerClusterLayerWidget(
            options: MarkerClusterLayerOptions(
              maxClusterRadius: 45,
              size: const Size(44, 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(56),
              maxZoom: 17,
              markers: widget.alerts!.map((alert) {
                return Marker(
                  point: LatLng(
                    alert.location.latitude,
                    alert.location.longitude,
                  ),
                  width: 60,
                  height: 60,
                  child: GestureDetector(
                    onTap: () {
                      if (_showCurrentUserPopup) {
                        setState(() {
                          _showCurrentUserPopup = false;
                        });
                      }
                      _showAlertDetails(context, alert);
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: _getSeverityColor(alert.severity),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 5,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(
                        _getAlertTypeIcon(alert.alertType),
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                );
              }).toList(),
              builder: (context, markers) {
                return Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.red.withValues(alpha: 0.9),
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Center(
                    child: Text(
                      markers.length.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        
        // User Location Marker (if enabled)
        if (widget.showUserLocation && widget.initialCenter != null)
          MarkerLayer(
            markers: [
              Marker(
                point: widget.initialCenter!,
                width: 220,
                height: 170,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutBack,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          final slideAnimation = Tween<Offset>(
                            begin: const Offset(0, 0.12),
                            end: Offset.zero,
                          ).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutCubic,
                            ),
                          );
                          final scaleAnimation = Tween<double>(
                            begin: 0.92,
                            end: 1.0,
                          ).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutBack,
                            ),
                          );

                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: slideAnimation,
                              child: ScaleTransition(
                                scale: scaleAnimation,
                                child: child,
                              ),
                            ),
                          );
                        },
                        child: _showCurrentUserPopup
                            ? Padding(
                                key: const ValueKey('user_popup_visible'),
                                padding: const EdgeInsets.only(bottom: 6),
                                child: _buildAttachedUserPopup(),
                              )
                            : const SizedBox(
                                key: ValueKey('user_popup_hidden'),
                              ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _showCurrentUserPopup = !_showCurrentUserPopup;
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: 30,
                            backgroundColor: Colors.blue,
                            backgroundImage: (_currentUserPhotoUrl != null &&
                                    _currentUserPhotoUrl!.isNotEmpty)
                                ? NetworkImage(_currentUserPhotoUrl!)
                                : null,
                            child: (_currentUserPhotoUrl == null ||
                                    _currentUserPhotoUrl!.isEmpty)
                                ? const Icon(Icons.person,
                                    color: Colors.white, size: 26)
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildAttachedUserPopup() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 200),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _currentUserName.isNotEmpty ? _currentUserName : 'You',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (_currentUserEmail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    _currentUserEmail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
                if (_currentUserPhone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    _currentUserPhone,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
                if (_currentUserAltPhone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Alt: $_currentUserAltPhone',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
                if (_currentUserAgeRange.isNotEmpty || _currentUserGender.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (_currentUserAgeRange.isNotEmpty) _currentUserAgeRange,
                      if (_currentUserGender.isNotEmpty) _currentUserGender,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
                if (_currentUserBloodGroup.isNotEmpty || _currentUserCityArea.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (_currentUserBloodGroup.isNotEmpty) 'BG: $_currentUserBloodGroup',
                      if (_currentUserCityArea.isNotEmpty) _currentUserCityArea,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
                if (_currentUserOccupationType.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    _currentUserWorkplace.isNotEmpty
                        ? '$_currentUserOccupationType @ $_currentUserWorkplace'
                        : _currentUserOccupationType,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
                if (_currentUserEmergencyNote.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    _currentUserEmergencyNote,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          Container(
            width: 10,
            height: 10,
            transform: Matrix4.rotationZ(0.785398), // 45 degrees
            decoration: const BoxDecoration(
              color: AppColors.surfaceCard,
            ),
          ),
        ],
      ),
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
            // Header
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
            const SizedBox(height: 16),
            
            // Description
            Text(
              alert.description,
              style: const TextStyle(
                fontSize: 16,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            
            // Location and Time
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
                  const Icon(Icons.person, size: 16, color: Colors.white60),
                  const SizedBox(width: 4),
                  Text(
                    'Reported by: ${alert.userName}',
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.white60,
                    ),
                  ),
                ],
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
                      label: Text(context.tr('Chat with victim')),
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
        return Colors.blue;
      case 2:
        return Colors.green;
      case 3:
        return Colors.orange;
      case 4:
        return Colors.deepOrange;
      case 5:
        return Colors.red;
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
    DateTime dateTime = timestamp.toDate();
    DateTime now = DateTime.now();
    Duration difference = now.difference(dateTime);
    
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