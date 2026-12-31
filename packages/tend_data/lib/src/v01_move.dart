import 'dart:convert';

import 'database.dart';
import 'local_state.dart';
import 'scheduled_notifications.dart';
import 'schema.dart';
import 'schema_types.dart';
import 'violation.dart';

/// The one-time move of v0.1 data (tech spec TX87).
///
/// v0.1.0 kept its data in a PowerSync database, `tend.db`. PowerSync stores
/// each table as JSON rows in `ps_data__<table>` (`ps_data_local__<table>`
/// for local-only ones) and puts a view named after the table over them,
/// which reads each column with `json_extract`. Those views are ordinary SQL
/// in the file, so the app's own SQLite reads them without the PowerSync
/// library; PowerSync's internal tables are never read.

/// The file v0.1.0 kept its data in, and what it is renamed to once moved.
const v01FileName = 'tend.db';
const v01RetiredName = 'tend.db.v01';

/// The `local_state` key set once the move is done.
const movedFromV01Key = 'moved_from_v01';

/// The v0.1.0 tables that are moved, as PowerSync's views name them.
/// `period_cache` is left behind: a cache, rebuilt from the rows (TX13).
const v01Tables = [
  'items',
  'item_versions',
  'entries',
  'item_events',
  'pauses',
  'occurrence_overrides',
  'settings',
  'categories',
  'tags',
  'item_tags',
  'reminders',
  'local_state',
  'scheduled_notifications',
];

/// v0.1's rows, by table.
typedef V01Rows = Map<String, List<Map<String, Object?>>>;

/// Reads every moved table from a v0.1 database, through its views.
Future<V01Rows> readV01(SqlRunner old) async => {
  for (final t in v01Tables) t: await old.getAll('SELECT * FROM "$t"'),
};

/// What [moveFromV01] did.
enum V01Move {
  /// There is no v0.1 data on this phone.
  nothing,

  /// The v0.1 data is now in this database.
  moved,

  /// Moved at an earlier start.
  alreadyMoved,

  /// This database already holds the person's things, so v0.1's are not
  /// mixed in; the old file is left as it is.
  notEmpty,
}

/// Copies v0.1's rows into this database, inside the transaction [tx] the
/// store opens with, so only one isolate ever does it and a failure leaves
/// nothing half done. [read] gives v0.1's rows, or null without a v0.1 file;
/// it is called only when the move is still to do. Throws a
/// [StorageViolation] when a row cannot be placed or a count does not
/// match: the transaction then rolls back and the move runs again next time.
Future<V01Move> moveFromV01(
  SqlRunner tx,
  Future<V01Rows?> Function() read, {
  required DateTime now,
}) async {
  if (await readLocalState(tx, movedFromV01Key) != null) {
    return V01Move.alreadyMoved;
  }
  final V01Rows? rows;
  try {
    rows = await read();
  } on Object catch (e) {
    throw StorageViolation('TX87', 'Could not read the v0.1 data: $e');
  }
  if (rows == null) return V01Move.nothing;
  for (final t in tendSchema.tables) {
    if (t.kind != TableKind.synced) continue;
    final any = await tx.getAll('SELECT 1 FROM "${t.name}" LIMIT 1');
    if (any.isNotEmpty) return V01Move.notEmpty;
  }

  final counts = <String, int>{};
  for (final MapEntry(key: table, value: list) in rows.entries) {
    final columns = {
      for (final c in await tx.getAll('PRAGMA table_info("$table")'))
        c['name'] as String,
    };
    for (final row in list) {
      for (final MapEntry(:key, :value) in row.entries) {
        if (!columns.contains(key) && value != null) {
          throw StorageViolation(
            'TX87',
            'v0.1 column $table.$key has no place in this version.',
          );
        }
      }
      final keys = [
        for (final k in row.keys)
          if (columns.contains(k)) k,
      ];
      // The device's own keys from v0.1 (its device id, the data version)
      // replace the ones this new file was given. The record of reminders
      // may have rows an erase kept, for Android still holds those too.
      final verb = table == 'local_state' || table == scheduledTable
          ? 'INSERT OR REPLACE'
          : 'INSERT';
      try {
        await tx.execute(
          '$verb INTO "$table" (${keys.map((k) => '"$k"').join(', ')}) '
          'VALUES (${List.filled(keys.length, '?').join(', ')})',
          [for (final k in keys) row[k]],
        );
      } on Object catch (e) {
        throw StorageViolation('TX87', 'v0.1 $table ${row['id']}: $e');
      }
    }
    counts[table] = list.length;
  }

  // Every row arrived (TX87).
  for (final MapEntry(key: table, value: list) in rows.entries) {
    if (table == 'local_state') {
      for (final row in list) {
        final here = await readLocalState(tx, row['id'] as String);
        if (here != row['value']) {
          throw StorageViolation('TX87', 'local_state ${row['id']} differs.');
        }
      }
      continue;
    }
    final n =
        (await tx.getAll('SELECT COUNT(*) AS n FROM "$table"')).single['n']!
            as int;
    if (table == scheduledTable ? n < list.length : n != list.length) {
      throw StorageViolation(
        'TX87',
        '$table has $n rows after the move, v0.1 had ${list.length}.',
      );
    }
  }

  await writeLocalState(
    tx,
    movedFromV01Key,
    jsonEncode({'at': now.toUtc().toIso8601String(), 'rows': counts}),
  );
  return V01Move.moved;
}
