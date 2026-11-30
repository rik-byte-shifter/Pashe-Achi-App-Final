import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../models/danger_alert.dart';
import '../../services/danger_alert_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

/// Aggregate counts only — no personal data.
class ImpactScreen extends StatelessWidget {
  const ImpactScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final since = DateTime.now().subtract(const Duration(days: 7));
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(backgroundColor: AppColors.surfaceDark, title: Text(context.tr('Impact (this week)'))),
      body: StreamBuilder<List<DangerAlert>>(
        stream: DangerAlertService().getActiveAlerts(),
        builder: (context, snapshot) {
          final docs = (snapshot.data ?? const <DangerAlert>[])
              .where((a) => a.timestamp.toDate().isAfter(since))
              .take(200)
              .toList();
          final confirmed = docs.where((a) => a.severity >= 4).length;
          final water = docs.where((a) => a.alertType == 'Waterlogging').length;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _row('Alerts this week (sample ≤200)', '${docs.length}'),
              _row('Confirmed (≥2 votes)', '$confirmed'),
              _row('Waterlogging reports', '$water'),
              const SizedBox(height: 12),
              Text(context.tr('Counts are community reports only. Empty areas are "No reports yet", never safe.'),
                style: const TextStyle(color: Colors.white54),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) {
    return ListTile(
      title: Text(label, style: const TextStyle(color: Colors.white70)),
      trailing: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    );
  }
}
