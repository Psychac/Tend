import 'dart:math' as math;

import 'database.dart';
import 'outbox.dart';
import 'sync_lease.dart';
import 'sync_server.dart';

/// Sends the outbox to the server, a local transaction at a time, and keeps
/// track of what the server refused (9.3, TX46, TX72 to TX74, TX85).
class OutboxUpload {
  OutboxUpload(this.db, this.server, this.lease, {required this.maxPushSize});

  final TendDatabase db;
  final SyncServer server;

  /// Renewed with each acknowledgement.
  final SyncLease lease;

  /// The most changes sent in one push; a bigger transaction is split.
  final int maxPushSize;

  /// Pushes every waiting transaction, oldest first. Returns how many the
  /// server acknowledged, and what stopped it early, if anything: the
  /// server could not be reached, or refused a transaction for the first
  /// time, so the order is kept and the next round tries again (TX72,
  /// TX85). The count holds either way.
  Future<({int pushed, SyncError? stoppedBy})> pushAll() async {
    var pushed = 0;
    while (true) {
      final batch = await _nextTransaction();
      if (batch.isEmpty) return (pushed: pushed, stoppedBy: null);
      for (var start = 0; start < batch.length; start += maxPushSize) {
        final part = batch.sublist(
          start,
          math.min(start + maxPushSize, batch.length),
        );
        try {
          await server.push([for (final c in part) PushChange.of(c)]);
        } on SyncError catch (e) {
          if (e.kind == SyncErrorKind.transient) {
            return (pushed: pushed, stoppedBy: e);
          }
          // Refused: the rest of this transaction is not sent either.
          final rest = batch.sublist(start);
          if (await _refused(rest, e)) return (pushed: pushed, stoppedBy: e);
          break; // quarantined: go on with the next transaction
        }
        await _acknowledge(part);
        if (start + part.length == batch.length) pushed++;
      }
    }
  }

  /// The oldest waiting transaction's changes, in order.
  Future<List<OutboxChange>> _nextTransaction() async {
    final first = await db.getAll(
      'SELECT tx_id FROM sync_outbox WHERE state = ? ORDER BY seq LIMIT 1',
      [OutboxState.pending.name],
    );
    if (first.isEmpty) return const [];
    return [
      for (final row in await db.getAll(
        'SELECT * FROM sync_outbox WHERE tx_id = ? AND state = ? ORDER BY seq',
        [first.single['tx_id'], OutboxState.pending.name],
      ))
        OutboxChange.fromRow(row),
    ];
  }

  /// The server acknowledged [changes]: they are no longer waiting (TX74).
  Future<void> _acknowledge(List<OutboxChange> changes) =>
      db.transaction((tx) async {
        // [changes] are one transaction's waiting rows in order: a seq range.
        await tx.execute(
          'DELETE FROM sync_outbox WHERE tx_id = ? AND state = ? '
          'AND seq BETWEEN ? AND ?',
          [
            changes.first.txId,
            OutboxState.pending.name,
            changes.first.seq,
            changes.last.seq,
          ],
        );
        await lease.renew(tx);
      });

  /// Records a refusal of [changes]. The first time, they stay waiting and
  /// the round stops (returns true: rethrow); the second time, they are
  /// quarantined and later transactions go ahead (TX85).
  Future<bool> _refused(List<OutboxChange> changes, SyncError e) =>
      db.transaction((tx) async {
        final again = changes.any((c) => c.attempts >= 1);
        // [changes] are the rest of one transaction's waiting rows.
        await tx.execute(
          'UPDATE sync_outbox SET attempts = attempts + 1, last_error = ?, '
          'state = ? WHERE tx_id = ? AND state = ? AND seq >= ?',
          [
            e.toString(),
            again ? OutboxState.quarantined.name : OutboxState.pending.name,
            changes.first.txId,
            OutboxState.pending.name,
            changes.first.seq,
          ],
        );
        // Taken over meanwhile: the new holder counts this refusal, not us
        // (QS66); the throw rolls back the update above.
        await lease.renew(tx);
        return !again;
      });

  /// How many changes wait to be sent, and how many were refused for good.
  Future<({int pending, int quarantined})> counts() async {
    final rows = await db.getAll(
      'SELECT state, COUNT(*) AS n FROM sync_outbox GROUP BY state',
    );
    final n = {for (final r in rows) r['state']: r['n'] as int};
    return (
      pending: n[OutboxState.pending.name] ?? 0,
      quarantined: n[OutboxState.quarantined.name] ?? 0,
    );
  }

  /// The changes the server refused for good, oldest first (TX85).
  Future<List<OutboxChange>> quarantined() async => [
    for (final row in await db.getAll(
      'SELECT * FROM sync_outbox WHERE state = ? ORDER BY seq',
      [OutboxState.quarantined.name],
    ))
      OutboxChange.fromRow(row),
  ];

  /// "Try again": the refused changes wait to be sent again, in their old
  /// place in the order.
  Future<void> retryQuarantined() => db.execute(
    'UPDATE sync_outbox SET state = ?, attempts = 0 WHERE state = ?',
    [OutboxState.pending.name, OutboxState.quarantined.name],
  );

  /// "Keep on this phone only": the refused changes are never sent. The
  /// local data stays as it is (TX85).
  ///
  /// They stay in the outbox as [OutboxState.kept], so the rows still count
  /// as changed here: a pulled copy does not replace them and a reset does
  /// not sweep them away (TX69, QS26).
  Future<void> keepQuarantinedLocal() => db.execute(
    'UPDATE sync_outbox SET state = ? WHERE state = ?',
    [OutboxState.kept.name, OutboxState.quarantined.name],
  );
}
