import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import 'network/api_error.dart';

/// Map FastAPI / network / Google Sign-In exceptions to clear, user-safe messages.
String localizedAuthError(Object error) {
  if (error is ApiException) {
    switch (error.kind) {
      case ApiErrorKind.unauthorized:
        return error.message.isNotEmpty && !error.message.startsWith('Request failed')
            ? error.message
            : L10n.t('Sign-in failed. Check your details and try again.');
      case ApiErrorKind.serverUnreachable:
        return L10n.t('Cannot reach the Pashe Achi server. Tap the server status above to retry or change it.');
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
        return error.message.isNotEmpty ? error.message : L10n.t('This account has been disabled.');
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
    if (msg.contains('sign_in_canceled') || msg.contains('popup_closed')) {
      return L10n.t('Google sign-in was cancelled.');
    }
    return 'Google Sign-In failed ($msg)';
  }
  final text = error.toString();
  if (text.contains('popup_closed') || text.contains('popup_blocked')) {
    return L10n.t('Google sign-in popup was closed or blocked. Allow pop-ups and try again.');
  }
  if (text.contains('ID token')) {
    return L10n.t('Google did not return an ID token. Use email sign-in or check the Google client ID.');
  }
  return L10n.t('Something went wrong. Please try again.');
}
