import 'package:dio/dio.dart';

import '../auth/token_storage.dart';
import 'api_config.dart';
import 'api_error.dart';
import 'auth_interceptor.dart';
import 'connectivity_service.dart';

/// Central HTTP client wrapping Dio, auth refresh, timeouts, connectivity, and structured errors.
class ApiClient {
  ApiClient({
    required TokenStorage tokenStorage,
    required ConnectivityService connectivity,
    String? baseUrl,
    Dio? dio,
    SessionExpiredCallback? onSessionExpired,
  })  : _connectivity = connectivity,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? ApiConfig.baseUrl,
                connectTimeout: ApiConfig.connectTimeout,
                receiveTimeout: ApiConfig.receiveTimeout,
                sendTimeout: ApiConfig.sendTimeout,
                headers: const {'Content-Type': 'application/json'},
              ),
            ) {
    _dio.interceptors.add(
      AuthInterceptor(
        dio: _dio,
        tokenStorage: tokenStorage,
        onSessionExpired: onSessionExpired,
      ),
    );
  }

  final Dio _dio;
  final ConnectivityService _connectivity;

  Dio get raw => _dio;

  set baseUrl(String value) => _dio.options.baseUrl = value;

  Future<void> _ensureOnline() async {
    if (!await _connectivity.isOnline) {
      throw ApiException.offline();
    }
  }

  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    await _ensureOnline();
    try {
      final response = await _dio.get<T>(path, queryParameters: queryParameters);
      return response.data as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    await _ensureOnline();
    try {
      final response = await _dio.post<T>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return response.data as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> patch<T>(
    String path, {
    Object? data,
  }) async {
    await _ensureOnline();
    try {
      final response = await _dio.patch<T>(path, data: data);
      return response.data as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> delete<T>(String path) async {
    await _ensureOnline();
    try {
      final response = await _dio.delete<T>(path);
      return response.data as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
