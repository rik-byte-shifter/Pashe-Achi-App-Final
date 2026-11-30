import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/di/backend_locator.dart';

import '../../features/support/support_flow.dart';
import '../../services/ai/gemini_assistant.dart';
import '../../services/notification_service.dart';
import '../../services/women/privacy_channel.dart';
import '../home/nearest_help_screen.dart';
import '../home/sos_screen.dart';
import 'evidence_vault_screen.dart';
import 'fake_call.dart';
import 'live_share_screen.dart';
import 'occ_finder_screen.dart';
import 'quick_exit.dart';
import 'siren_screen.dart';
import 'statement_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  String _node = 'start';
  String _lang = 'bn';
  final _talk = TextEditingController();
  String? _talkReply;

  @override
  void initState() {
    super.initState();
    setSecureScreen(true);
  }

  Future<void> _run(SupportAction action) async {
    switch (action.kind) {
      case 'node':
        setState(() => _node = action.data['to']!);
      case 'call':
        await launchUrl(Uri.parse('tel:${action.data['number']}'));
      case 'sos':
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen()));
      case 'vault':
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => const EvidenceVaultScreen()));
      case 'report':
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => const StatementScreen()));
      case 'route_occ':
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => const OccFinderScreen()));
      case 'share':
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => const LiveShareScreen()));
      case 'places':
        if (!mounted) return;
        Navigator.push(context, MaterialPageRoute(builder: (_) => const NearestHelpScreen()));
      case 'tool':
        if (!mounted) return;
        showModalBottomSheet<void>(
          context: context,
          builder: (context) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(title: Text(context.tr('Fake call')), onTap: () { Navigator.pop(context); Navigator.push(this.context, MaterialPageRoute(builder: (_) => const FakeCallSetup())); }),
              ListTile(title: Text(context.tr('Siren')), onTap: () { Navigator.pop(context); Navigator.push(this.context, MaterialPageRoute(builder: (_) => const SirenScreen())); }),
            ]),
          ),
        );
      case 'trusted':
        await _messageTrusted();
    }
  }

  Future<void> _messageTrusted() async {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    if (uid == null) return;
    final contacts = await BackendLocator.instance.contactRepository.listContacts();
    if (contacts.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('Add an emergency contact first. Nothing is sent until you press send.'))));
      return;
    }
    final phone = (contacts.first['phone_number'] ?? contacts.first['phoneNumber'] ?? '') as String;
    final body = Uri.encodeComponent('I need you. Can you call me?');
    await launchUrl(Uri.parse('sms:$phone?body=$body'));
  }

  Future<void> _talkTo() async {
    final reply = await GeminiAssistant.instance.askSupport(_talk.text);
    if (mounted) setState(() => _talkReply = reply.text);
  }

  @override
  void dispose() {
    setSecureScreen(false);
    _talk.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final node = kSupportFlow[_node]!;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F1F7),
      appBar: AppBar(
        title: Text(node.title[_lang]!),
        leading: _node == 'start' ? null : BackButton(onPressed: () => setState(() => _node = 'start')),
        actions: [
          TextButton(onPressed: () => setState(() => _lang = _lang == 'bn' ? 'en' : 'bn'), child: Text(_lang == 'bn' ? 'EN' : 'বাং')),
          IconButton(icon: const Icon(Icons.close), onPressed: () => QuickExit.trigger(context)),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(node.body[_lang]!, style: const TextStyle(fontSize: 18, height: 1.5)),
        const SizedBox(height: 24),
        for (final action in node.actions)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: () => _run(action),
              child: Text(action.label[_lang]!),
            ),
          ),
        if (_node == 'start') ...[
          TextButton(
            onPressed: () => NotificationService.scheduleNeutralReminder(
              id: 4243,
              at: DateTime.now().add(const Duration(hours: 24)),
              title: context.tr('Checking in'),
              body: 'Would you like to talk to someone? Tap for options.',
            ),
            child: Text(_lang == 'bn' ? 'আগামীকাল মনে করিয়ে দিন' : 'Remind me tomorrow'),
          ),
          TextButton(onPressed: () => NotificationService.cancelReminder(4243), child: Text(_lang == 'bn' ? 'রিমাইন্ডার বাতিল' : 'Cancel reminder')),
          const Divider(),
          Text(_lang == 'bn' ? 'কথা বলতে চাইলে লিখুন। ইন্টারনেট না থাকলে উপরের ধাপগুলোই কাজ করে।' : 'If you want to talk, write here. Without internet, the steps above still work.'),
          TextField(controller: _talk, maxLines: 3),
          FilledButton(onPressed: _talkTo, child: Text(_lang == 'bn' ? 'কথা বলতে চাই' : 'I want to talk')),
          if (_talkReply != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_talkReply!)),
        ],
      ]),
    );
  }
}
