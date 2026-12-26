import 'dart:convert';

import 'package:tend_domain/tend_domain.dart' show formatInstant;

import 'database.dart';
import 'local_state.dart';

/// What an outbox row asks the server to do (tech spec 9.3).
enum OutboxOp {
  /// A new row, every column (`data` is the whole row).
  put,

  /// Only the columns that changed (`data` is those columns).
  patch,

  /// Remove the row (last-write-wins tables only).
  delete,

  /// Call a server function (`data` is `{"fn": name, "args": {...}}`).
  call,
}

enum OutboxState {
  /// Waiting to be sent, or being sent.
  pending,

  /// Refused by the server for good; kept and shown, never sent again on its
  /// own (TX85).
  quarantined,

  /// Refused, and the person chose "Keep on this phone only" (TX85): never
  /// sent, not counted or shown, but still a local change, so a pull does
  /// not replace the row and a reset does not sweep it away (TX69, QS26).
  /// A new change to the same row replaces it and is sent as usual.
  kept,
}

/// The local-state key that holds the signed-in account. While it is set,
/// changes are recorded in the outbox (TX70).
const accountIdKey = 'account_id';

/// What signing in did to this phone's data (9.9, TX49, TX86).
enum AccountMove {
  /// The data became the account's and is queued to upload.
  moved,

  /// The phone already held this account's data; sync carries on.
  alreadyThis,
}

/// One unsent change (tech spec 9.2, TX46, TX47).
class OutboxChange {
  const OutboxChange({
    required this.seq,
    required this.txId,
    required this.table,
    required this.rowId,
    required this.op,
    required this.data,
    required this.itemId,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
    this.state = OutboxState.pending,
  });

  factory OutboxChange.fromRow(Map<String, Object?> row) => OutboxChange(
    seq: row['seq'] as int,
    txId: row['tx_id'] as String,
    table: row['table_name'] as String,
    rowId: row['row_id'] as String,
    op: OutboxOp.values.byName(row['op'] as String),
    data: row['data'] == null
        ? null
        : (jsonDecode(row['data'] as String) as Map).cast<String, Object?>(),
    itemId: row['item_id'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String),
    attempts: row['attempts'] as int,
    lastError: row['last_error'] as String?,
    state: OutboxState.values.byName(row['state'] as String),
  );

  /// Order of recording: changes are sent in this order (TX72).
  final int seq;

  /// The local transaction this change was made in; one `push` sends one
  /// transaction (TX46).
  final String txId;
  final String table;
  final String rowId;
  final OutboxOp op;
  final Map<String, Object?>? data;

  /// The item the row belongs to, if any: a purge drops the item's unsent
  /// changes.
  final String? itemId;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;
  final OutboxState state;

  @override
  String toString() => 'OutboxChange($seq, $op $table/$rowId)';
}

/// Records the changes of one store transaction in `sync_outbox`, in the same
/// transaction as the changes themselves (TX81). Made by [open], which gives
/// none while signed out (TX70).
class OutboxWriter {
  OutboxWriter._(this._tx, this.txId, this._seq, this._now);

  /// A writer for the transaction [tx], or null when no account is signed
  /// in. [txId] names the transaction; [now] stamps its changes.
  static Future<OutboxWriter?> open(
    SqlRunner tx, {
    required String txId,
    required DateTime now,
  }) async {
    if (await readLocalState(tx, accountIdKey) == null) return null;
    final last = await tx.getAll(
      'SELECT COALESCE(MAX(seq), 0) AS seq FROM sync_outbox',
    );
    return OutboxWriter._(tx, txId, last.single['seq'] as int, now);
  }

  final SqlRunner _tx;
  final String txId;
  int _seq;
  final DateTime _now;

  /// The item [row] of [table] belongs to.
  static String? itemOf(String table, Map<String, Object?> row) =>
      table == 'items' ? row['id'] as String? : row['item_id'] as String?;

  Future<void> put(String table, Map<String, Object?> row) =>
      _add(table, row['id'] as String, OutboxOp.put, row, itemOf(table, row));

  /// Records the columns of [changed] (without `id`) for the row [id].
  Future<void> patch(
    String table,
    String id,
    Map<String, Object?> changed, {
    String? itemId,
  }) => _add(table, id, OutboxOp.patch, changed, itemId);

  Future<void> delete(String table, String id, {String? itemId}) =>
      _add(table, id, OutboxOp.delete, null, itemId);

  /// A server function call, recorded against [table] and [rowId] (for a
  /// purge, the item).
  Future<void> call(
    String fn,
    Map<String, Object?> args, {
    required String table,
    required String rowId,
    String? itemId,
  }) => _add(table, rowId, OutboxOp.call, {'fn': fn, 'args': args}, itemId);

  Future<void> _add(
    String table,
    String rowId,
    OutboxOp op,
    Map<String, Object?>? data,
    String? itemId,
  ) async {
    _seq++;
    // A change made again after "Keep on this phone only": this one is
    // sent, and the row stops being kept (QS26). The server never had the
    // kept changes, so a patch carries them too (QS65): over a kept put it
    // becomes a put of the whole row, or a patch would match nothing there.
    final kept = await _tx.getAll(
      'SELECT op, data FROM sync_outbox WHERE table_name = ? AND row_id = ? '
      'AND state = ? ORDER BY seq',
      [table, rowId, OutboxState.kept.name],
    );
    if (kept.isNotEmpty) {
      if (op == OutboxOp.patch) {
        (op, data) = _withKept(kept, data ?? const {});
      }
      await _tx.execute(
        'DELETE FROM sync_outbox WHERE table_name = ? AND row_id = ? '
        'AND state = ?',
        [table, rowId, OutboxState.kept.name],
      );
    }
    await _tx.execute(
      'INSERT INTO sync_outbox (id, seq, tx_id, table_name, row_id, op, data, '
      'item_id, created_at, attempts, last_error, state) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, NULL, ?)',
      [
        '$_seq',
        _seq,
        txId,
        table,
        rowId,
        op.name,
        data == null ? null : jsonEncode(data),
        itemId,
        formatInstant(_now),
        OutboxState.pending.name,
      ],
    );
  }
}

/// A patch of [changed] made over the [kept] changes of the same row,
/// oldest first: a put of the kept row with [changed] on top when one of
/// them was a put, else one patch of all their columns. A kept delete or
/// call starts over: what came before it is gone (QS65).
(OutboxOp, Map<String, Object?>) _withKept(
  List<Map<String, Object?>> kept,
  Map<String, Object?> changed,
) {
  Map<String, Object?>? row;
  var whole = false;
  for (final k in kept) {
    final op = OutboxOp.values.byName(k['op']! as String);
    final data = k['data'] == null
        ? const <String, Object?>{}
        : (jsonDecode(k['data']! as String) as Map).cast<String, Object?>();
    switch (op) {
      case OutboxOp.put:
        row = {...data};
        whole = true;
      case OutboxOp.patch:
        row = {...?row, ...data};
      case OutboxOp.delete || OutboxOp.call:
        row = null;
        whole = false;
    }
  }
  if (row == null) return (OutboxOp.patch, changed);
  return (whole ? OutboxOp.put : OutboxOp.patch, {...row, ...changed});
}

/// Rewrites the data of queued entry uploads: [change] gets each one's
/// data and returns the new data, or null to leave it. With [resend] a
/// rewritten upload goes back to pending, to be sent again. Queued uploads
/// are the one place an entry's stored row is rewritten (TX12): a sync
/// replace (9.4) and the device-id migration use this.
Future<void> rewriteQueuedEntries(
  SqlRunner tx,
  Map<String, Object?>? Function(Map<String, Object?> data) change, {
  bool resend = false,
  String? where,
  List<Object?> args = const [],
}) async {
  // [where] narrows the rows in SQL (on `data`, with json_extract), so
  // only those that may change are decoded (QS102).
  for (final row in await tx.getAll(
    "SELECT seq, data FROM sync_outbox WHERE table_name = 'entries' "
    'AND data IS NOT NULL${where == null ? '' : ' AND ($where)'}',
    args,
  )) {
    final data = jsonDecode(row['data'] as String);
    if (data is! Map<String, Object?>) continue;
    final next = change(data);
    if (next == null) continue;
    await tx.execute(
      resend
          // A kept change stays kept (QS26): only its data follows.
          ? 'UPDATE sync_outbox SET data = ?, attempts = 0, last_error = NULL, '
                "state = CASE WHEN state = 'kept' THEN state ELSE ? END "
                'WHERE seq = ?'
          : 'UPDATE sync_outbox SET data = ? WHERE seq = ?',
      [jsonEncode(next), if (resend) OutboxState.pending.name, row['seq']],
    );
  }
}
