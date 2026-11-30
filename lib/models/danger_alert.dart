import '../core/models/geo_types.dart';

class DangerAlert {
  final String id;
  final String userId;
  final String userName;
  final String title;
  final String description;
  final GeoPoint location;
  final String locationName;
  final Timestamp timestamp;
  final String alertType;
  final int severity; // 1-5 scale
  final bool isActive;
  final String? imageUrl;
  final String? geohash;
  /// Waterlogging only: dry | ankle | knee | waist | impassable
  final String? depth;
  /// True for local sample/demo alerts that are not live community posts.
  final bool isDemo;

  DangerAlert({
    required this.id,
    required this.userId,
    required this.userName,
    required this.title,
    required this.description,
    required this.location,
    required this.locationName,
    required this.timestamp,
    required this.alertType,
    required this.severity,
    required this.isActive,
    this.imageUrl,
    this.geohash,
    this.depth,
    this.isDemo = false,
  });

  factory DangerAlert.fromMap(String id, Map<String, dynamic> data) {
    final rawLoc = data['location'];
    final GeoPoint loc;
    if (rawLoc is GeoPoint) {
      loc = rawLoc;
    } else if (data['latitude'] is num && data['longitude'] is num) {
      loc = GeoPoint((data['latitude'] as num).toDouble(), (data['longitude'] as num).toDouble());
    } else {
      loc = const GeoPoint(0, 0);
    }
    final rawTs = data['timestamp'] ?? data['created_at'];
    final Timestamp ts = rawTs is Timestamp
        ? rawTs
        : rawTs is String
            ? Timestamp.fromDate(DateTime.tryParse(rawTs) ?? DateTime.now())
            : Timestamp.now();

    return DangerAlert(
      id: id,
      userId: (data['userId'] ?? data['reporter_id'] ?? '') as String,
      userName: (data['userName'] as String?) ?? 'Anonymous',
      title: (data['title'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      location: loc,
      locationName: (data['locationName'] ?? data['location_name'] ?? '') as String,
      timestamp: ts,
      alertType: (data['alertType'] ?? data['alert_type'] ?? 'Other') as String,
      severity: (data['severity'] as num?)?.toInt() ?? 1,
      isActive: (data['isActive'] as bool?) ?? (data['status'] != 'resolved'),
      imageUrl: data['imageUrl'] as String?,
      geohash: data['geohash'] as String?,
      depth: data['depth'] as String?,
      isDemo: data['isDemo'] == true,
    );
  }

  // Convert to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'title': title,
      'description': description,
      'location': location,
      'locationName': locationName,
      'timestamp': timestamp,
      'alertType': alertType,
      'severity': severity,
      'isActive': isActive,
      'imageUrl': imageUrl,
      if (geohash != null) 'geohash': geohash,
      if (depth != null) 'depth': depth,
      if (isDemo) 'isDemo': true,
    };
  }
}