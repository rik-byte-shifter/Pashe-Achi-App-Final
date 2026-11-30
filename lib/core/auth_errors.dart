import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import 'network/api_error.dart';

/// Map FastAPI / network / Google Sign-In exceptions to clear, user-safe messages.
String localizedAuthError(Object error) {
  if (error is ApiException) {
    switch (error.kind) {
      case ApiErrorKind.unauthorized:
        return L10n.t('Sign-in failed. Check your details and try again.');
      case ApiErrorKind.validation:
        return error.message.isNotEmpty
            ? error.message
            : L10n.t('Sign-in failed. Check your details and try again.');
      case ApiErrorKind.conflict:
        return L10n.t('That email is already registered.');
      case ApiErrorKind.offline:
      case ApiErrorKind.timeout:
        return L10n.t('Network error. Check your connection and try again.');
      case ApiErrorKind.rateLimited:
        return L10n.t('Too many attempts. Please wait and try again.');
      case ApiErrorKind.forbidden:
        return L10n.t('This account has been disabled.');
      default:
        return error.message.isNotEmpty
            ? error.message
            : L10n.t('Sign-in failed. Check your details and try again.');
    }
  }
  if (error is PlatformException) {
    final msg = '${error.code} ${error.message ?? ''}'.trim();
    if (msg.contains('ApiException: 10') || msg.contains('DEVELOPER_ERROR')) {
      return 'Google Sign-In config mismatch (ApiException: 10): Web Client ID must match the Google Cloud project owning com.example.pashe_achi_app_project + SHA-1.';
    }
    if (msg.contains('network_error') || msg.contains('ApiException: 7')) {
      return L10n.t('Network error. Check your connection and try again.');
    }
    return 'Google Sign-In failed ($msg)';
  }
  return L10n.t('Something went wrong. Please try again.');
}
