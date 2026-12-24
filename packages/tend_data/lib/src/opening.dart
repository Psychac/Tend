import 'package:tend_domain/tend_domain.dart';

import 'database.dart';
import 'ddl.dart';
import 'local_state.dart';
import 'migrations.dart';
import 'schema.dart';
import 'v01_move.dart';
import 'violation.dart';

/// Opening the store: the schema step, the data version and device id, the
/// v0.1 move and data migrations (TX21, TX22, TX87).

/// The local-state key of the data version the database holds.
const dataVersionKey = 'schema_version';

/// The local-state key of this device's id, the tie-break for entries (SY6).
const deviceIdKey = 'device_id';

/// Prepares [db]; see `TendDataStore.open`. [newId] makes the device id on
/// first use, and [clock] times the v0.1 move.
Future<V01Move> openStore(
  TendDatabase db, {
  required IdGenerator newId,
  required DateTime Function() clock,
  Future<V01Rows?> Function()? v01,
}) async {
  await db.transaction((tx) => applySchema(tx, tendSchema));
  final move = v01 == null
      ? V01Move.nothing
      : await db.transaction((tx) => moveFromV01(tx, v01, now: clock()));
  final stored = await readLocalState(db, dataVersionKey);
  var current = stored == null ? dataVersion : int.parse(stored);
  if (current > dataVersion) {
    throw StorageViolation(
      'TX22',
      'This data was saved by a newer version of the app '
          '(data version $current, this app reads $dataVersion).',
    );
  }
  if (stored == null) await putLocalState(db, dataVersionKey, '$dataVersion');
  if (await readLocalState(db, deviceIdKey) == null) {
    await putLocalState(db, deviceIdKey, newId());
  }
  current = await migrate(
    current: current,
    migrations: dataMigrations,
    transaction: db.transaction,
    saveVersion: (tx, v) => putLocalState(tx, dataVersionKey, '$v'),
  );
  return move;
}

/// Sets the local-state value [key] to [value]: an update when the row is
/// there, otherwise an insert.
Future<void> putLocalState(SqlRunner r, String key, String value) async {
  final rows = await r.getAll('SELECT id FROM local_state WHERE id = ?', [key]);
  if (rows.isEmpty) {
    await r.execute(
      'INSERT INTO local_state (id, key, value) VALUES (?, ?, ?)',
      [key, key, value],
    );
  } else {
    await r.execute('UPDATE local_state SET value = ? WHERE id = ?', [
      value,
      key,
    ]);
  }
}
