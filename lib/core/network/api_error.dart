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
  serverUnreachable,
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
      kind == ApiErrorKind.offline ||
      kind == ApiErrorKind.timeout ||
      kind == ApiErrorKind.serverUnreachable;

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
        return ApiException.serverUnreachable();
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        final data = error.response?.data;
        if (status != null && _gatewayStatuses.contains(status)) {
          return ApiException.serverUnreachable(statusCode: status);
        }
        final detail = data is Map ? _readableDetail(data['detail'] ?? data['message']) : null;
        return ApiException(
          kind: _kindFromStatus(status),
          message: detail ?? 'Request failed (${status ?? 'unknown'})',
          statusCode: status,
          details: data,
        );
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        if (error.error != null && error.response == null) {
          return ApiException.serverUnreachable();
        }
        return ApiException(
          kind: ApiErrorKind.unknown,
          message: error.message ?? 'Unexpected network error',
        );
    }
  }

  /// Statuses returned by tunnels/proxies when the backend itself is down.
  static const _gatewayStatuses = {502, 503, 504, 521, 522, 523, 524, 530};

  factory ApiException.serverUnreachable({int? statusCode}) => ApiException(
        kind: ApiErrorKind.serverUnreachable,
        message: 'Cannot reach the Pashe Achi server. Check the server address and try again.',
        statusCode: statusCode,
      );

  static String? _readableDetail(Object? detail) {
    if (detail == null) return null;
    if (detail is String) return detail;
    if (detail is List) {
      final parts = <String>[];
      for (final item in detail) {
        if (item is Map) {
          final loc = item['loc'];
          final field = loc is List && loc.isNotEmpty ? loc.last.toString() : '';
          var msg = item['msg']?.toString() ?? '';
          msg = msg.replaceFirst('Value error, ', '');
          if (field == 'email' && msg.contains('email')) {
            parts.add('Enter a valid email address');
          } else {
            parts.add(field.isEmpty || msg.toLowerCase().contains(field) ? msg : '$field: $msg');
          }
        } else {
          parts.add(item.toString());
        }
      }
      return parts.where((p) => p.isNotEmpty).join('\n');
    }
    if (detail is Map) return detail['message']?.toString() ?? detail.toString();
    return detail.toString();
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
