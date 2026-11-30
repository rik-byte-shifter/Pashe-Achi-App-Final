import '../core/models/geo_types.dart';

/// Community report (issues) — separate from danger alerts.
class ReportModel {
  final String id;
  final String userId;
  final String userName;
  final String title;
  final String description;
  final Timestamp timestamp;
  /// pending | in_progress | resolved
  final String status;
  final String? category;
  final String? locationName;
  final bool isDemo;

  const ReportModel({
    required this.id,
    required this.userId,
    required this.userName,
    required this.title,
    required this.description,
    required this.timestamp,
    required this.status,
    this.category,
    this.locationName,
    this.isDemo = false,
  });

  factory ReportModel.fromMap(String id, Map<String, dynamic> data) {
    final rawTs = data['timestamp'] ?? data['created_at'];
    final Timestamp ts = rawTs is Timestamp
        ? rawTs
        : rawTs is String
            ? Timestamp.fromDate(DateTime.tryParse(rawTs) ?? DateTime.now())
            : Timestamp.now();
    return ReportModel(
      id: id,
      userId: (data['userId'] ?? data['user_id'] ?? '').toString(),
      userName: (data['userName'] ?? data['user_name'] ?? 'Anonymous').toString(),
      title: (data['title'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      timestamp: ts,
      status: (data['status'] ?? 'pending').toString(),
      category: data['category'] as String?,
      locationName: (data['locationName'] ?? data['location_name']) as String?,
      isDemo: data['isDemo'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'title': title,
      'description': description,
      'timestamp': timestamp,
      'status': status,
      if (category != null) 'category': category,
      if (locationName != null) 'locationName': locationName,
      if (isDemo) 'isDemo': true,
    };
  }

  bool get isResolved => status == 'resolved';
}
