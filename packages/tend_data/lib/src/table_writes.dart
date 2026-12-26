import 'package:tend_domain/tend_domain.dart';

import 'backup_tables.dart';
import 'database.dart';
import 'outbox.dart';
import 'rebase.dart';
import 'violation.dart';

/// Writing rows, and writing a whole next [TendBackup] table by table with
/// each table's rule (append-only, last write wins, pauses). Every write is
/// recorded in the outbox when one is given (TX81).

/// Opens the outbox for the transaction it is given, or gives null while
/// signed out (TX70).
typedef OpenOutbox = Future<OutboxWriter?> Function(SqlRunner tx);

/// Inserts [row], and records it in [out] (TX81).
Future<void> insertRow(
  SqlRunner r,
  String table,
  Map<String, Object?> row, [
  OutboxWriter? out,
]) async {
  final names = row.keys.toList();
  await r.execute(
    'INSERT INTO $table (${names.join(', ')}) '
    'VALUES (${List.filled(names.length, '?').join(', ')})',
    [for (final n in names) row[n]],
  );
  await out?.put(table, row);
}

/// Writes the columns of [row] that differ from [old], and records just
/// those in [out] (TX81; per-column last write wins, 9.8).
Future<void> updateRow(
  SqlRunner r,
  String table,
  Map<String, Object?> old,
  Map<String, Object?> row, [
  OutboxWriter? out,
]) async {
  final changed = {
    for (final k in row.keys)
      if (k != 'id' && old[k] != row[k]) k: row[k],
  };
  if (changed.isEmpty) return;
  final names = changed.keys.toList();
  await r.execute(
    'UPDATE $table SET ${names.map((n) => '$n = ?').join(', ')} WHERE id = ?',
    [for (final n in names) changed[n], row['id']],
  );
  await out?.patch(
    table,
    row['id'] as String,
    changed,
    itemId: OutboxWriter.itemOf(table, row),
  );
}

/// Deletes the row [old], and records the removal in [out] (TX81).
Future<void> deleteRow(
  SqlRunner r,
  String table,
  Map<String, Object?> old, [
  OutboxWriter? out,
]) async {
  final id = old['id'] as String;
  await r.execute('DELETE FROM $table WHERE id = ?', [id]);
  await out?.delete(table, id, itemId: OutboxWriter.itemOf(table, old));
}

/// The `item_tags` row that gives item [itemId] the tag [tagId].
Map<String, Object?> itemTagRow(String itemId, String tagId) => {
  'id': '$itemId:$tagId',
  'item_id': itemId,
  'tag_id': tagId,
};

/// Makes the database, which holds [cur], hold [next]: writes only what
/// changed, refusing what a table's rule forbids (TX12, L4).
///
/// Parents first, so every row has what it points at. Each table's rule
/// comes from the schema; pauses have their own (L4).
Future<void> applyBackup(
  SqlRunner tx,
  TendBackup cur,
  TendBackup next,
  OutboxWriter? out,
) async {
  for (final t in backupTables) {
    if (t.name == 'pauses') {
      await _applyPauses(tx, cur, next, out);
    } else if (t.table.appendOnly) {
      await _appendOnly<Object?>(
        tx,
        table: t.name,
        existing: t.of(cur),
        next: t.of(next),
        idOf: t.idOf,
        rowOf: t.toRow,
        out: out,
      );
    } else {
      await _lww<Object?>(
        tx,
        table: t.name,
        existing: t.of(cur),
        next: t.of(next),
        idOf: t.idOf,
        rowOf: t.toRow,
        deleteMissing: t.removable,
        out: out,
      );
    }
    if (t.name == 'items') await _applyItemTags(tx, cur, next, out);
  }
}

/// Append-only: insert new rows, refuse any change or removal (TX12).
Future<void> _appendOnly<T>(
  SqlRunner tx, {
  required String table,
  required Iterable<T> existing,
  required Iterable<T> next,
  required String Function(T) idOf,
  required Map<String, Object?> Function(T) rowOf,
  OutboxWriter? out,
}) async {
  if (identical(existing, next)) return; // untouched (QS101)
  final have = {for (final e in existing) idOf(e): e};
  final want = {for (final n in next) idOf(n): n};
  for (final id in have.keys) {
    if (!want.containsKey(id)) {
      violate('TX12', 'A row in $table was removed; $table is append-only.');
    }
  }
  for (final n in next) {
    final was = have[idOf(n)];
    if (was == null) {
      await insertRow(tx, table, rowOf(n), out);
    } else if (!identical(was, n) && !sameRow(rowOf(was), rowOf(n))) {
      violate('TX12', 'A row in $table was changed; $table is append-only.');
    }
  }
}

/// Last-write-wins: insert new rows, update changed ones, delete missing.
Future<void> _lww<T>(
  SqlRunner tx, {
  required String table,
  required Iterable<T> existing,
  required Iterable<T> next,
  required String Function(T) idOf,
  required Map<String, Object?> Function(T) rowOf,
  bool deleteMissing = true,
  OutboxWriter? out,
}) async {
  if (identical(existing, next)) return; // untouched (QS101)
  final have = {for (final e in existing) idOf(e): e};
  final want = {for (final n in next) idOf(n)};
  if (deleteMissing) {
    for (final MapEntry(key: id, value: was) in have.entries) {
      if (!want.contains(id)) await deleteRow(tx, table, rowOf(was), out);
    }
  }
  for (final n in next) {
    final was = have[idOf(n)];
    if (was == null) {
      await insertRow(tx, table, rowOf(n), out);
    } else if (!identical(was, n) && !sameRow(rowOf(was), rowOf(n))) {
      await updateRow(tx, table, rowOf(was), rowOf(n), out);
    }
  }
}

/// Pauses are inserted, and an end may be set or moved earlier (L4).
Future<void> _applyPauses(
  SqlRunner tx,
  TendBackup cur,
  TendBackup next,
  OutboxWriter? out,
) async {
  if (identical(cur.pauses, next.pauses)) return; // untouched (QS101)
  final have = {for (final p in cur.pauses) p.id: p};
  final want = {for (final p in next.pauses) p.id};
  for (final id in have.keys) {
    if (!want.contains(id)) {
      violate('L4', 'A pause cannot be removed; end it instead.');
    }
  }
  for (final p in next.pauses) {
    final was = have[p.id];
    if (was == null) {
      await insertRow(tx, 'pauses', p.toRow(), out);
      continue;
    }
    if (identical(was, p)) continue;
    final a = was.toRow();
    final b = p.toRow();
    final onlyEndChanged = sameRow(
      {...a}..remove('to_date'),
      {...b}..remove('to_date'),
    );
    if (!onlyEndChanged) {
      violate('L4', 'A pause can only have its end date set.');
    }
    if (a['to_date'] != b['to_date']) {
      if (p.to == null || (was.to != null && !p.to!.isBefore(was.to!))) {
        violate('L4', 'A pause end can only move earlier.');
      }
      await updateRow(tx, 'pauses', a, b, out);
    }
  }
}

/// An item's tags live in `item_tags`, one row per tag: rows for removed
/// tags are deleted and rows for added ones inserted.
Future<void> _applyItemTags(
  SqlRunner tx,
  TendBackup cur,
  TendBackup next,
  OutboxWriter? out,
) async {
  if (identical(cur.items, next.items)) return; // untouched (QS101)
  final had = {for (final i in cur.items) i.id: i.tags.toSet()};
  for (final i in next.items) {
    final before = had[i.id] ?? <String>{};
    final after = i.tags.toSet();
    for (final t in before.difference(after)) {
      await deleteRow(tx, 'item_tags', itemTagRow(i.id, t), out);
    }
    for (final t in after.difference(before)) {
      await insertRow(tx, 'item_tags', itemTagRow(i.id, t), out);
    }
  }
}
