import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/auth/token_storage.dart';
import 'package:pashe_achi_app_project/core/network/api_client.dart';
import 'package:pashe_achi_app_project/core/network/connectivity_service.dart';
import 'package:pashe_achi_app_project/core/storage/app_database.dart';
import 'package:pashe_achi_app_project/data/datasources/sos_local_data_source.dart';
import 'package:pashe_achi_app_project/data/datasources/sos_remote_data_source.dart';
import 'package:pashe_achi_app_project/data/repositories/fastapi_sos_repository.dart';

class _ToggleConnectivity implements ConnectivityService {
  _ToggleConnectivity({required this.online});
  bool online;

  @override
  Future<bool> get isOnline async => online;

  @override
  Stream<bool> get onOnlineChanged => const Stream.empty();
}

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  test('FastApiSosRepository queues offline SOS in Drift and flushes idempotently when online', () async {
    final connectivity = _ToggleConnectivity(online: false);
    final uploadedIds = <String>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) async {
      final body = options.data as Map<String, dynamic>;
      uploadedIds.add(body['id'] as String);
      return ResponseBody.fromString(
        jsonEncode({'id': body['id'], 'status': 'notification_pending'}),
        201,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final local = SosLocalDataSource(db);
    final repo = FastApiSosRepository(
      remote: SosRemoteDataSource(
        ApiClient(
          tokenStorage: InMemoryTokenStorage(),
          connectivity: connectivity,
          dio: dio,
        ),
      ),
      local: local,
    );

    const sosUuid = '11111111-2222-3333-4444-555555555555';
    final offlineResult = await repo.triggerSos(
      clientEventId: sosUuid,
      eventType: 'stealth',
      lat: 23.8103,
      lng: 90.4125,
      isStealth: true,
    );

    expect(offlineResult['status'], 'locally_queued');
    expect(offlineResult['queued'], isTrue);
    expect((await local.pendingQueue()).length, 1);

    // Network comes back online -> flush uploads with exact same UUID
    connectivity.online = true;
    await repo.flushOfflineQueue();

    expect(uploadedIds, [sosUuid]);
    expect(await local.pendingQueue(), isEmpty);

    await db.close();
  });
}
