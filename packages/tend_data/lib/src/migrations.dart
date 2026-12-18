import 'database.dart';

/// One ordered data migration (TX21): a rename or semantic change that the
/// declarative schema cannot express. Adding a column or table needs none.
class DataMigration {
  const DataMigration(this.toVersion, this.run);

  /// The data version this migration produces.
  final int toVersion;

  /// Rewrites the data through [tx], the transaction [migrate] opened for it,
  /// so its writes and the new version commit or roll back together (N8).
  /// Writing through the database instead would escape the transaction (or
  /// wait on it forever, on `sqlite_async`).
  final Future<void> Function(SqlRunner tx) run;
}

/// The migrations, ordered by [DataMigration.toVersion]. Empty at version 1.
const List<DataMigration> dataMigrations = [];

/// Brings data from [current] to the latest version in [migrations].
///
/// Each migration runs in its own transaction via [transaction], together
/// with the write of the new version through [saveVersion]; both are given
/// that transaction, so a failure leaves the data at the last good version.
/// Returns the version reached.
Future<int> migrate({
  required int current,
  required List<DataMigration> migrations,
  required Future<void> Function(Future<void> Function(SqlRunner tx) body)
  transaction,
  required Future<void> Function(SqlRunner tx, int version) saveVersion,
}) async {
  final ordered = [...migrations]
    ..sort((a, b) => a.toVersion.compareTo(b.toVersion));
  var version = current;
  for (final m in ordered) {
    if (m.toVersion <= version) continue;
    await transaction((tx) async {
      await m.run(tx);
      await saveVersion(tx, m.toVersion);
    });
    version = m.toVersion;
  }
  return version;
}
