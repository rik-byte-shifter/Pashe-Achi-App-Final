import '../../core/network/api_client.dart';

class SosRemoteDataSource {
  SosRemoteDataSource(this._client);

  final ApiClient _client;

  Future<Map<String, dynamic>> createSos(Map<String, dynamic> payload) {
    return _client.post<Map<String, dynamic>>('/sos', data: payload);
  }

  Future<Map<String, dynamic>> getSos(String sosId) {
    return _client.get<Map<String, dynamic>>('/sos/$sosId');
  }

  Future<Map<String, dynamic>> pushLocation(
    String sosId,
    Map<String, dynamic> payload,
  ) {
    return _client.post<Map<String, dynamic>>('/sos/$sosId/locations', data: payload);
  }

  Future<Map<String, dynamic>> acknowledgeSos(String sosId, {String? note}) {
    return _client.post<Map<String, dynamic>>(
      '/sos/$sosId/acknowledge',
      data: {if (note != null) 'note': note},
    );
  }

  Future<Map<String, dynamic>> resolveSos(String sosId) {
    return _client.patch<Map<String, dynamic>>('/sos/$sosId/resolve');
  }

  Future<Map<String, dynamic>> createShare(String sosId, {int expiresInMinutes = 120}) {
    return _client.post<Map<String, dynamic>>(
      '/sos/$sosId/share',
      data: {'expires_in_minutes': expiresInMinutes},
    );
  }

  Future<void> revokeShares(String sosId) async {
    await _client.delete<Map<String, dynamic>>('/sos/$sosId/share');
  }
}
