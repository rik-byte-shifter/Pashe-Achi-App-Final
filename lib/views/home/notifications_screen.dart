import 'package:flutter/material.dart';

import '../../core/di/backend_locator.dart';
import '../../services/notification_service.dart';
import '../../services/synthetic_data_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  Future<List<Map<String, dynamic>>> _loadNotifications() async {
    try {
      final res = await BackendLocator.instance.apiClient.get<dynamic>('/notifications');
      if (res is List) {
        return res.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
      if (res is Map && res['items'] is List) {
        return (res['items'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return const <Map<String, dynamic>>[];
  }

  @override
  Widget build(BuildContext context) {
    final uid = BackendLocator.instance.authRepository.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Notifications'))),
      body: uid == null
          ? Center(child: Text(context.tr('Sign in to see notifications.')))
          : FutureBuilder<List<Map<String, dynamic>>>(
              future: _loadNotifications(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data ?? const <Map<String, dynamic>>[];
                final samples = SyntheticDataService.allowSamples && docs.isEmpty
                    ? SyntheticDataService.instance.getSyntheticNotifications()
                    : const <Map<String, dynamic>>[];
                if (docs.isEmpty && samples.isEmpty) {
                  return Center(child: Text(context.tr('No notifications yet.')));
                }
                if (docs.isEmpty) {
                  return ListView.separated(
                    itemCount: samples.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final data = samples[index];
                      final title = (data['title'] as String?) ?? 'Notification';
                      final body = (data['body'] as String?) ?? '';
                      final seen = data['seen'] == true;
                      return ListTile(
                        title: Text(
                          title,
                          style: TextStyle(fontWeight: seen ? FontWeight.normal : FontWeight.bold),
                        ),
                        subtitle: Text(body),
                        trailing: const Text(
                          'Sample',
                          style: TextStyle(fontSize: 11, color: Colors.amber),
                        ),
                        onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tr('Sample — demo data, not a live community alert'),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                }
                return ListView.separated(
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final data = docs[index];
                    final id = data['id']?.toString();
                    final seen = data['seen'] == true || data['is_read'] == true;
                    final title = (data['title'] as String?) ?? 'Notification';
                    final body = (data['body'] as String?) ?? '';
                    return ListTile(
                      title: Text(
                        title,
                        style: TextStyle(fontWeight: seen ? FontWeight.normal : FontWeight.bold),
                      ),
                      subtitle: Text(body),
                      onTap: () async {
                        if (!seen && id != null && id.isNotEmpty) {
                          try {
                            await BackendLocator.instance.apiClient.post<void>(
                              '/notifications/$id/read',
                            );
                          } catch (_) {}
                        }
                        final payload = (data['data'] as Map?)?.map(
                              (key, value) => MapEntry(key.toString(), value),
                            ) ??
                            <String, dynamic>{};
                        NotificationService.openFromData(payload);
                      },
                    );
                  },
                );
              },
            ),
    );
  }
}
