import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import '../../core/app_colors.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as fc;
import 'package:url_launcher/url_launcher.dart';
import '../../models/emergency_contact.dart';
import '../../services/emergency_contact_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key});

  @override
  State<EmergencyContactsScreen> createState() => _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  final EmergencyContactService _contactService = EmergencyContactService();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _smsTemplateController =
      TextEditingController(text: 'Emergency! Please help me. This is my current location.');
  static const List<String> _relationshipTags = [
    'mother',
    'friend',
    'spouse',
    'guardian',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _smsTemplateController.dispose();
    super.dispose();
  }

  String _normalizePhone(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final keepPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return '';
    }
    return keepPlus ? '+$digits' : digits;
  }

  Future<void> _pickFromPhoneContacts() async {
    try {
      final granted = await fc.FlutterContacts.requestPermission(readonly: true);
      if (!granted) {
        Fluttertoast.showToast(msg: context.tr('Contacts permission denied'));
        return;
      }

      final picked = await fc.FlutterContacts.openExternalPick();
      if (picked == null) {
        return;
      }

      final fullContact = await fc.FlutterContacts.getContact(
        picked.id,
        withProperties: true,
      );
      if (fullContact == null) {
        Fluttertoast.showToast(msg: context.tr('Could not read selected contact'));
        return;
      }

      _nameController.text = fullContact.displayName;
      final firstPhone = fullContact.phones.isNotEmpty ? fullContact.phones.first.number : '';
      _phoneController.text = _normalizePhone(firstPhone);
    } catch (e) {
      Fluttertoast.showToast(msg: 'Failed to pick contact: $e');
    }
  }

  Future<void> _showContactDialog({EmergencyContact? contact}) async {
    _nameController.text = contact?.name ?? '';
    _phoneController.text = contact?.phoneNumber ?? '';
    bool isPrimary = contact?.isPrimary ?? false;
    String relationshipTag = contact?.relationshipTag ?? 'friend';

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceCard,
          title: Text(
            contact == null ? 'Add Emergency Contact' : 'Edit Emergency Contact',
            style: const TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: context.tr('Name'),
                  labelStyle: TextStyle(color: Colors.white70),
                ),
              ),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: context.tr('Phone Number'),
                  labelStyle: TextStyle(color: Colors.white70),
                ),
              ),
              const SizedBox(height: 8),
              StatefulBuilder(
                builder: (context, setDialogState) {
                  return DropdownButtonFormField<String>(
                    value: relationshipTag,
                    items: _relationshipTags
                        .map((tag) => DropdownMenuItem(
                              value: tag,
                              child: Text(
                                tag[0].toUpperCase() + tag.substring(1),
                                style: const TextStyle(color: Colors.white),
                              ),
                            ))
                        .toList(),
                    decoration: InputDecoration(
                      labelText: context.tr('Relationship Tag'),
                      labelStyle: TextStyle(color: Colors.white70),
                    ),
                    dropdownColor: AppColors.surfaceCard,
                    onChanged: (value) {
                      if (value == null) return;
                      setDialogState(() => relationshipTag = value);
                    },
                  );
                },
              ),
              const SizedBox(height: 8),
              StatefulBuilder(
                builder: (context, setDialogState) {
                  return CheckboxListTile(
                    value: isPrimary,
                    onChanged: (value) {
                      setDialogState(() {
                        isPrimary = value ?? false;
                      });
                    },
                    title: Text(context.tr('Set as primary contact'),
                      style: TextStyle(color: Colors.white),
                    ),
                    checkColor: Colors.black,
                    activeColor: Colors.amber,
                    controlAffinity: ListTileControlAffinity.leading,
                  );
                },
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _pickFromPhoneContacts,
                  icon: const Icon(Icons.contacts),
                  label: Text(context.tr('Pick from phone')),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr('Cancel')),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = _nameController.text.trim();
                final phone = _normalizePhone(_phoneController.text);
                if (name.isEmpty || phone.isEmpty) {
                  Fluttertoast.showToast(msg: context.tr('Please fill name and phone'));
                  return;
                }

                try {
                  if (contact == null) {
                    await _contactService.addContact(
                      name: name,
                      phoneNumber: phone,
                      relationshipTag: relationshipTag,
                      isPrimary: isPrimary,
                    );
                  } else {
                    await _contactService.updateContact(
                      contactId: contact.id,
                      name: name,
                      phoneNumber: phone,
                      relationshipTag: relationshipTag,
                    );
                    if (isPrimary) {
                      await _contactService.setPrimaryContact(contact.id);
                    }
                  }
                  if (mounted) {
                    Navigator.pop(context);
                  }
                  Fluttertoast.showToast(
                    msg: contact == null ? 'Contact added' : 'Contact updated',
                  );
                } catch (e) {
                  Fluttertoast.showToast(msg: 'Failed to save: $e');
                }
              },
              child: Text(context.tr('Save')),
            ),
          ],
        );
      },
    );
  }

  Future<void> _sendSmsTemplate(String phoneNumber) async {
    final normalized = _normalizePhone(phoneNumber);
    if (normalized.isEmpty) {
      Fluttertoast.showToast(msg: context.tr('Invalid phone number'));
      return;
    }
    final body = _smsTemplateController.text.trim().isEmpty
        ? 'Emergency! Please help me.'
        : _smsTemplateController.text.trim();
    final uri = Uri(
      scheme: 'sms',
      path: normalized,
      queryParameters: {'body': body},
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      Fluttertoast.showToast(msg: context.tr('Cannot open SMS app'));
    }
  }

  Future<void> _showSmsTemplateDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('SMS Template')),
        content: TextField(
          controller: _smsTemplateController,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: context.tr('Write your emergency SMS text'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _callContact(String phoneNumber) async {
    final normalized = _normalizePhone(phoneNumber);
    if (normalized.isEmpty) {
      Fluttertoast.showToast(msg: context.tr('Invalid phone number'));
      return;
    }
    final uri = Uri(scheme: 'tel', path: normalized);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      Fluttertoast.showToast(msg: context.tr('Cannot open dialer'));
    }
  }

  Future<void> _deleteContact(EmergencyContact contact) async {
    try {
      await _contactService.deleteContact(contact.id);
      Fluttertoast.showToast(msg: context.tr('Deleted'));
    } catch (e) {
      Fluttertoast.showToast(msg: 'Delete failed: $e');
    }
  }

  Widget _buildQuickCall({
    required String label,
    required String number,
    required Color color,
  }) {
    return Expanded(
      child: ElevatedButton.icon(
        onPressed: () => _callContact(number),
        icon: const Icon(Icons.phone),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withValues(alpha: 0.2),
          foregroundColor: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        title: Text(context.tr('Emergency Contacts')),
        backgroundColor: AppColors.backgroundDark,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showContactDialog(),
        child: const Icon(Icons.add),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                _buildQuickCall(label: context.tr('Police'), number: '999', color: Colors.blue),
                const SizedBox(width: 8),
                _buildQuickCall(label: context.tr('Ambulance'), number: '999', color: Colors.red),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildQuickCall(label: context.tr('Fire'), number: '102', color: Colors.orange),
                const SizedBox(width: 8),
                _buildQuickCall(label: context.tr('Women Helpline'), number: '109', color: Colors.purple),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _showSmsTemplateDialog,
                    icon: const Icon(Icons.sms),
                    label: Text(context.tr('Edit SMS Template')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: StreamBuilder<List<EmergencyContact>>(
                stream: _contactService.getUserContacts(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Failed to load contacts\n${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    );
                  }
                  final contacts = snapshot.data ?? [];
                  if (contacts.isEmpty) {
                    return Center(
                      child: Text(context.tr('No custom contacts yet.\\nTap + to add one.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70),
                      ),
                    );
                  }
                  return ReorderableListView.builder(
                    itemCount: contacts.length,
                    onReorder: (oldIndex, newIndex) async {
                      final mutable = [...contacts];
                      if (newIndex > oldIndex) {
                        newIndex -= 1;
                      }
                      final item = mutable.removeAt(oldIndex);
                      mutable.insert(newIndex, item);
                      await _contactService.reorderContacts(mutable);
                    },
                    itemBuilder: (context, index) {
                      final c = contacts[index];
                      return Container(
                        key: ValueKey(c.id),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          tileColor: AppColors.surfaceCard,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          leading: CircleAvatar(
                            child: Icon(
                              c.isPrimary ? Icons.star : Icons.person,
                              color: c.isPrimary ? Colors.amber : null,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(c.name, style: const TextStyle(color: Colors.white)),
                              ),
                              if (c.isPrimary)
                                Padding(
                                  padding: EdgeInsets.only(left: 6),
                                  child: Text(context.tr('PRIMARY'),
                                    style: TextStyle(
                                      color: Colors.amber,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          isThreeLine: true,
                          subtitleTextStyle: const TextStyle(color: Colors.white70),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(c.phoneNumber),
                              const SizedBox(height: 2),
                              Text(
                                'Relationship: ${c.relationshipTag[0].toUpperCase()}${c.relationshipTag.substring(1)}',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: context.tr('Call'),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                iconSize: 20,
                                icon: const Icon(Icons.phone, color: Colors.green),
                                onPressed: () => _callContact(c.phoneNumber),
                              ),
                              IconButton(
                                tooltip: context.tr('SMS template'),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                iconSize: 20,
                                icon: const Icon(Icons.sms, color: Colors.lightBlue),
                                onPressed: () => _sendSmsTemplate(c.phoneNumber),
                              ),
                              PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                iconSize: 20,
                                icon: const Icon(Icons.more_vert, color: Colors.white70),
                                  onSelected: (value) async {
                                    if (value == 'primary') {
                                      await _contactService.setPrimaryContact(c.id);
                                      Fluttertoast.showToast(msg: context.tr('Primary contact updated'));
                                    } else if (value == 'edit') {
                                      await _showContactDialog(contact: c);
                                    } else if (value == 'delete') {
                                      await _deleteContact(c);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text(context.tr('Edit')),
                                    ),
                                    PopupMenuItem(
                                      value: 'primary',
                                      child: Text(context.tr('Set as primary')),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(context.tr('Delete')),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
