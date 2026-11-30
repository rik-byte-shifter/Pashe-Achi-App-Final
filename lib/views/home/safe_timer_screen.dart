import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/feature_flags.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';
import '../../services/ai/ai_consent.dart';
import '../../services/safe_timer_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class SafeTimerScreen extends StatefulWidget {
  const SafeTimerScreen({super.key});

  @override
  State<SafeTimerScreen> createState() => _SafeTimerScreenState();
}

class _SafeTimerScreenState extends State<SafeTimerScreen> {
  int _minutes = 30;

  @override
  Widget build(BuildContext context) {
    final enabled = FeatureFlags.instance.safeTimer || AiConsent.instance.safeTimer;
    final active = SafeTimerService.instance.isActive;
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(backgroundColor: AppColors.surfaceDark, title: Text(context.l10n.safeTimer)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!enabled)
            Text(context.tr('Turn on Safe timer in AI & privacy settings to use this optional feature.'),
              style: TextStyle(color: Colors.orangeAccent),
            ),
          Text(
            active
                ? 'Timer ends at ${SafeTimerService.instance.deadline}'
                : 'If you do not mark yourself OK when the timer ends, the app will ask and can open SOS.',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 16),
          Text('Minutes: $_minutes', style: const TextStyle(color: Colors.white)),
          Slider(
            value: _minutes.toDouble(),
            min: 5,
            max: 180,
            divisions: 35,
            label: '$_minutes min',
            onChanged: enabled ? (value) => setState(() => _minutes = value.round()) : null,
          ),
          FilledButton(
            onPressed: !enabled
                ? null
                : () async {
                    await SafeTimerService.instance.start(Duration(minutes: _minutes));
                    if (mounted) setState(() {});
                  },
            child: Text(context.tr('Start timer')),
          ),
          TextButton(
            onPressed: () async {
              await SafeTimerService.instance.cancel(markSafe: true);
              if (mounted) setState(() {});
            },
            child: Text(context.tr('I\'m safe — cancel timer')),
          ),
        ],
      ),
    );
  }
}
