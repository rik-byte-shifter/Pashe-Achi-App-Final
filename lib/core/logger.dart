import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

/// Debug-only logger. Release builds stay quiet.
void appLog(Object? message, [Object? error, StackTrace? stackTrace]) {
  if (!kDebugMode) return;
  _logger.d(message, error: error, stackTrace: stackTrace);
}

final Logger _logger = Logger(
  printer: PrettyPrinter(methodCount: 0, errorMethodCount: 5, colors: false),
  level: kDebugMode ? Level.debug : Level.off,
);
