import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/di/backend_locator.dart';

import '../../services/synthetic_data_service.dart';
import '../../services/women/circle_service.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class CircleScreen extends StatefulWidget {
  const CircleScreen({super.key});

  @override
  State<CircleScreen> createState() => _CircleScreenState();
}

class _CircleScreenState extends State<CircleScreen> {
  final _service = CircleService();
  String? _code;
  List<String> _members = [];

  Future<void> _invite() async {
    final code = await _service.createInvite();
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    if (uid != null) _members = await _service.members(uid);
    if (mounted) setState(() => _code = code);
  }

  Future<void> _refresh() async {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    if (uid == null) return;
    _members = await _service.members(uid);
    if (_members.isEmpty && SyntheticDataService.allowSamples) {
      _members = SyntheticDataService.instance.getSyntheticCircleMembers();
    }
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Trusted circle'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(context.tr('People join by scanning a code. Phone numbers are not shared. The code expires in 10 minutes.')),
          const SizedBox(height: 12),
          FilledButton(onPressed: _invite, child: Text(context.tr('Show invite code'))),
          if (_code != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: QrImageView(data: _code!, size: 220, backgroundColor: Colors.white),
            ),
          OutlinedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _ScanScreen())),
            child: Text(context.tr('Scan someone\'s code')),
          ),
          const SizedBox(height: 12),
          Text('People who can see your exact location: ${_members.length}'),
          for (final member in _members)
            ListTile(
              title: Text(member),
              subtitle: member.contains('[Sample]')
                  ? Text(
                      context.tr('Sample — demo data, not a live community alert'),
                      style: const TextStyle(fontSize: 12, color: Colors.amber),
                    )
                  : null,
            ),
          Text(context.tr('Contacts who do not have the app can still be reached from SOS after you confirm an SMS.')),
        ],
      ),
    );
  }
}

class _ScanScreen extends StatefulWidget {
  const _ScanScreen();

  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Scan invite'),
      body: MobileScanner(
        onDetect: (capture) async {
          if (_done) return;
          final raw = capture.barcodes.isEmpty ? '' : (capture.barcodes.first.rawValue ?? '');
          if (!raw.startsWith('pashe-circle:')) return;
          _done = true;
          try {
            await CircleService().join(raw);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('You joined their circle.'))));
              Navigator.pop(context);
            }
          } catch (error) {
            _done = false;
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
            }
          }
        },
      ),
    );
  }
}
