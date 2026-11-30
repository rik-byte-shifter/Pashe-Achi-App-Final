import 'dart:async';

import '../core/di/backend_locator.dart';
import '../models/emergency_contact.dart';

class EmergencyContactService {
  final _repo = BackendLocator.instance.contactRepository;
  final _auth = BackendLocator.instance.authRepository;

  List<EmergencyContact> _dedupe(List<EmergencyContact> list) {
    final seen = <String>{};
    final out = <EmergencyContact>[];
    for (final c in list) {
      final digits = c.phoneNumber.replaceAll(RegExp(r'\D'), '');
      final key = digits.isNotEmpty ? digits : '${c.name.toLowerCase()}_${c.id}';
      if (seen.add(key)) out.add(c);
    }
    return out;
  }

  Stream<List<EmergencyContact>> getUserContacts() async* {
    if (_auth.currentUser == null) {
      yield [];
      return;
    }
    try {
      final rows = await _repo.listContacts();
      yield _dedupe(rows.map((r) => EmergencyContact.fromMap(r['id'].toString(), r)).toList());
    } catch (_) {
      yield [];
    }
  }

  Future<void> addContact({
    required String name,
    required String phoneNumber,
    required String relationshipTag,
    bool isPrimary = false,
  }) async {
    if (_auth.currentUser == null) {
      throw Exception('User not authenticated');
    }
    await _repo.addContact({
      'contact_name': name.trim(),
      'phone_number': phoneNumber.trim(),
      'relationship': relationshipTag.trim(),
      'priority': isPrimary ? 1 : 2,
    });
  }

  Future<void> deleteContact(String contactId) => _repo.deleteContact(contactId);

  Future<void> updateContact({
    required String contactId,
    required String name,
    required String phoneNumber,
    required String relationshipTag,
  }) async {
    await BackendLocator.instance.apiClient.patch<Map<String, dynamic>>(
      '/contacts/$contactId',
      data: {
        'contact_name': name.trim(),
        'phone_number': phoneNumber.trim(),
        'relationship': relationshipTag.trim(),
      },
    );
  }

  Future<void> setPrimaryContact(String contactId) async {
    await BackendLocator.instance.apiClient.patch<Map<String, dynamic>>(
      '/contacts/$contactId',
      data: {'priority': 1},
    );
  }

  Future<void> reorderContacts(List<EmergencyContact> contacts) async {
    for (var i = 0; i < contacts.length; i++) {
      await BackendLocator.instance.apiClient.patch<Map<String, dynamic>>(
        '/contacts/${contacts[i].id}',
        data: {'priority': i + 1},
      );
    }
  }

  Future<List<EmergencyContact>> getUserContactsList() async {
    if (_auth.currentUser == null) return [];
    try {
      final rows = await _repo.listContacts();
      return rows.map((r) => EmergencyContact.fromMap(r['id'].toString(), r)).toList();
    } catch (_) {
      return [];
    }
  }
}
