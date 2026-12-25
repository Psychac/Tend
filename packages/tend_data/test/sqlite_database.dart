import 'package:sqlite3/sqlite3.dart';
import 'package:tend_data/tend_data.dart';

/// [TendDatabase] over plain in-memory SQLite, for tests. On a phone the same
/// interface is implemented over sqlite_async.
class SqliteTestDatabase implements TendDatabase {
  SqliteTestDatabase() : _db = sqlite3.openInMemory() {
    for (final sql in createStatements(tendSchema)) {
      _db.execute(sql);
    }
  }

  final Database _db;

  /// How many times a transaction rolled back, to check atomicity.
  int rollbacks = 0;

  /// Every statement run through [execute], to count them (QS59).
  final executed = <String>[];

  @override
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async => [
    for (final row in _db.select(sql, parameters)) {...row},
  ];

  @override
  Future<void> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    executed.add(sql);
    _db.execute(sql, parameters);
  }

  @override
  Future<T> transaction<T>(Future<T> Function(SqlRunner tx) body) async {
    _db.execute('BEGIN');
    try {
      final result = await body(this);
      _db.execute('COMMIT');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK');
      rollbacks++;
      rethrow;
    }
  }
}
