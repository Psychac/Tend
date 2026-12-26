import 'package:tend_domain/tend_domain.dart';

import 'backup_tables.dart';

/// Rebasing a stale save (TX82): the change a caller made, from the state it
/// loaded to the state it wants, applied to the database as it is now.
///
/// Pure functions over [TendBackup]s and rows, so they are tested without a
/// database. The write rules are checked on the result afterwards.

/// [current] with the change from [base] to [next] applied (TX82), table
/// by table.
TendBackup rebase(TendBackup current, TendBackup base, TendBackup next) {
  var out = current;
  for (final t in backupTables) {
    // The caller changed nothing in this table: it stays as the database
    // holds it, the very list, so the steps after can skip it (QS101).
    if (identical(t.of(base), t.of(next))) continue;
    out = t.put(
      out,
      mergeRows<Object?>(
        t.of(current),
        t.of(base),
        t.of(next),
        idOf: t.idOf,
        rowOf: t.mergeRow,
        fromRow: t.fromMergeRow,
      ),
    );
  }
  return out;
}

/// One table of [rebase]. Starts from [current] (in its order, then new
/// rows in [next]'s order) and applies the change from [base] to [next]:
///
/// - in [base], not in [next]: removed. The table's rules then decide
///   whether a removal is allowed (it is not for append-only rows, items
///   or pauses).
/// - not in [base]: [next]'s row. If the database already holds a
///   different row with that id, the table's rules decide.
/// - in both and different: the columns that differ are written over the
///   current row. If the row is gone from the database, [next]'s row
///   comes back.
/// - in both and the same: whatever the database holds now, or nothing if
///   it is gone.
List<T> mergeRows<T>(
  List<T> current,
  List<T> base,
  List<T> next, {
  required String Function(T) idOf,
  required Map<String, Object?> Function(T) rowOf,
  required T Function(Map<String, Object?>) fromRow,
}) {
  final out = {for (final c in current) idOf(c): c};
  final before = {for (final b in base) idOf(b): b};
  final after = {for (final n in next) idOf(n)};
  for (final id in before.keys) {
    if (!after.contains(id)) out.remove(id);
  }
  for (final n in next) {
    final id = idOf(n);
    final was = before[id];
    if (was == null) {
      out[id] = n;
      continue;
    }
    if (identical(was, n)) continue; // the same, without making rows
    final a = rowOf(was);
    final b = rowOf(n);
    if (sameRow(a, b)) continue;
    final now = out[id];
    if (now == null) {
      out[id] = n;
      continue;
    }
    out[id] = fromRow({
      ...rowOf(now),
      for (final k in b.keys)
        if (a[k] != b[k]) k: b[k],
    });
  }
  return out.values.toList();
}

/// Whether rows [a] and [b] have the same columns with equal values.
bool sameRow(Map<String, Object?> a, Map<String, Object?> b) {
  if (a.length != b.length) return false;
  for (final k in a.keys) {
    if (!b.containsKey(k) || a[k] != b[k]) return false;
  }
  return true;
}
