import 'package:tend_domain/tend_domain.dart';

import 'database.dart';
import 'item_rows.dart';
import 'local_state.dart';
import 'table_writes.dart';
import 'violation.dart';

/// Purging an item (L3, TX23, TX24): the only way history is destroyed.

/// Deletes the item [itemId] and everything that belongs to it in [tx], for
/// the person [userId]. On a shared item only its creator may purge it.
/// Asks the server to purge it too, through [openOutbox] (TX81), and leaves
/// an audit line with no content, timed by [clock] (TX24).
Future<PurgeRecord> purgeItem(
  SqlRunner tx,
  String itemId, {
  required String userId,
  required OpenOutbox openOutbox,
  required DateTime Function() clock,
}) async {
  final items = await tx.getAll('SELECT * FROM items WHERE id = ?', [itemId]);
  if (items.isEmpty) {
    violate('L3', 'There is no such item to purge.');
  }
  final item = Item.fromRow(items.single);
  if (item.mode != ItemMode.justMe && item.createdBy != userId) {
    violate('L3', 'Only the person who made a shared item can purge it.');
  }

  // Every row of the item, received and cached ones too, and its unsent
  // changes, which would only be refused now.
  final removed = await deleteItemRows(tx, itemId);

  // Sync (TX81): the server is asked to purge it too. An item the server
  // never had is already purged there (9.3).
  final out = await openOutbox(tx);
  if (out != null) {
    await out.call(
      'purge_item',
      {'p_item_id': itemId},
      table: 'items',
      rowId: itemId,
      itemId: itemId,
    );
  }

  final record = PurgeRecord(
    itemId: itemId,
    at: clock().toUtc(),
    removed: removed,
  );
  await appendPurgeRecord(tx, record);
  return record;
}
