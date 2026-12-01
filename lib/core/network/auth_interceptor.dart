import 'dart:async';

import 'package:dio/dio.dart';

import '../auth/token_storage.dart';
import 'api_config.dart';

typedef SessionExpiredCallback = Future<void> Function();

/// Injects Bearer access tokens and performs single-flight automatic refresh on 401.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required Dio dio,
    required TokenStorage tokenStorage,
    this.onSessionExpired,
  })  : _dio = dio,
        _tokenStorage = tokenStorage;

  final Dio _dio;
  final TokenStorage _tokenStorage;
  final SessionExpiredCallback? onSessionExpired;

  static const _retriedKey = '_auth_retried';

  bool _isPublicAuthPath(String path) {
    return path.endsWith(ApiConfig.authLogin) ||
        path.endsWith(ApiConfig.authRegister) ||
        path.endsWith(ApiConfig.authGoogle) ||
        path.endsWith(ApiConfig.authRefresh) ||
        path.endsWith(ApiConfig.authForgotPassword) ||
        path.endsWith(ApiConfig.authResetPassword) ||
        path.endsWith(ApiConfig.authVerifyEmail) ||
        path.endsWith(ApiConfig.authResendVerification);
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isPublicAuthPath(options.path)) {
      try {
        final tokens = await _tokenStorage.read();
        if (tokens != null) {
          options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
        }
      } catch (_) {
        // A storage failure must not stall the request queue; the server answers 401.
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final status = err.response?.statusCode;
    final options = err.requestOptions;
    final alreadyRetried = options.extra[_retriedKey] == true;

    if (status != 401 || alreadyRetried || _isPublicAuthPath(options.path)) {
      handler.next(err);
      return;
    }

    AuthTokens? currentTokens;
    try {
      currentTokens = await _tokenStorage.read();
    } catch (_) {}
    if (currentTokens == null) {
      handler.next(err);
      return;
    }

    try {
      final refreshDio = Dio(
        BaseOptions(
          baseUrl: _dio.options.baseUrl,
          connectTimeout: ApiConfig.connectTimeout,
          receiveTimeout: ApiConfig.receiveTimeout,
          sendTimeout: ApiConfig.sendTimeout,
          headers: const {'Content-Type': 'application/json'},
        ),
      );
      final response = await refreshDio.post<Map<String, dynamic>>(
        ApiConfig.authRefresh,
        data: {'refresh_token': currentTokens.refreshToken},
      );
      final body = response.data;
      if (body == null || body['access_token'] == null || body['refresh_token'] == null) {
        throw DioException(requestOptions: options, response: response);
      }

      final expiresIn = (body['expires_in'] as num?)?.toInt() ?? 900;
      final updated = AuthTokens(
        accessToken: body['access_token'] as String,
        refreshToken: body['refresh_token'] as String,
        sessionId: body['session_id']?.toString() ?? currentTokens.sessionId,
        expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
      );
      await _tokenStorage.write(updated);

      options.headers['Authorization'] = 'Bearer ${updated.accessToken}';
      options.extra[_retriedKey] = true;
      final retryResponse = await _dio.fetch<dynamic>(options);
      handler.resolve(retryResponse);
    } on DioException catch (refreshError) {
      final refreshStatus = refreshError.response?.statusCode;
      final refreshRejected = refreshError.requestOptions.path.endsWith(ApiConfig.authRefresh) &&
          (refreshStatus == 401 || refreshStatus == 403);
      if (refreshRejected) {
        await _tokenStorage.clear();
        if (onSessionExpired != null) {
          await onSessionExpired!();
        }
        handler.next(err);
      } else {
        handler.next(refreshError);
      }
    } catch (_) {
      handler.next(err);
    }
  }
}
