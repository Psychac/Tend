import 'package:powersync/powersync.dart';
import 'package:sqlite_async/sqlite_async.dart' show SqliteWriteContext;

import 'database.dart';

/// [TendDatabase] over a PowerSync database (tech spec TX30), the one the app
/// uses on a phone. The tests use plain SQLite behind the same interface.
///
/// Inside [transaction] every statement goes through the transaction's own
/// context. Going through the database instead would wait on the lock the
/// transaction already holds, forever.
class PowerSyncTendDatabase implements TendDatabase {
  PowerSyncTendDatabase(this.db);

  final PowerSyncDatabase db;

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
