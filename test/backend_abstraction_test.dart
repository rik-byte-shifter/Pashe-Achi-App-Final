import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/core/auth/token_storage.dart';
import 'package:pashe_achi_app_project/core/network/api_client.dart';
import 'package:pashe_achi_app_project/core/network/api_config.dart';
import 'package:pashe_achi_app_project/core/network/api_error.dart';
import 'package:pashe_achi_app_project/core/network/connectivity_service.dart';
import 'package:pashe_achi_app_project/core/storage/app_database.dart';
import 'package:pashe_achi_app_project/data/datasources/auth_local_data_source.dart';
import 'package:pashe_achi_app_project/data/datasources/auth_remote_data_source.dart';
import 'package:pashe_achi_app_project/data/models/auth_user.dart';
import 'package:pashe_achi_app_project/data/repositories/fastapi_auth_repository.dart';

class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity({this.online = true});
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

ResponseBody _jsonResponse(Object data, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  test('ApiClient rejects requests immediately when offline', () async {
    final client = ApiClient(
      tokenStorage: InMemoryTokenStorage(),
      connectivity: _FakeConnectivity(online: false),
    );
    expect(
      () => client.get<Map<String, dynamic>>('/auth/me'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.offline)
            .having((e) => e.isNetworkError, 'isNetworkError', true),
      ),
    );
  });

  test('ApiClient maps HTTP error statuses to structured ApiException', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) async {
      return _jsonResponse({'detail': 'Rate limit exceeded'}, 429);
    });
    final client = ApiClient(
      tokenStorage: InMemoryTokenStorage(),
      connectivity: _FakeConnectivity(online: true),
      dio: dio,
    );

    expect(
      () => client.post<Map<String, dynamic>>(ApiConfig.authLogin, data: {}),
      throwsA(
        isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.rateLimited)
            .having((e) => e.statusCode, 'statusCode', 429)
            .having((e) => e.message, 'message', 'Rate limit exceeded'),
      ),
    );
  });

  test('FastApiAuthRepository login, Drift cache, restore, and logout', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'));
    dio.httpClientAdapter = _MockAdapter((options) async {
      if (options.path == ApiConfig.authLogin) {
        return _jsonResponse({
          'access_token': 'access-1',
          'refresh_token': 'refresh-1',
          'token_type': 'bearer',
          'expires_in': 900,
          'session_id': 'sess-1',
          'user': {
            'id': 'user-1',
            'email': 'raisa@example.com',
            'display_name': 'Raisa',
            'preferred_language': 'bn',
            'email_verified': true,
            'roles': ['user'],
          },
        }, 200);
      }
      if (options.path == ApiConfig.authMe) {
        expect(options.headers['Authorization'], 'Bearer access-1');
        return _jsonResponse({
          'id': 'user-1',
          'email': 'raisa@example.com',
          'display_name': 'Raisa',
          'preferred_language': 'bn',
          'email_verified': true,
          'roles': ['user'],
        }, 200);
      }
      if (options.path == ApiConfig.authLogout) {
        return _jsonResponse({'message': 'Logged out'}, 200);
      }
      return _jsonResponse({'detail': 'Not found'}, 404);
    });

    final tokens = InMemoryTokenStorage();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final client = ApiClient(
      tokenStorage: tokens,
      connectivity: _FakeConnectivity(online: true),
      dio: dio,
    );
    final local = AuthLocalDataSource(tokenStorage: tokens, database: db);
    final repo = FastApiAuthRepository(
      remote: AuthRemoteDataSource(client),
      local: local,
    );

    final events = <AuthUser?>[];
    final sub = repo.authStateChanges.listen(events.add);

    final loggedIn = await repo.login(
      email: 'raisa@example.com',
      password: 'StrongPassword123',
    );
    expect(loggedIn.id, 'user-1');
    expect((await tokens.read())?.accessToken, 'access-1');
    expect((await local.readCachedUser('user-1'))?.displayName, 'Raisa');

    final restored = await repo.restoreSession();
    expect(restored?.email, 'raisa@example.com');

    await repo.logout();
    expect(repo.currentUser, isNull);
    expect(await tokens.read(), isNull);
    expect(await local.readCachedUser('user-1'), isNull);

    await sub.cancel();
    repo.dispose();
    await db.close();
  });
}
