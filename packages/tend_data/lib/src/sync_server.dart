import 'dart:convert';

import 'outbox.dart';

/// The most changes one push may carry: the server's `push_changes` refuses
/// more (22023, supabase/migrations/20261207000500_push_pull.sql). The fake
/// server and `SyncTuning` both hold to it (TX73, QS56).
const maxPushChanges = 500;

/// The most changes one pull page brings: the server's `pull` gives no more
/// (9.4).
const maxPullChanges = 1000;

/// The server as the phone's sync engine sees it (tech spec 9.3 and 9.4):
/// two calls, made as the signed-in person. The real one calls the `push`
/// and `pull` Postgres functions through Supabase; `FakeSyncServer`
/// (`package:tend_data/testing.dart`) keeps the same contract in memory.
abstract interface class SyncServer {
  /// Applies the changes of one local transaction, in order, all or none
  /// (9.3), at most [maxPushChanges] at a time. A repeat of changes already applied is harmless. Throws
  /// [SyncError] when the server refuses or cannot be reached.
  Future<void> push(List<PushChange> changes);

  /// The next page of what changed since [cursor] (9.4), or everything when
  /// [cursor] is null: at most [limit] changes (1 to [maxPullChanges]).
  /// Throws [SyncError].
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges});
}

/// One change sent by [SyncServer.push]: an outbox row as the server reads
/// it.
class PushChange {
  const PushChange({
    required this.table,
    required this.rowId,
    required this.op,
    this.data,
  });

  factory PushChange.of(OutboxChange c) =>
      PushChange(table: c.table, rowId: c.rowId, op: c.op, data: c.data);

  factory PushChange.fromJson(Map<String, Object?> j) => PushChange(
    table: j['table'] as String,
    rowId: j['id'] as String,
    op: OutboxOp.values.byName(j['op'] as String),
    data: (j['data'] as Map?)?.cast<String, Object?>(),
  );

  final String table;
  final String rowId;
  final OutboxOp op;
  final Map<String, Object?>? data;

  Map<String, Object?> toJson() => {
    'table': table,
    'id': rowId,
    'op': op.name,
    'data': data,
  };

  @override
  String toString() => 'PushChange(${op.name} $table/$rowId)';
}

/// What a sync call can fail with.
enum SyncErrorKind {
  /// Worth trying again later: no network, a timeout, a busy server, an
  /// expired session (TX85).
  transient,

  /// The server refused the change; trying again will not help (TX85).
  refused,
}

class SyncError implements Exception {
  const SyncError(this.kind, this.message, {this.code, this.changeIndex});

  /// The server refused: [code] is the SQLSTATE, [changeIndex] the change
  /// of the push that was refused, if known.
  const SyncError.refused(this.message, {required this.code, this.changeIndex})
    : kind = SyncErrorKind.refused;

  const SyncError.transient(this.message, {this.code})
    : kind = SyncErrorKind.transient,
      changeIndex = null;

  final SyncErrorKind kind;
  final String message;
  final String? code;
  final int? changeIndex;

  @override
  String toString() =>
      'SyncError(${kind.name}${code == null ? '' : ' $code'}: $message)';
}

/// One page of [SyncServer.pull].
class PullPage {
  const PullPage({
    required this.changes,
    required this.cursor,
    required this.done,
    this.reset = false,
  });

  /// The phone's cursor is older than the removals the server keeps: it
  /// must clear what it holds from the server and pull everything again
  /// (9.4, retention and reset). Nothing else is set.
  const PullPage.reset()
    : changes = const [],
      cursor = null,
      done = true,
      reset = true;

  factory PullPage.fromJson(Map<String, Object?> j) => j['reset'] == true
      ? const PullPage.reset()
      : PullPage(
          changes: [
            for (final c in j['changes'] as List)
              PulledChange.fromJson((c as Map).cast<String, Object?>()),
          ],
          cursor: j['cursor'] as String?,
          done: j['done'] as bool,
        );

  /// To apply in this order, in one local transaction (TX68).
  final List<PulledChange> changes;

  /// To save with this page, and to send with the next pull. Opaque.
  final String? cursor;

  /// No more pages until something changes on the server.
  final bool done;
  final bool reset;

  Map<String, Object?> toJson() => reset
      ? {'reset': true}
      : {
          'changes': [for (final c in changes) c.toJson()],
          'cursor': cursor,
          'done': done,
        };
}

/// One change in a [PullPage]: a row to store, or a removal to apply.
sealed class PulledChange {
  const PulledChange();

  factory PulledChange.fromJson(Map<String, Object?> j) => j['remove'] == true
      ? PulledRemoval(
          table: j['table'] as String,
          rowId: j['id'] as String,
          itemId: j['item_id'] as String?,
        )
      : PulledRow(
          table: j['table'] as String,
          row: (j['row'] as Map).cast<String, Object?>(),
        );

  /// The local table it applies to.
  String get table;
  Map<String, Object?> toJson();
}

/// A row to store (insert or replace by id) in the local [table], with the
/// local column names and TX14 text.
class PulledRow extends PulledChange {
  const PulledRow({required this.table, required this.row});

  @override
  final String table;
  final Map<String, Object?> row;

  String get id => row['id'] as String;

  @override
  Map<String, Object?> toJson() => {'table': table, 'row': row};

  @override
  String toString() => 'PulledRow($table/$id)';
}

/// A removal (9.4, TX76, TX80):
///
/// - a row of a local [table]: delete it;
/// - `item_access`: the person may no longer read [itemId]; forget the item
///   and all its rows in every table, with its unsent changes;
/// - [itemPurged]: the item [itemId] is purged; delete it and all its rows
///   everywhere.
class PulledRemoval extends PulledChange {
  const PulledRemoval({required this.table, required this.rowId, this.itemId});

  /// The [table] of a purge removal.
  static const itemPurged = 'item_purged';

  @override
  final String table;
  final String rowId;
  final String? itemId;

  @override
  Map<String, Object?> toJson() => {
    'remove': true,
    'table': table,
    'id': rowId,
    'item_id': itemId,
  };

  @override
  String toString() => 'PulledRemoval($table/$rowId)';
}

/// Encodes a cursor for [PullPage.cursor]: JSON, so it can be stored as text
/// and read by either server.
String encodeCursor(Map<String, Object?> c) => jsonEncode(c);

Map<String, Object?> decodeCursor(String c) =>
    (jsonDecode(c) as Map).cast<String, Object?>();
