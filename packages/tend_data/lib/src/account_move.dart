import 'package:tend_domain/tend_domain.dart';

import 'backup_tables.dart';
import 'database.dart';
import 'local_state.dart';
import 'opening.dart';
import 'outbox.dart';
import 'reads.dart';
import 'scheduled_notifications.dart';
import 'schema.dart';
import 'table_writes.dart';
import 'violation.dart';

/// Moving this phone's data to an account on signing in (9.9, TX49, TX86),
/// and erasing it all, the way out when it holds another account's data.

/// Makes the data in [tx] [accountId]'s; see `TendDataStore.moveToAccount`
/// for the three cases. [openOutbox] is called once the account is
/// recorded, so every row is queued to upload: first what belongs to no item,
/// then each item on its own, so one the server refuses (an old backup can
/// hold someone else's) keeps back nothing but itself (TX49, TX85).
Future<AccountMove> moveToAccount(
  SqlRunner tx,
  String accountId, {
  required OpenOutbox openOutbox,
}) async {
  final held = await readLocalState(tx, accountIdKey);
  if (held == accountId) return AccountMove.alreadyThis;
  if (held != null) {
    violate(
      'TX86',
      'This phone holds another account\'s data. Export it, then erase '
          'this phone\'s data, to sign in as someone else.',
    );
  }

  for (final t in tendSchema.tables) {
    if (t.personColumn case final column?) {
      await tx.execute('UPDATE ${t.name} SET $column = ?', [accountId]);
    }
  }
  await _moveSettingIds(tx, accountId);
  // Safe to drop (TX13), and computed for the old id.
  await tx.execute('DELETE FROM period_cache');

  await writeLocalState(tx, accountIdKey, accountId);
  final all = await readBackup(tx);
  // By item, null for none; within one, parents first.
  final queued = <String?, List<(String, Map<String, Object?>)>>{null: []};
  void queue(String table, Map<String, Object?> row) =>
      (queued[OutboxWriter.itemOf(table, row)] ??= []).add((table, row));
  for (final t in backupTables) {
    final rows = t.name == 'entries' ? namedFirst(all.entries) : t.of(all);
    for (final r in rows) {
      queue(t.name, t.toRow(r));
    }
    if (t.name == 'items') {
      for (final i in all.items) {
        for (final tag in i.tags) {
          queue('item_tags', itemTagRow(i.id, tag));
        }
      }
    }
  }
  for (final rows in queued.values) {
    if (rows.isEmpty) continue;
    final out = (await openOutbox(tx))!;
    for (final (table, row) in rows) {
      await out.put(table, row);
    }
  }
  return AccountMove.moved;
}

/// Settings ids are `<user_id>:<key>` (4.2), so they move too. Should two
/// people's settings be here (a restored backup), the newest per key stays.
Future<void> _moveSettingIds(SqlRunner tx, String accountId) async {
  final newest = <String, Map<String, Object?>>{};
  for (final row in await tx.getAll(
    'SELECT * FROM settings ORDER BY updated_at, id',
  )) {
    newest[row['key'] as String] = row;
  }
  await tx.execute('DELETE FROM settings');
  for (final row in newest.values) {
    await insertRow(tx, 'settings', {...row, 'id': '$accountId:${row['key']}'});
  }
}

/// [entries] in recording order, with every entry after any entry it voids
/// or supersedes, so the server has what each one names (9.9).
List<Entry> namedFirst(List<Entry> entries) {
  final byId = {for (final e in entries) e.id: e};
  final done = <String>{};
  final order = <Entry>[];
  void add(Entry e) {
    if (!done.add(e.id)) return;
    for (final named in [e.voids, e.supersedes]) {
      final n = byId[named];
      if (n != null) add(n);
    }
    order.add(e);
  }

  entries.forEach(add);
  return order;
}

/// Erases every table in [tx], its account included, keeping only the
/// device id and data version: the way out of TX86, after an export. The
/// record of what is scheduled goes with the next plan, which cancels it all
/// (TX40).
Future<void> eraseAll(SqlRunner tx) async {
  for (final t in tendSchema.tables) {
    if (t.name == 'local_state' || t.name == scheduledTable) continue;
    await tx.execute('DELETE FROM ${t.name}');
  }
  await tx.execute('DELETE FROM local_state WHERE id NOT IN (?, ?)', [
    deviceIdKey,
    dataVersionKey,
  ]);
}
