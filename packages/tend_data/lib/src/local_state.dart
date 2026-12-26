import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';

import 'database.dart';

/// Reading and writing `local_state`, the device's own key-value table, for
/// the store and the sync engine alike.

/// The local-state key of this device's id, which every entry it writes
/// carries (E11). Not a tie-break since SH1: SY6 breaks ties by entry id.
const deviceIdKey = 'device_id';

/// The value of [key], or null.
Future<String?> readLocalState(SqlRunner r, String key) async {
  final rows = await r.getAll('SELECT value FROM local_state WHERE id = ?', [
    key,
  ]);
  return rows.isEmpty ? null : rows.single['value'] as String?;
}

/// Sets [key] to [value].
Future<void> writeLocalState(SqlRunner r, String key, String value) =>
    r.execute(
      'INSERT INTO local_state (id, key, value) VALUES (?, ?, ?) '
      'ON CONFLICT (id) DO UPDATE SET value = excluded.value',
      [key, key, value],
    );

/// Removes [key].
Future<void> deleteLocalState(SqlRunner r, String key) =>
    r.execute('DELETE FROM local_state WHERE id = ?', [key]);

const _purgeLog = 'purge_log';

/// One purge, kept as an audit line with no content (TX24), so a backup
/// restored later is not mistaken for corruption.
class PurgeRecord {
  const PurgeRecord({
    required this.itemId,
    required this.at,
    required this.removed,
  });

  final String itemId;
  final DateTime at;

  /// How many rows were removed, per table.
  final Map<String, int> removed;

  Map<String, Object?> toJson() => {
    'itemId': itemId,
    'at': formatInstant(at),
    'removed': removed,
  };

  factory PurgeRecord.fromJson(Map<String, Object?> j) => PurgeRecord(
    itemId: j['itemId'] as String,
    at: parseInstant(j['at'] as String),
    removed: {
      for (final e in (j['removed'] as Map<String, Object?>).entries)
        e.key: e.value as int,
    },
  );
}

/// Every purge so far, oldest first (TX24).
Future<List<PurgeRecord>> readPurgeLog(SqlRunner r) async {
  final value = await readLocalState(r, _purgeLog);
  if (value == null) return const [];
  return [
    for (final j in jsonDecode(value) as List)
      PurgeRecord.fromJson(j as Map<String, Object?>),
  ];
}

/// Adds [record] to the purge log (TX24).
Future<void> appendPurgeRecord(SqlRunner r, PurgeRecord record) async {
  final log = await readPurgeLog(r);
  await writeLocalState(
    r,
    _purgeLog,
    jsonEncode([
      for (final p in [...log, record]) p.toJson(),
    ]),
  );
}
