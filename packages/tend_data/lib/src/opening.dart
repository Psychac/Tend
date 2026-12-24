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
  if (stored == null) await writeLocalState(db, dataVersionKey, '$dataVersion');
  if (await readLocalState(db, deviceIdKey) == null) {
    await writeLocalState(db, deviceIdKey, newId());
  }
  current = await migrate(
    current: current,
    migrations: dataMigrations,
    transaction: db.transaction,
    saveVersion: (tx, v) => writeLocalState(tx, dataVersionKey, '$v'),
  );
  return move;
}
