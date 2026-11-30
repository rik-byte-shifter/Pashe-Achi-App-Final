import '../../core/network/api_client.dart';
import 'repositories.dart';

class FastApiHazardRepository implements HazardRepository {
  FastApiHazardRepository(this._client);

  final ApiClient _client;

  @override
  Future<Map<String, dynamic>> fetchCurrentHazards({
    required double lat,
    required double lng,
  }) {
    return _client.get<Map<String, dynamic>>(
      '/hazards/current',
      queryParameters: {'lat': lat, 'lng': lng},
    );
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDivisionResilience() async {
    final data = await _client.get<List<dynamic>>('/resilience/divisions');
    return data.cast<Map<String, dynamic>>();
  }

  @override
  Future<Map<String, dynamic>> planSaferRoute({
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
  }) {
    return _client.post<Map<String, dynamic>>(
      '/routes/safer',
      data: {
        'from_lat': fromLat,
        'from_lng': fromLng,
        'to_lat': toLat,
        'to_lng': toLng,
      },
    );
  }
}
