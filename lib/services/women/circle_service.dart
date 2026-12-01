import '../../core/di/backend_locator.dart';

class CircleMemberInfo {
  const CircleMemberInfo({
    required this.userId,
    required this.displayName,
    this.email,
    this.phoneNumber,
    this.photoUrl,
    this.isOnline = false,
    this.lastSeenAt,
    this.latitude,
    this.longitude,
  });

  final String userId;
  final String displayName;
  final String? email;
  final String? phoneNumber;
  final String? photoUrl;
  final bool isOnline;
  final String? lastSeenAt;
  final double? latitude;
  final double? longitude;

  factory CircleMemberInfo.fromJson(Map<String, dynamic> json) {
    return CircleMemberInfo(
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'Member',
      email: json['email']?.toString(),
      phoneNumber: json['phone_number']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      isOnline: json['is_online'] == true,
      lastSeenAt: json['last_seen_at']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }
}

class JoinedCircleInfo {
  const JoinedCircleInfo({
    required this.circleId,
    required this.name,
    required this.ownerId,
    required this.ownerName,
    this.ownerPhotoUrl,
    this.isOnline = false,
  });

  final String circleId;
  final String name;
  final String ownerId;
  final String ownerName;
  final String? ownerPhotoUrl;
  final bool isOnline;

  factory JoinedCircleInfo.fromJson(Map<String, dynamic> json) {
    return JoinedCircleInfo(
      circleId: json['circle_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Close Circle',
      ownerId: json['owner_id']?.toString() ?? '',
      ownerName: json['owner_name']?.toString() ?? 'User',
      ownerPhotoUrl: json['owner_photo_url']?.toString(),
      isOnline: json['is_online'] == true,
    );
  }
}

class CloseCircleOverview {
  const CloseCircleOverview({
    required this.circleId,
    required this.circleName,
    required this.myMembers,
    required this.joinedCircles,
  });

  final String circleId;
  final String circleName;
  final List<CircleMemberInfo> myMembers;
  final List<JoinedCircleInfo> joinedCircles;
}

class CircleService {
  final _client = BackendLocator.instance.apiClient;

  Future<CloseCircleOverview> getOverview() async {
    final res = await _client.get<Map<String, dynamic>>('/trusted-circles/overview');
    final myCircle = (res['my_circle'] as Map<String, dynamic>?) ?? const {};
    final myMembers = (myCircle['members'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => CircleMemberInfo.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final joined = (res['joined_circles'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => JoinedCircleInfo.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return CloseCircleOverview(
      circleId: myCircle['id']?.toString() ?? '',
      circleName: myCircle['name']?.toString() ?? 'Close Circle',
      myMembers: myMembers,
      joinedCircles: joined,
    );
  }

  Future<void> addMember(String userId) async {
    await _client.post<Map<String, dynamic>>(
      '/trusted-circles/members',
      data: {'user_id': userId},
    );
  }

  Future<void> removeMember(String userId) async {
    await _client.delete<Map<String, dynamic>>('/trusted-circles/members/$userId');
  }

  Future<String> createInvite() async => (await createInviteWithCode()).qr;

  /// QR payload plus a short code that can be typed on another device.
  Future<({String qr, String code})> createInviteWithCode() async {
    final overview = await getOverview();
    final circleId = overview.circleId;
    final invite = await _client.post<Map<String, dynamic>>(
      '/trusted-circles/$circleId/invite',
      data: {'expires_in_minutes': 10},
    );
    return (
      qr: 'pashe-circle:${invite['invite_token']}',
      code: invite['invite_code']?.toString() ?? '',
    );
  }

  Future<void> join(String raw) async {
    var token = raw.trim();
    if (token.startsWith('pashe-circle:')) token = token.substring('pashe-circle:'.length);
    if (token.length < 6) {
      throw const FormatException('Not a circle code');
    }
    await _client.post<Map<String, dynamic>>(
      '/trusted-circles/join',
      data: {'invite_token': token},
    );
  }

  Future<List<String>> members(String ownerUid) async {
    final circles = await _client.get<List<dynamic>>('/trusted-circles');
    if (circles.isEmpty) return [];
    final first = circles.first as Map<String, dynamic>;
    return List<String>.from(first['member_ids'] as List? ?? const []);
  }

  Future<void> leave(String circleId) async {
    if (circleId.isEmpty) return;
    await _client.delete<Map<String, dynamic>>('/trusted-circles/$circleId/leave');
  }
}
