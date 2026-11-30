import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

class CachedUsers extends Table {
  TextColumn get id => text()();
  TextColumn get email => text().nullable()();
  TextColumn get displayName => text()();
  TextColumn get preferredLanguage => text().withDefault(const Constant('en'))();
  BoolColumn get emailVerified => boolean().withDefault(const Constant(false))();
  TextColumn get rolesJson => text().withDefault(const Constant('["user"]'))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class QueuedSosEvents extends Table {
  TextColumn get id => text()();
  TextColumn get eventType => text()();
  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  TextColumn get payloadJson => text()();
  TextColumn get status => text().withDefault(const Constant('locally_queued'))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedAlerts extends Table {
  TextColumn get id => text()();
  TextColumn get alertType => text()();
  TextColumn get title => text()();
  TextColumn get description => text()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  IntColumn get severity => integer()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CachedContacts extends Table {
  TextColumn get id => text()();
  TextColumn get contactName => text()();
  TextColumn get phoneNumber => text()();
  IntColumn get priority => integer().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [CachedUsers, QueuedSosEvents, CachedAlerts, CachedContacts])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  Future<void> upsertUser(CachedUsersCompanion user) =>
      into(cachedUsers).insertOnConflictUpdate(user);

  Future<CachedUser?> getCurrentUser(String id) =>
      (select(cachedUsers)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<CachedUser?> getLatestUser() =>
      (select(cachedUsers)..limit(1)).getSingleOrNull();

  Future<void> clearUsers() => delete(cachedUsers).go();
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'pashe_achi_local.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
