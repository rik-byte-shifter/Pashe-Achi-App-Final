import 'package:flutter/material.dart';

import '../../core/di/backend_locator.dart';
import '../../services/notification_service.dart';
import '../../services/women/circle_service.dart';
import '../../services/women/live_share_service.dart';
import '../women/calculator_disguise.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key});

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  final _share = LiveShareService();
  final _code = TextEditingController();
  String? _checkinId;
  Duration _eta = const Duration(minutes: 30);

  Future<void> _start() async {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user == null) return;
    final members = await CircleService().members(user.id);
    if (members.isNotEmpty) {
      await _share.start(members, duration: _eta + const Duration(minutes: 30));
    }
    final deadline = DateTime.now().add(_eta + const Duration(minutes: 5));
    final resp = await BackendLocator.instance.safetyRepository.startCheckin(
      dueAt: deadline,
      note: 'Check-in timer',
    );
    await NotificationService.scheduleNeutralReminder(
      id: 4242,
      at: DateTime.now().add(_eta),
      title: context.tr('Reminder'),
      body: 'Tap to confirm you are okay',
    );
    if (mounted) setState(() => _checkinId = resp['id']?.toString());
  }

  Future<void> _end({required bool duress}) async {
    final id = _checkinId;
    if (id == null) return;
    if (duress) {
      try {
        await BackendLocator.instance.apiClient.post<void>(
          '/safety/checkins/$id/duress',
        );
      } catch (_) {}
      if (mounted) await QuickExit.trigger(context);
      return;
    }
    await BackendLocator.instance.safetyRepository.completeCheckin(id);
    await _share.stop();
    await NotificationService.cancelReminder(4242);
    if (mounted) setState(() => _checkinId = null);
  }

  Future<void> _submitCode() async {
    final mode = await PinStore.check(_code.text.trim());
    if (mode == 'duress') {
      await _end(duress: true);
      return;
    }
    await _end(duress: false);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Check-in'),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(context.tr('If you do not confirm, a scheduled job tells your circle. That job can be delayed by many minutes. It is a safety net, not a guarantee. The phone does not need to stay on for that message.'),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final item in [(const Duration(minutes: 15), '15 min'), (const Duration(minutes: 30), '30 min'), (const Duration(hours: 1), '1 hour')])
            ChoiceChip(label: Text(item.$2), selected: _eta == item.$1, onSelected: (_) => setState(() => _eta = item.$1)),
        ]),
        const SizedBox(height: 12),
        if (_checkinId == null)
          FilledButton(onPressed: _start, child: Text(context.tr('Start check-in')))
        else ...[
          FilledButton(onPressed: () => _end(duress: false), child: Text(context.tr('I\'m safe'))),
          TextField(controller: _code, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: context.tr('Code'))),
          TextButton(onPressed: _submitCode, child: Text(context.tr('End with code'))),
        ],
      ]),
    );
  }
}
