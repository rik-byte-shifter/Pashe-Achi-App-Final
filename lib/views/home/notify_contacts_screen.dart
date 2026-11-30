import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/di/backend_locator.dart';

import '../../models/emergency_contact.dart';
import '../../services/emergency_contact_service.dart';
import '../../services/sos_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

/// One-tap SMS and call sheet. Nothing is sent until the user confirms in the
/// system SMS or dialer app.
class NotifyContactsScreen extends StatelessWidget {
  final double latitude;
  final double longitude;
  final String? shareToken;

  const NotifyContactsScreen({
    super.key,
    required this.latitude,
    required this.longitude,
    this.shareToken,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Notify emergency contacts'))),
      body: NotifyContactsBody(latitude: latitude, longitude: longitude, shareToken: shareToken),
    );
  }
}

Future<void> showNotifyContactsSheet(
  BuildContext context, {
  required double latitude,
  required double longitude,
  String? shareToken,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: NotifyContactsBody(latitude: latitude, longitude: longitude, shareToken: shareToken),
        ),
      );
    },
  );
}

class NotifyContactsBody extends StatelessWidget {
  final double latitude;
  final double longitude;
  final String? shareToken;

  const NotifyContactsBody({
    super.key,
    required this.latitude,
    required this.longitude,
    this.shareToken,
  });

  @override
  Widget build(BuildContext context) {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    if (uid == null) {
      return Center(child: Text(context.tr('Sign in to notify your contacts.')));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(context.tr('Notify your emergency contacts'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(context.tr('SMS and calls open in your phone app. This screen does not send them by itself.'),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: StreamBuilder<List<EmergencyContact>>(
            stream: EmergencyContactService().getUserContacts(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text(context.tr('Could not load contacts.')));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final contacts = [...snapshot.data!]
                ..sort((a, b) {
                  if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
                  return a.sortOrder.compareTo(b.sortOrder);
                });
              if (contacts.isEmpty) {
                return Center(child: Text(context.tr('No emergency contacts saved yet.')));
              }
              return ListView.builder(
                itemCount: contacts.length,
                itemBuilder: (context, index) {
                  final contact = contacts[index];
                  return ListTile(
                    title: Text(contact.name),
                    subtitle: Text(
                      contact.isPrimary ? 'Primary · ${contact.phoneNumber}' : contact.phoneNumber,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: context.tr('SMS'),
                          onPressed: () => _sms(contact.phoneNumber),
                          icon: const Icon(Icons.sms),
                        ),
                        IconButton(
                          tooltip: context.tr('Call'),
                          onPressed: () => _call(contact.phoneNumber),
                          icon: const Icon(Icons.call),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Future<String> _message() async {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    var template = 'Emergency! Please help me. This is my current location.';
    if (uid != null) {
      try {
        final data = await BackendLocator.instance.apiClient.get<Map<String, dynamic>>('/users/me');
        final prefs = (data['preferences'] as Map<String, dynamic>?) ?? {};
        final saved = (prefs['sosSmsTemplate'] as String?)?.trim();
        if (saved != null && saved.isNotEmpty) template = saved;
      } catch (_) {}
    }
    final maps = 'https://www.google.com/maps?q=$latitude,$longitude';
    final share = shareToken == null ? '' : '\nLive: ${SosService.shareUrl(shareToken!)}';
    return '$template\n$maps$share\nCall 999 for emergency services.';
  }

  Future<void> _sms(String phone) async {
    final body = await _message();
    final uri = Uri(scheme: 'sms', path: phone.trim(), queryParameters: {'body': body});
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      Fluttertoast.showToast(msg: L10n.t('Cannot open the SMS app'));
    }
  }

  Future<void> _call(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone.trim());
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      Fluttertoast.showToast(msg: L10n.t('Cannot open the dialer'));
    }
  }
}
