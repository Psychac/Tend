import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:powersync/powersync.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import 'store.dart';

/// Tend's data in the phone's local PowerSync database, through
/// [TendDataStore], which enforces the storage rules (TX12, TX17, TX23, TX31).
/// Local only: it never connects to a server in v0.1.
class PowerSyncStore implements TendStore {
  PowerSyncStore._(this.database, this._store);

  final PowerSyncDatabase database;
  final TendDataStore _store;

  /// Opens (and on first use creates) the database in the app's private
  /// storage (TX54).
  static Future<PowerSyncStore> open({String fileName = 'tend.db'}) async {
    final dir = await getApplicationSupportDirectory();
    final database = PowerSyncDatabase(
      schema: tendSchema,
      path: p.join(dir.path, fileName),
    );
    await database.initialize();
    final store = TendDataStore(
      PowerSyncTendDatabase(database),
      newId: () => const Uuid().v4(),
    );
    await store.open();
    return PowerSyncStore._(database, store);
  }

  @override
  Future<TendBackup> load() => _store.load();

  @override
  Future<void> save(TendBackup data) => _store.save(data);

  @override
  Future<void> appendEntries(List<Entry> entries, TendBackup next) =>
      _store.appendEntries(entries);

  @override
  Future<List<ScheduledNotification>> scheduled() =>
      _store.scheduledNotifications();

  @override
  Future<void> recordScheduled({
    Iterable<ScheduledNotification> add = const [],
    Iterable<ScheduledNotification> remove = const [],
  }) => _store.recordScheduled(add: add, remove: remove);

  /// Closes the database. A background isolate does this when it is done, so
  /// the file is free for the app and the write-ahead log is folded in.
  Future<void> close() => database.close();
}
