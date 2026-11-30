import '../l10n/l10n.dart';

const int alertTitleMaxLength = 120;
const int alertDescriptionMaxLength = 1000;

String? validateLoginEmail(String? value) {
  if (value == null || value.trim().isEmpty) {
    return L10n.t('Email is required');
  }
  final emailRegex = RegExp(r'^[\w\.-]+@([\w-]+\.)+[\w-]{2,}$');
  if (!emailRegex.hasMatch(value.trim())) {
    return L10n.t('Enter a valid email');
  }
  return null;
}

String? validateLoginPassword(String? value) {
  if (value == null || value.isEmpty) {
    return L10n.t('Password is required');
  }
  if (value.length < 6) {
    return L10n.t('Password must be at least 6 characters');
  }
  return null;
}

String? validateAlertTitle(String? value) {
  if (value == null || value.trim().isEmpty) {
    return L10n.t('Please enter a title');
  }
  if (value.trim().length > alertTitleMaxLength) {
    return L10n.t('Title is too long');
  }
  return null;
}

String? validateAlertDescription(String? value) {
  if (value == null || value.trim().isEmpty) {
    return L10n.t('Please enter a description');
  }
  if (value.trim().length > alertDescriptionMaxLength) {
    return L10n.t('Description is too long');
  }
  return null;
}

String? validateAlertLocation(String? value) {
  if (value == null || value.trim().isEmpty) {
    return L10n.t('Please enter a location');
  }
  return null;
}
