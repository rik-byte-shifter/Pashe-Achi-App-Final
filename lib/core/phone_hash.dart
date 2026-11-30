import 'dart:convert';

import 'package:crypto/crypto.dart';

/// SHA-256 of the digits in [phone]. Empty input returns an empty string.
/// Used so public profiles can be matched without a second copy of the raw number
/// being required by Cloud Functions. Existing `phoneNumber` fields are left in place.
String phoneHash(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  return sha256.convert(utf8.encode(digits)).toString();
}
