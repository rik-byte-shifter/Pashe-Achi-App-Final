import 'dart:async';

import '../core/di/backend_locator.dart';
import '../models/report_model.dart';
import 'synthetic_data_service.dart';

/// Feedback & bug-report service backed by FastAPI `/reports` (PostgreSQL `user_reports`).
class ReportService {
  static final StreamController<void> _changes = StreamController<void>.broadcast();
  final _auth = BackendLocator.instance.authRepository;
  final _client = BackendLocator.instance.apiClient;

  Future<String> createReport({
    required String title,
    required String description,
    String? category,
    String? locationName,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('User not authenticated');
    final resp = await _client.post<Map<String, dynamic>>(
      '/reports',
      data: {
        'title': title.trim(),
        'description': description.trim(),
        if (category != null && category.trim().isNotEmpty) 'category': category.trim(),
        if (locationName != null && locationName.trim().isNotEmpty)
          'location_name': locationName.trim(),
      },
    );
    if (!_changes.isClosed) _changes.add(null);
    return resp['id'].toString();
  }

  Future<List<ReportModel>> _fetchOnce() async {
    final merged = <String, ReportModel>{};
    try {
      final rows = await _client.get<List<dynamic>>('/reports');
      for (final item in rows.whereType<Map>()) {
        final data = Map<String, dynamic>.from(item);
        final id = (data['id'] ?? '').toString();
        if (id.isEmpty) continue;
        merged[id] = ReportModel.fromMap(id, data);
      }
    } catch (_) {}
    if (SyntheticDataService.allowSamples) {
      for (final s in SyntheticDataService.instance.getSyntheticReports()) {
        merged.putIfAbsent(s.id, () => s);
      }
    }
    return merged.values.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  Stream<List<ReportModel>> getReports() {
    late final StreamController<List<ReportModel>> controller;
    StreamSubscription<void>? sub;
    Future<void> emit() async {
      final list = await _fetchOnce();
      if (!controller.isClosed) controller.add(list);
    }

    controller = StreamController<List<ReportModel>>.broadcast(
      onListen: () {
        emit();
        sub = _changes.stream.listen((_) => emit());
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }
}
