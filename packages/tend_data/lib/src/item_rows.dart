import 'database.dart';
import 'scheduled_notifications.dart';
import 'schema.dart';

/// Deletes the item [itemId] and every row that belongs to it: each table
/// with an `item_id` column, received tables and local caches included, the
/// item's own row (`items` or `partner_items`), and its unsent changes.
///
/// The one meaning of "this item is gone", shared by a purge (L3) and by
/// sync forgetting an item (TX76, TX80), so a table added to the schema is
/// covered by both. Returns how many rows went from each table; tables with
/// none are left out.
///
/// What the phone was told to schedule stays ([scheduledTable]): it is the
/// only record of reminders Android still holds, and the next plan cancels
/// them by it (TX40).
Future<Map<String, int>> deleteItemRows(SqlRunner tx, String itemId) async {
  final removed = <String, int>{};
  Future<void> wipe(String table, String column) async {
    final rows = await tx.getAll(
      'SELECT COUNT(*) AS n FROM $table WHERE $column = ?',
      [itemId],
    );
    final n = rows.single['n']! as int;
    if (n == 0) return;
    removed[table] = n;
    await tx.execute('DELETE FROM $table WHERE $column = ?', [itemId]);
  }

  for (final t in tendSchema.tables) {
    // The outbox is not the item's data; its rows go below, uncounted.
    if (t.name == 'sync_outbox' || t.name == scheduledTable) continue;
    if (t.columns.any((c) => c.name == 'item_id')) {
      await wipe(t.name, 'item_id');
    }
  }
  await wipe('items', 'id');
  await wipe('partner_items', 'id');
  await tx.execute('DELETE FROM sync_outbox WHERE item_id = ?', [itemId]);
  return removed;
}
