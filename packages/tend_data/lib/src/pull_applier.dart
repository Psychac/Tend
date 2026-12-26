import 'dart:convert';

import 'database.dart';
import 'item_rows.dart';
import 'local_state.dart';
import 'outbox.dart';
import 'schema.dart';
import 'schema_types.dart';
import 'sync_server.dart';

/// Writes pulled changes into the database (9.4, TX68, TX69, TX78 to
/// TX80): plain database logic over a [SqlRunner], so it is tested without
/// a server. The caller owns the transaction, the cursor and the lease.
///
/// Local rows with changes not yet sent win over pulled ones (TX69).
class PullApplier {
  PullApplier({
    DateTime Function()? clock,
    void Function(String line)? onDiagnostic,
  }) : _clock = clock ?? DateTime.now,
       _diagnostic = onDiagnostic ?? _ignore;

  final DateTime Function() _clock;

  /// Takes diagnostic lines: no content, only what happened (TX55).
  final void Function(String line) _diagnostic;
  static void _ignore(String line) {}

  /// Applies one page of [changes] in [tx]; returns the tables touched.
  Future<Set<String>> applyPage(
    SqlRunner tx,
    List<PulledChange> changes,
  ) async {
    final touched = <String>{};
    final unsent = await _unsentRows(tx);
    for (final c in changes) {
      touched.addAll(await _apply(tx, c, unsent));
    }
    return touched;
  }

  /// The cursor was too old (9.4): [rows] are everything the server has for
  /// this person. Replaces what it gave before, keeping rows with unsent
  /// changes (mark and sweep). Returns the tables touched.
  Future<Set<String>> applyReset(SqlRunner tx, List<PulledRow> rows) async {
    final touched = <String>{};
    final unsent = await _unsentRows(tx);
    final seen = <String, Set<String>>{};
    for (final r in rows) {
      seen.putIfAbsent(r.table, () => {}).add(r.id);
    }
    for (final t in tendSchema.tables) {
      if (t.kind == TableKind.received) {
        await tx.execute('DELETE FROM ${t.name}');
        touched.add(t.name);
      } else if (t.synced) {
        // One delete per table: rows neither in the reset nor unsent here.
        await tx.execute(
          'DELETE FROM ${t.name} WHERE id NOT IN '
          '(SELECT value FROM json_each(?)) AND id NOT IN '
          '(SELECT row_id FROM sync_outbox WHERE table_name = ?)',
          [
            jsonEncode([...?seen[t.name]]),
            t.name,
          ],
        );
        final gone = await tx.getAll('SELECT changes() AS n');
        if ((gone.single['n']! as int) > 0) touched.add(t.name);
      }
    }
    for (final r in rows) {
      touched.addAll(await _applyRow(tx, r, unsent));
    }
    return touched;
  }

  /// Applies one pulled change; returns the tables it touched.
  Future<Set<String>> _apply(
    SqlRunner tx,
    PulledChange c,
    Set<String> unsent,
  ) async {
    switch (c) {
      case PulledRow():
        return await _applyRow(tx, c, unsent);
      case PulledRemoval(table: PulledRemoval.itemPurged):
        return await _forgetItem(
          tx,
          c.itemId ?? c.rowId,
          purged: true,
          unsent: unsent,
        );
      case PulledRemoval():
        final table = tendSchema.pulled(c.table);
        if (table == null) return const {};
        if (table.grantsAccess) {
          // Access ended: the item goes. The id is "<item_id>:<user_id>".
          await tx.execute('DELETE FROM ${c.table} WHERE id = ?', [c.rowId]);
          final itemId = c.itemId ?? c.rowId.split(':').first;
          final removed = await _forgetItem(
            tx,
            itemId,
            purged: false,
            unsent: unsent,
          );
          return {c.table, ...removed};
        }
        if (table.synced && _isUnsent(unsent, c)) {
          return const {}; // the local change wins (TX69)
        }
        await tx.execute('DELETE FROM ${c.table} WHERE id = ?', [c.rowId]);
        return {c.table};
    }
  }

  /// The rows with changes not yet acknowledged (TX69), read once per
  /// transaction as "table/id" (QS15). Applying pulled changes never adds
  /// to the outbox, but forgetting an item or replacing an entry takes
  /// from it: those take the same keys out of the set, so later changes in
  /// the same page are not skipped for changes that are gone (QS21, QS102).
  Future<Set<String>> _unsentRows(SqlRunner tx) async => {
    for (final r in await tx.getAll(
      'SELECT DISTINCT table_name, row_id FROM sync_outbox',
    ))
      '${r['table_name']}/${r['row_id']}',
  };

  /// Whether the local row of [c] is in [unsent].
  bool _isUnsent(Set<String> unsent, PulledChange c) {
    final id = switch (c) {
      PulledRow() => c.id,
      PulledRemoval() => c.rowId,
    };
    return unsent.contains('${c.table}/$id');
  }

  Future<Set<String>> _applyRow(
    SqlRunner tx,
    PulledRow c,
    Set<String> unsent,
  ) async {
    final table = tendSchema.pulled(c.table);
    if (table == null) return const {};
    if (table.synced && _isUnsent(unsent, c)) {
      return const {}; // the local change wins until it is sent (TX69)
    }
    final touched = {c.table};
    if (table.grantsAccess) {
      // A changed kind of access is a revoke and a grant (TX80): what was
      // read under the old access goes; the new rows follow.
      final was = await tx.getAll(
        'SELECT access FROM ${c.table} WHERE id = ?',
        [c.id],
      );
      if (was.isNotEmpty && was.single['access'] != c.row['access']) {
        touched.addAll(await _dropReceived(tx, c.row['item_id'] as String));
      }
    }
    if (c.table == 'entries') {
      // One occurrence done on two phones of one account: the server kept
      // the first entry with the key; this phone's copy gives way to it.
      final dup = await tx.getAll(
        'SELECT id FROM entries WHERE idempotency_key = ? AND id != ?',
        [c.row['idempotency_key'], c.id],
      );
      final old = [for (final d in dup) d['id'] as String];
      if (old.isNotEmpty) await _replaceEntries(tx, old, c.id);
      unsent.removeAll(old.map((id) => 'entries/$id'));
    }
    final names = [
      'id',
      for (final col in table.columns)
        if (c.row.containsKey(col.name)) col.name,
    ];
    if (table.appendOnly) await _noteConflict(tx, c, names);
    await tx.execute(
      'INSERT OR REPLACE INTO ${c.table} (${names.join(', ')}) '
      'VALUES (${List.filled(names.length, '?').join(', ')})',
      [for (final n in names) _sqlValue(c.row[n])],
    );
    return touched;
  }

  /// Notes a pulled row of an append-only table that differs from the
  /// local row with its id (9.4). The server's copy is kept.
  Future<void> _noteConflict(
    SqlRunner tx,
    PulledRow c,
    List<String> names,
  ) async {
    final local = await tx.getAll(
      'SELECT ${names.join(', ')} FROM ${c.table} WHERE id = ?',
      [c.id],
    );
    if (local.isEmpty) return;
    final differs = names.any((n) => local.single[n] != _sqlValue(c.row[n]));
    if (differs) {
      _diagnostic(
        'sync: a pulled ${c.table} row differed from the local one; '
        "kept the server's",
      );
    }
  }

  /// The local entries [old] give way to the pulled entry [kept] with the
  /// same idempotency key (9.4): they go with their unsent uploads, and
  /// what named them, as a void or a correction, names [kept] instead.
  /// Those changes are sent again, since the server refused them or would.
  /// One pass over the queue for all of them (QS102).
  Future<void> _replaceEntries(
    SqlRunner tx,
    List<String> old,
    String kept,
  ) async {
    final marks = List.filled(old.length, '?').join(', ');
    await tx.execute('DELETE FROM entries WHERE id IN ($marks)', old);
    await tx.execute(
      "DELETE FROM sync_outbox WHERE table_name = 'entries' "
      'AND row_id IN ($marks)',
      old,
    );
    for (final column in const ['voids', 'supersedes']) {
      await tx.execute(
        'UPDATE entries SET $column = ? WHERE $column IN ($marks)',
        [kept, ...old],
      );
    }
    final gone = old.toSet();
    await rewriteQueuedEntries(
      tx,
      resend: true,
      where:
          "json_extract(data, '\$.voids') IN ($marks) "
          "OR json_extract(data, '\$.supersedes') IN ($marks)",
      args: [...old, ...old],
      (data) {
        final named = [
          for (final column in const ['voids', 'supersedes'])
            if (gone.contains(data[column])) column,
        ];
        return named.isEmpty ? null : {...data, for (final c in named) c: kept};
      },
    );
  }

  /// JSON from the server as SQLite stores it (TX16): numbers and text as
  /// they are, anything else (a JSON object sent as one) as JSON text.
  static Object? _sqlValue(Object? v) => switch (v) {
    null || String() || num() => v,
    bool b => b ? 1 : 0,
    _ => jsonEncode(v),
  };

  /// The rows of [itemId] read through access the person no longer has
  /// (TX80): every [Table.readThroughAccess] table.
  Future<Set<String>> _dropReceived(SqlRunner tx, String itemId) async {
    final dropped = <String>{};
    for (final t in tendSchema.tables) {
      if (!t.readThroughAccess) continue;
      await tx.execute('DELETE FROM ${t.name} WHERE ${t.itemColumn} = ?', [
        itemId,
      ]);
      dropped.add(t.name);
    }
    return dropped;
  }

  /// The item is purged on the server (TX76), or this person may no longer
  /// read it (TX80): it and all its rows go from every table, with its
  /// unsent changes, which the server would refuse. A purge also writes the
  /// audit line (TX24).
  Future<Set<String>> _forgetItem(
    SqlRunner tx,
    String itemId, {
    required bool purged,
    required Set<String> unsent,
  }) async {
    // Its queued changes go with it: their keys leave [unsent] too.
    final queued = await tx.getAll(
      'SELECT DISTINCT table_name, row_id FROM sync_outbox WHERE item_id = ?',
      [itemId],
    );
    final removed = await deleteItemRows(tx, itemId);
    unsent.removeAll([
      for (final r in queued) '${r['table_name']}/${r['row_id']}',
    ]);
    if (purged && removed.containsKey('items')) {
      await appendPurgeRecord(
        tx,
        PurgeRecord(itemId: itemId, at: _clock().toUtc(), removed: removed),
      );
    }
    return removed.keys.toSet();
  }
}
