import 'database.dart';
import 'outbox.dart';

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

/// The migrations, ordered by [DataMigration.toVersion].
const List<DataMigration> dataMigrations = [
  DataMigration(2, deviceIdsAreUuids),
];

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Version 2 (22 Dec 2026): every entry names this phone by its real id.
///
/// Up to 0.2.0 the app wrote the placeholder `this-device` as each entry's
/// `device_id`. It never left the phone in v0.1, but the server's column is a
/// uuid and refuses it, and a push is all or nothing, so one such entry held
/// back the first upload. Entries are append-only (TX12), but their device is
/// a label for SY6's tie-break, not something they say, so this one-time
/// rewrite to the phone's own id is safe; the queued uploads of those entries
/// are rewritten with them. The device id is in local_state by then
/// ([TendDataStore.open] makes it before migrating).
Future<void> deviceIdsAreUuids(SqlRunner tx) async {
  final rows = await tx.getAll(
    "SELECT value FROM local_state WHERE id = 'device_id'",
  );
  final device = rows.isEmpty ? null : rows.single['value'] as String?;
  if (device == null || !_uuid.hasMatch(device)) return;

  for (final row in await tx.getAll('SELECT DISTINCT device_id FROM entries')) {
    final old = row['device_id'] as String?;
    if (old == null || _uuid.hasMatch(old)) continue;
    await tx.execute('UPDATE entries SET device_id = ? WHERE device_id = ?', [
      device,
      old,
    ]);
  }

  await rewriteQueuedEntries(tx, (data) {
    final old = data['device_id'];
    if (old is! String || _uuid.hasMatch(old)) return null;
    return {...data, 'device_id': device};
  });
}

/// Brings data from [current] to the latest version in [migrations].
///
/// Each migration runs in its own transaction via [transaction], together
/// with the write of the new version through [saveVersion]; both are given
/// that transaction, so a failure leaves the data at the last good version.
/// Returns the version reached.
///
/// With [readVersion], the stored version is read again inside each
/// migration's transaction, and a migration another isolate already ran
/// meanwhile is skipped (QS25, TX34): two openings at once run it once.
Future<int> migrate({
  required int current,
  required List<DataMigration> migrations,
  required Future<void> Function(Future<void> Function(SqlRunner tx) body)
  transaction,
  required Future<void> Function(SqlRunner tx, int version) saveVersion,
  Future<int?> Function(SqlRunner tx)? readVersion,
}) async {
  final ordered = [...migrations]
    ..sort((a, b) => a.toVersion.compareTo(b.toVersion));
  var version = current;
  for (final m in ordered) {
    if (m.toVersion <= version) continue;
    await transaction((tx) async {
      final now = await readVersion?.call(tx);
      if (now != null && now >= m.toVersion) return; // done meanwhile
      await m.run(tx);
      await saveVersion(tx, m.toVersion);
    });
    version = m.toVersion;
  }
  return version;
}
