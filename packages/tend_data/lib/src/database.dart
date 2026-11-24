/// The smallest SQL surface `tend_data` needs. On a phone it is implemented
/// over PowerSync's SQLite API (tech spec TX30); the tests implement it over
/// plain SQLite. Keeping it this small is what lets the storage rules be
/// tested here without a phone.
abstract interface class SqlRunner {
  /// Runs a query and returns its rows as maps keyed by column name.
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]);

  /// Runs a statement that changes data.
  Future<void> execute(String sql, [List<Object?> parameters = const []]);
}

/// A database that can run several statements as one transaction (TX31): they
/// all happen or none do.
abstract interface class TendDatabase implements SqlRunner {
  /// Runs [body] in a transaction. If it throws, everything it wrote is rolled
  /// back and the error is rethrown.
  Future<T> transaction<T>(Future<T> Function(SqlRunner tx) body);
}
