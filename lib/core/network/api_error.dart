import 'package:dio/dio.dart';

enum ApiErrorKind {
  offline,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  validation,
  rateLimited,
  server,
  unknown,
}

class ApiException implements Exception {
  const ApiException({
    required this.kind,
    required this.message,
    this.statusCode,
    this.details,
  });

  final ApiErrorKind kind;
  final String message;
  final int? statusCode;
  final Object? details;

  bool get isNetworkError =>
      kind == ApiErrorKind.offline || kind == ApiErrorKind.timeout;

  bool get isUnauthorized => kind == ApiErrorKind.unauthorized;

  factory ApiException.offline() => const ApiException(
        kind: ApiErrorKind.offline,
        message: 'No internet connection. Action saved locally where supported.',
      );

  factory ApiException.fromDio(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const ApiException(
          kind: ApiErrorKind.timeout,
          message: 'Request timed out. Please try again.',
        );
      case DioExceptionType.connectionError:
        return ApiException.offline();
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        final data = error.response?.data;
        final detail = data is Map<String, dynamic>
            ? (data['detail']?.toString() ?? data['message']?.toString())
            : null;
        return ApiException(
          kind: _kindFromStatus(status),
          message: detail ?? 'Request failed (${status ?? 'unknown'})',
          statusCode: status,
          details: data,
        );
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return ApiException(
          kind: ApiErrorKind.unknown,
          message: error.message ?? 'Unexpected network error',
        );
    }
  }

  static ApiErrorKind _kindFromStatus(int? status) {
    switch (status) {
      case 401:
        return ApiErrorKind.unauthorized;
      case 403:
        return ApiErrorKind.forbidden;
      case 404:
        return ApiErrorKind.notFound;
      case 409:
        return ApiErrorKind.conflict;
      case 422:
      case 400:
        return ApiErrorKind.validation;
      case 429:
        return ApiErrorKind.rateLimited;
      default:
        if (status != null && status >= 500) return ApiErrorKind.server;
        return ApiErrorKind.unknown;
    }
  }

  @override
  String toString() => 'ApiException($kind, status=$statusCode): $message';
}
