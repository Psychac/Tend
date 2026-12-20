import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import 'store.dart';

/// Tend's data in the phone's local SQLite database (`sqlite_async`),
/// through [TendDataStore], which brings the tables up to date (TX21) and
/// enforces the storage rules (TX12, TX17, TX23, TX31). Once signed in, its
/// changes are queued for sync (tech spec section 9).
class SqliteStore implements TendStore {
  SqliteStore._(this.database, this._store);

  final SqliteTendDatabase database;
  final TendDataStore _store;

  /// The database file. v0.1 kept its data in `tend.db`, a PowerSync
  /// database; that file is left untouched (tech spec TX87).
  static const defaultFileName = 'tend.sqlite';

  /// Opens (and on first use creates) the database in the app's private
  /// storage (TX54).
  static Future<SqliteStore> open({String fileName = defaultFileName}) async {
    final dir = await getApplicationSupportDirectory();
    final database = await SqliteTendDatabase.open(p.join(dir.path, fileName));
    final store = TendDataStore(database, newId: () => const Uuid().v4());
    await store.open();
    return SqliteStore._(database, store);
  }

  @override
  Future<TendBackup> load() => _store.load();

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) =>
      _store.save(data, base: base);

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

  /// The account this phone's data is, or null before the first sign-in
  /// (9.9): the person the app writes as.
  Future<String?> account() => _store.account();

  /// Makes this phone's data [accountId]'s on signing in (TX49, TX86).
  Future<AccountMove> moveToAccount(String accountId) =>
      _store.moveToAccount(accountId);

  /// What the phone holds about other people (tech spec 9.2).
  Future<SocialData> loadSocial() => _store.loadSocial();

  /// Whether anything of [itemId] waits to be uploaded (9.10).
  Future<bool> unsent(String itemId) => _store.unsent(itemId);

  /// Closes the database. A background isolate does this when it is done, so
  /// the file is free for the app and the write-ahead log is folded in.
  Future<void> close() => database.close();
}
