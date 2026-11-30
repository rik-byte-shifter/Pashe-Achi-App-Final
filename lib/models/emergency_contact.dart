import '../core/models/geo_types.dart';

class EmergencyContact {
  final String id;
  final String userId;
  final String name;
  final String phoneNumber;
  final String relationshipTag;
  final Timestamp createdAt;
  final bool isPrimary;
  final int sortOrder;

  EmergencyContact({
    required this.id,
    required this.userId,
    required this.name,
    required this.phoneNumber,
    this.relationshipTag = 'friend',
    required this.createdAt,
    this.isPrimary = false,
    this.sortOrder = 0,
  });

  factory EmergencyContact.fromMap(String id, Map<String, dynamic> data) {
    final rawAt = data['createdAt'] ?? data['created_at'];
    final ts = rawAt is Timestamp
        ? rawAt
        : rawAt is String
            ? Timestamp.fromDate(DateTime.tryParse(rawAt) ?? DateTime.now())
            : Timestamp.now();
    return EmergencyContact(
      id: id,
      userId: (data['userId'] ?? data['user_id'] ?? '') as String,
      name: (data['name'] ?? data['contact_name'] ?? '') as String,
      phoneNumber: (data['phoneNumber'] ?? data['phone_number'] ?? '') as String,
      relationshipTag: (data['relationshipTag'] ?? data['relationship'] ?? 'friend') as String,
      createdAt: ts,
      isPrimary: (data['isPrimary'] as bool?) ?? (data['priority'] == 1),
      sortOrder: (data['sortOrder'] as num?)?.toInt() ?? (data['priority'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'name': name,
      'phoneNumber': phoneNumber,
      'relationshipTag': relationshipTag,
      'createdAt': createdAt,
      'isPrimary': isPrimary,
      'sortOrder': sortOrder,
    };
  }
}
