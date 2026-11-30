import '../../core/di/backend_locator.dart';

class CircleService {
  final _client = BackendLocator.instance.apiClient;

  Future<String> createInvite() async {
    final circles = await _client.get<List<dynamic>>('/trusted-circles');
    late final String circleId;
    if (circles.isEmpty) {
      final created = await _client.post<Map<String, dynamic>>(
        '/trusted-circles',
        data: {'name': 'My Circle'},
      );
      circleId = created['id'].toString();
    } else {
      circleId = (circles.first as Map<String, dynamic>)['id'].toString();
    }
    final invite = await _client.post<Map<String, dynamic>>(
      '/trusted-circles/$circleId/invite',
      data: {'expires_in_minutes': 10},
    );
    return 'pashe-circle:${invite['invite_token']}';
  }

  Future<void> join(String raw) async {
    if (!raw.startsWith('pashe-circle:')) {
      throw const FormatException('Not a circle code');
    }
    final token = raw.substring('pashe-circle:'.length);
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

  Future<void> leave(String linkId) async {}
}
