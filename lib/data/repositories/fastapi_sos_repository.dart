import '../../core/network/api_error.dart';
import '../datasources/sos_local_data_source.dart';
import '../datasources/sos_remote_data_source.dart';
import 'repositories.dart';

class FastApiSosRepository implements SosRepository {
  FastApiSosRepository({
    required SosRemoteDataSource remote,
    required SosLocalDataSource local,
  })  : _remote = remote,
        _local = local;

  final SosRemoteDataSource _remote;
  final SosLocalDataSource _local;

  @override
  Future<Map<String, dynamic>> triggerSos({
    required String clientEventId,
    required String eventType,
    double? lat,
    double? lng,
    double? accuracyM,
    bool isStealth = false,
    bool isAutomatic = false,
    String? description,
  }) async {
    final payload = <String, dynamic>{
      'id': clientEventId,
      'event_type': eventType,
      if (lat != null && lng != null) 'latitude': lat,
      if (lat != null && lng != null) 'longitude': lng,
      if (accuracyM != null) 'accuracy_meters': accuracyM,
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'is_stealth': isStealth,
      'is_automatic': isAutomatic,
      if (description != null) 'description': description,
    };

    try {
      final result = await _remote.createSos(payload);
      await _local.removeQueued(clientEventId);
      return result;
    } on ApiException catch (e) {
      if (e.isNetworkError) {
        await _local.enqueue(payload);
        return {
          'id': clientEventId,
          'status': 'locally_queued',
          'queued': true,
        };
      }
      rethrow;
    }
  }

  @override
  Future<void> flushOfflineQueue() async {
    final queued = await _local.pendingQueue();
    for (final item in queued) {
      try {
        await _remote.createSos(item);
        await _local.removeQueued(item['id'] as String);
      } on ApiException catch (e) {
        if (e.isNetworkError) break;
        // Drop unrecoverable 4xx client errors so they don't block the queue.
        if (e.statusCode != null && e.statusCode! >= 400 && e.statusCode! < 500) {
          await _local.removeQueued(item['id'] as String);
        }
      }
    }
  }

  @override
  Future<void> resolveSos(String sosId) async {
    await _remote.resolveSos(sosId);
  }
}
