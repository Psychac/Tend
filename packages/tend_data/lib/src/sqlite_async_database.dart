import 'package:sqlite_async/sqlite_async.dart';

import 'database.dart';

/// [TendDatabase] over `sqlite_async` (tech spec TX30), the one the app uses
/// on a phone. The tests use plain SQLite behind the same interface.
///
/// `sqlite_async` keeps one writer and a pool of readers, in write-ahead-log
/// mode, and can be opened from background isolates too (TX34).
///
/// Inside [transaction] every statement goes through the transaction's own
/// context. Going through the database instead would wait on the lock the
/// transaction already holds, forever.
class SqliteTendDatabase implements TendDatabase {
  SqliteTendDatabase(this.db);

  /// Opens (and on first use creates) the database file at [path]. Tables
  /// are made by the store's schema step (`TendDataStore.open`).
  static Future<SqliteTendDatabase> open(String path) async {
    final db = SqliteDatabase(path: path);
    await db.initialize();
    return SqliteTendDatabase(db);
  }

  final SqliteDatabase db;

  @override
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async => [
    for (final row in await db.getAll(sql, parameters)) {...row},
  ];

  @override
  Future<void> execute(String sql, [List<Object?> parameters = const []]) =>
      db.execute(sql, parameters);

  @override
  Future<T> transaction<T>(Future<T> Function(SqlRunner tx) body) =>
      db.writeTransaction((tx) => body(_Tx(tx)));

  /// Closes every connection. Background isolates do this when done, so the
  /// write-ahead log is folded in and the file is free.
  Future<void> close() => db.close();
}

class _Tx implements SqlRunner {
  _Tx(this._tx);

  final SqliteWriteContext _tx;

  @override
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async => [
    for (final row in await _tx.getAll(sql, parameters)) {...row},
  ];

  @override
  Future<void> execute(String sql, [List<Object?> parameters = const []]) =>
      _tx.execute(sql, parameters);
}
