/// One ordered data migration (TX21): a rename or semantic change that the
/// declarative schema cannot express. Adding a column or table needs none.
class DataMigration {
  const DataMigration(this.toVersion, this.run);

  /// The data version this migration produces.
  final int toVersion;

  /// Rewrites the data. Runs inside the transaction given to [migrate].
  final Future<void> Function() run;
}

/// The migrations, ordered by [DataMigration.toVersion]. Empty at version 1.
const List<DataMigration> dataMigrations = [];

/// Brings data from [current] to the latest version in [migrations].
///
/// Each migration runs in its own transaction via [transaction], together
/// with the write of the new version through [saveVersion], so a failure
/// leaves the data at the last good version. Returns the version reached.
Future<int> migrate({
  required int current,
  required List<DataMigration> migrations,
  required Future<void> Function(Future<void> Function() body) transaction,
  required Future<void> Function(int version) saveVersion,
}) async {
  final ordered = [...migrations]
    ..sort((a, b) => a.toVersion.compareTo(b.toVersion));
  var version = current;
  for (final m in ordered) {
    if (m.toVersion <= version) continue;
    await transaction(() async {
      await m.run();
      await saveVersion(m.toVersion);
    });
    version = m.toVersion;
  }
  return version;
}
