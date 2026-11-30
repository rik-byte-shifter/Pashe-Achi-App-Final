import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/storage/app_database.dart';

class SosLocalDataSource {
  SosLocalDataSource(this._db);

  final AppDatabase _db;

  Future<void> enqueue(Map<String, dynamic> payload) async {
    final id = payload['id'] as String;
    await _db.into(_db.queuedSosEvents).insertOnConflictUpdate(
          QueuedSosEventsCompanion.insert(
            id: id,
            eventType: payload['event_type'] as String? ?? 'manual',
            latitude: Value((payload['latitude'] as num?)?.toDouble()),
            longitude: Value((payload['longitude'] as num?)?.toDouble()),
            payloadJson: jsonEncode(payload),
            status: const Value('locally_queued'),
            createdAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<List<Map<String, dynamic>>> pendingQueue() async {
    final rows = await (_db.select(_db.queuedSosEvents)
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return [
      for (final r in rows)
        Map<String, dynamic>.from(jsonDecode(r.payloadJson) as Map),
    ];
  }

  Future<void> removeQueued(String id) async {
    await (_db.delete(_db.queuedSosEvents)..where((t) => t.id.equals(id))).go();
  }
}
