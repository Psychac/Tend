import 'dart:io';

import 'package:flutter/foundation.dart';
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
  SqliteStore._(this.database, this._store, this._v01Path);

  final SqliteTendDatabase database;
  final TendDataStore _store;
  final String _v01Path;

  /// The database file. v0.1 kept its data in `tend.db`, a PowerSync
  /// database, which is moved in once (tech spec TX87).
  static const defaultFileName = 'tend.sqlite';

  /// Opens (and on first use creates) the database in the app's private
  /// storage (TX54), or in [folder]. Every entry point opens it here, so the
  /// v0.1 move runs before anything else reads (TX87).
  static Future<SqliteStore> open({
    String fileName = defaultFileName,
    String? folder,
    DateTime Function()? clock,
  }) async {
    final dir = folder ?? (await getApplicationSupportDirectory()).path;
    final database = await SqliteTendDatabase.open(p.join(dir, fileName));
    final store = TendDataStore(
      database,
      newId: () => const Uuid().v4(),
      clock: clock,
    );
    final s = SqliteStore._(database, store, p.join(dir, v01FileName));
    await s._open();
    return s;
  }

  /// Why the last open failed, or null. Only the v0.1 move can fail here;
  /// until it succeeds [load] throws, so the app shows that it could not
  /// read the data and writes nothing, and Try again runs the move again.
  Object? _openFailure;

  /// What the v0.1 move did at the last open.
  V01Move? v01Move;

  Future<void> _open() async {
    try {
      v01Move = await _store.open(v01: () => readV01File(_v01Path));
      _openFailure = null;
    } on StorageViolation catch (e) {
      _openFailure = e;
      debugPrint('tend/store: the v0.1 move failed: ${e.message}');
      return;
    }
    // Only what an earlier start moved: a phone that moves now keeps the old
    // file until its next start.
    if (v01Move == V01Move.alreadyMoved) await deleteRetiredV01File(_v01Path);
    if (v01Move case V01Move.moved || V01Move.alreadyMoved) {
      await retireV01File(_v01Path);
    }
    if (v01Move == V01Move.moved) debugPrint('tend/store: v0.1 data moved');
  }

  @override
  Future<TendBackup> load() async {
    if (_openFailure != null) await _open();
    // Rethrows whatever opening threw, unchanged, so callers see the cause.
    // ignore: only_throw_errors
    if (_openFailure case final failure?) throw failure;
    return _store.load();
  }

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) =>
      _store.save(data, base: base);

  @override
  Future<void> appendEntries(List<Entry> entries, TendBackup next) =>
      _store.appendEntries(entries);

  @override
  Future<String?> deviceId() => _store.deviceId();

  @override
  Future<List<Entry>> othersEntries() async {
    if (_openFailure != null) return const [];
    return _store.othersEntries();
  }

  @override
  Future<List<ItemMember>> itemMembers() async {
    if (_openFailure != null) return const [];
    return _store.itemMembers();
  }

  @override
  Future<void> purgeItem(String itemId, {required String userId}) =>
      _store.purgeItem(itemId, userId: userId);

  /// Records a cheer the person sends and queues it (SO11).
  Future<void> addCheer(Cheer cheer) => _store.addCheer(cheer);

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

  /// Erases everything this phone holds, its account included (TX86), and
  /// any v0.1 file: it holds the same person's things, and with the mark of
  /// the move erased the next start could move them back in.
  Future<void> erase() async {
    await _deleteFiles(_v01Path);
    await deleteRetiredV01File(_v01Path);
    await _store.erase();
  }

  /// What the phone holds about other people (tech spec 9.2).
  Future<SocialData> loadSocial() => _store.loadSocial();

  /// Whether anything of [itemId] waits to be uploaded (9.10).
  Future<bool> unsent(String itemId) => _store.unsent(itemId);

  /// Closes the database. A background isolate does this when it is done, so
  /// the file is free for the app and the write-ahead log is folded in.
  Future<void> close() => database.close();
}

/// v0.1's rows from the file at [path], read through PowerSync's views
/// with this app's SQLite, or null when there is no such file (TX87).
Future<V01Rows?> readV01File(String path) async {
  if (!File(path).existsSync()) return null;
  final old = await SqliteTendDatabase.open(path);
  try {
    return await readV01(old);
  } finally {
    await old.close();
  }
}

/// Renames the moved v0.1 file (and its write-ahead log, if any) to
/// `tend.db.v01`, which [deleteRetiredV01File] removes at a later start
/// (TX87). A rename that fails is tried again at the next start.
Future<void> retireV01File(String path) async {
  final retired = p.join(p.dirname(path), v01RetiredName);
  for (final suffix in ['', '-wal', '-shm']) {
    final f = File('$path$suffix');
    try {
      if (f.existsSync()) await f.rename('$retired$suffix');
    } on FileSystemException catch (e) {
      debugPrint('tend/store: could not rename ${f.path}: ${e.message}');
    }
  }
}

/// Deletes the v0.1 file an earlier start moved and renamed, given the [path]
/// it had before (TX87, from 0.3.0). Never `tend.db` itself. One that cannot
/// be deleted is tried again at the next start.
Future<void> deleteRetiredV01File(String path) async {
  await _deleteFiles(p.join(p.dirname(path), v01RetiredName));
}

/// Deletes the database file at [path] and its write-ahead log, if any.
Future<void> _deleteFiles(String path) async {
  for (final suffix in ['', '-wal', '-shm']) {
    final f = File('$path$suffix');
    try {
      if (f.existsSync()) await f.delete();
    } on FileSystemException catch (e) {
      debugPrint('tend/store: could not delete ${f.path}: ${e.message}');
    }
  }
}
