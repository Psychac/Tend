import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'database.dart';
import 'item_rows.dart';
import 'local_state.dart';
import 'outbox.dart';
import 'schema.dart';
import 'schema_types.dart';
import 'sync_server.dart';

/// Where sync stands, for the UI (TX48). Solo use never depends on it.
enum SyncState {
  /// No account is signed in: nothing syncs (TX70).
  off,

  /// The last round could not reach the server; it will try again.
  offline,

  /// A round is under way.
  syncing,

  /// Everything is sent and everything is here.
  upToDate,

  /// Some changes were refused by the server and are kept on this phone
  /// (TX85), or a pull could not be applied.
  needsAttention,
}

class SyncStatus {
  const SyncStatus(
    this.state, {
    this.pending = 0,
    this.quarantined = 0,
    this.error,
  });

  final SyncState state;

  /// Changes waiting to be sent.
  final int pending;

  /// Changes the server refused for good (TX85).
  final int quarantined;

  /// What went wrong last, for a diagnostic line. Never shown as is.
  final String? error;

  @override
  String toString() =>
      'SyncStatus(${state.name}, pending $pending, '
      'quarantined $quarantined${error == null ? '' : ', $error'})';
}

/// What one call to [SyncEngine.sync] did.
class SyncResult {
  const SyncResult(
    this.status, {
    this.pushed = 0,
    this.pulled = 0,
    this.retryAfter,
    this.skipped = false,
  });

  final SyncStatus status;

  /// Local transactions the server acknowledged.
  final int pushed;

  /// Rows and removals applied.
  final int pulled;

  /// When the caller should try again after a failure (TX85), or null.
  final Duration? retryAfter;

  /// Another isolate holds the lease; it was asked to run again (TX84).
  final bool skipped;
}

/// The sync engine's numbers, in one place (tech spec 9.3).
class SyncTuning {
  const SyncTuning({
    this.maxPushSize = 500,
    this.leaseFor = const Duration(seconds: 60),
    this.maxRounds = 5,
    this.firstBackoff = const Duration(seconds: 2),
    this.maxBackoff = const Duration(minutes: 5),
    this.refusedRetry = const Duration(seconds: 2),
  });

  /// The most changes one push carries (TX73).
  final int maxPushSize;

  /// How long a round's lease holds before another isolate may take it
  /// (TX84).
  final Duration leaseFor;

  /// Push-and-pull rounds in one call, while more is asked for.
  final int maxRounds;

  /// The wait after the first failed round offline; it doubles each time,
  /// up to [maxBackoff] (TX85).
  final Duration firstBackoff;
  final Duration maxBackoff;

  /// The wait before trying again after a first refusal (TX85).
  final Duration refusedRetry;

  /// The wait after [failures] failed rounds in a row (1 or more).
  Duration backoff(int failures) {
    final wait = firstBackoff * (1 << (failures - 1));
    return wait > maxBackoff ? maxBackoff : wait;
  }
}

/// The phone's side of sync (tech spec 9.1 to 9.7): it uploads the outbox
/// with [SyncServer.push] and applies [SyncServer.pull] pages to the local
/// tables.
///
/// One engine per isolate. Isolates share the database, so a round first
/// takes the lease in `local_state` (TX84).
class SyncEngine {
  SyncEngine(
    this.db,
    this.server, {
    required this.owner,
    DateTime Function()? clock,
    this.tuning = const SyncTuning(),
    this.beforeRound,
    void Function(String line)? onDiagnostic,
  }) : _diagnostic = onDiagnostic ?? _ignore,
       _clock = clock ?? DateTime.now;

  final TendDatabase db;
  final SyncServer server;

  /// Names this engine in the lease: unique per isolate.
  final String owner;
  final DateTime Function() _clock;

  /// The engine's numbers: push size, lease, rounds and backoff.
  final SyncTuning tuning;

  /// Takes diagnostic lines: no content, only what happened (TX55).
  final void Function(String line) _diagnostic;
  static void _ignore(String line) {}

  /// Runs once per call to [sync], holding the lease, before anything is
  /// sent: where the app loads and refreshes the session, so only one
  /// isolate ever spends a refresh token (9.9). A [SyncError] it throws ends
  /// the call as a failed round.
  final Future<void> Function()? beforeRound;

  static const cursorKey = 'sync_cursor';
  static const leaseKey = 'sync_lease';
  static const requestedKey = 'sync_requested';

  /// How many rounds in a row failed to reach the server: the backoff.
  int _failures = 0;

  final _changes = StreamController<Set<String>>.broadcast();
  final _status = StreamController<SyncStatus>.broadcast();
  SyncStatus _last = const SyncStatus(SyncState.off);

  /// The tables a pull changed, after each page that changed any (TX83).
  /// The app reloads on these.
  Stream<Set<String>> get changes => _changes.stream;

  /// Every change of status (TX48).
  Stream<SyncStatus> get statuses => _status.stream;
  SyncStatus get status => _last;

  void _report(SyncStatus s) {
    _last = s;
    _status.add(s);
  }

  Future<void> dispose() async {
    await _changes.close();
    await _status.close();
  }

  // ---- Rounds (9.6) ------------------------------------------------------

  /// Runs sync rounds: pushes everything waiting, then pulls until done
  /// (9.6), again while another isolate asked for one meanwhile. Never
  /// throws: failures are in the result, and anything unexpected (a
  /// database error, a malformed page) is a needs-attention result that
  /// backs off like an offline round (QS22).
  ///
  /// Safe to call while a call is running (QS20): the second joins it and
  /// asks for one more round, so what it was called for is sent too.
  Future<SyncResult> sync() async {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    final run = _guarded();
    _running = run;
    final result = await run;
    _running = null;
    // Asked for after the last round had already decided to stop. A failed
    // round has its retry time, which covers the request; running at once
    // would skip the backoff.
    if (_again) {
      _again = false;
      if (result.retryAfter == null) unawaited(sync());
    }
    return result;
  }

  Future<SyncResult>? _running;

  /// A call to [sync] came while one was running.
  bool _again = false;

  /// [_sync], with any throw turned into a result.
  Future<SyncResult> _guarded() async {
    try {
      return await _sync();
    } catch (e) {
      _failures = math.min(_failures + 1, 30);
      var status = SyncStatus(SyncState.needsAttention, error: '$e');
      try {
        final counts = await _counted(SyncState.needsAttention);
        status = SyncStatus(
          SyncState.needsAttention,
          pending: counts.pending,
          quarantined: counts.quarantined,
          error: '$e',
        );
      } catch (_) {
        // The database itself failed: report without counts.
      }
      _report(status);
      return SyncResult(status, retryAfter: tuning.backoff(_failures));
    }
  }

  Future<SyncResult> _sync() async {
    if (await readLocalState(db, accountIdKey) == null) {
      const off = SyncStatus(SyncState.off);
      _report(off);
      return const SyncResult(off);
    }
    if (!await _takeLease()) {
      return SyncResult(_last, skipped: true);
    }
    _pushed = 0;
    var pulled = 0;
    SyncError? failure;
    String? brokenPull;
    try {
      try {
        await beforeRound?.call();
        // A token refresh can be slow (QS23).
        if (beforeRound != null) await _renewLeaseNow();
      } on SyncError catch (e) {
        failure = e;
      }
      for (
        var round = 0;
        failure == null && round < tuning.maxRounds;
        round++
      ) {
        _report(await _counted(SyncState.syncing));
        try {
          try {
            await _pushAll();
          } on SyncError catch (e) {
            if (e.kind == SyncErrorKind.transient) rethrow;
            // Refused: uploads wait, but the pull goes on, since it may
            // resolve the refusal (TX85).
            failure = e;
          }
          pulled += await _pullAll();
          if (failure != null) break;
        } on SyncError catch (e) {
          failure = e;
          break;
        } on _BrokenPage catch (e) {
          brokenPull = e.message;
          break;
        }
        final again = _again;
        _again = false;
        if (!again && !await _takeRequest()) break;
      }
    } finally {
      await _releaseLease();
    }

    // Offline: back off, doubling (TX85). Refused for the first time: try
    // once more soon, when a second refusal quarantines it.
    final offline = failure?.kind == SyncErrorKind.transient;
    _failures = offline ? math.min(_failures + 1, 30) : 0;
    final retryAfter = offline
        ? tuning.backoff(_failures)
        : failure != null
        ? tuning.refusedRetry
        : null;
    final counts = await _counted(SyncState.upToDate);
    final state = offline
        ? SyncState.offline
        : counts.quarantined > 0 || brokenPull != null
        ? SyncState.needsAttention
        : counts.pending > 0
        ? SyncState.offline
        : SyncState.upToDate;
    final status = SyncStatus(
      state,
      pending: counts.pending,
      quarantined: counts.quarantined,
      error: brokenPull ?? failure?.toString(),
    );
    _report(status);
    return SyncResult(
      status,
      pushed: _pushed,
      pulled: pulled,
      retryAfter: retryAfter,
    );
  }

  Future<SyncStatus> _counted(SyncState state) async {
    final rows = await db.getAll(
      'SELECT state, COUNT(*) AS n FROM sync_outbox GROUP BY state',
    );
    final n = {for (final r in rows) r['state']: r['n'] as int};
    return SyncStatus(
      state,
      pending: n[OutboxState.pending.name] ?? 0,
      quarantined: n[OutboxState.quarantined.name] ?? 0,
    );
  }

  // ---- The lease (TX84) --------------------------------------------------

  Future<bool> _takeLease() => db.transaction((tx) async {
    final now = _clock().toUtc();
    final held = await readLocalState(tx, leaseKey);
    if (held != null) {
      final lease = jsonDecode(held) as Map<String, Object?>;
      final until = DateTime.parse(lease['until'] as String);
      if (lease['owner'] != owner && until.isAfter(now)) {
        await writeLocalState(tx, requestedKey, '1');
        return false;
      }
    }
    await _writeLease(tx, now);
    await deleteLocalState(tx, requestedKey);
    return true;
  });

  Future<void> _writeLease(SqlRunner tx, DateTime now) => writeLocalState(
    tx,
    leaseKey,
    jsonEncode({
      'owner': owner,
      'until': now.add(tuning.leaseFor).toIso8601String(),
    }),
  );

  /// Keeps the lease for another [tuning.leaseFor] (each page, TX84). If
  /// another isolate holds it now (this round outlived its lease and was
  /// taken over), throws a transient [SyncError] instead, rolling back the
  /// transaction it is in, so two isolates never push at once (QS23).
  Future<void> _renewLease(SqlRunner tx) async {
    if (!await _holdsLease(tx)) throw _leaseLost;
    await _writeLease(tx, _clock().toUtc());
  }

  /// [_renewLease] in a transaction of its own.
  Future<void> _renewLeaseNow() => db.transaction(_renewLease);

  static const _leaseLost = SyncError.transient(
    'the sync lease was taken over by another isolate',
  );

  /// Whether no other isolate holds the lease: this one does, or it is
  /// free (released, so nobody else is running).
  Future<bool> _holdsLease(SqlRunner tx) async {
    final held = await readLocalState(tx, leaseKey);
    return held == null || (jsonDecode(held) as Map)['owner'] == owner;
  }

  Future<void> _releaseLease() => db.transaction((tx) async {
    final held = await readLocalState(tx, leaseKey);
    if (held != null && (jsonDecode(held) as Map)['owner'] == owner) {
      await deleteLocalState(tx, leaseKey);
    }
  });

  /// Whether another isolate asked for a round while this one ran; clears
  /// the request.
  /// Taken over meanwhile: the request stays for the new holder.
  Future<bool> _takeRequest() => db.transaction((tx) async {
    final asked = await readLocalState(tx, requestedKey) != null;
    if (!asked || !await _holdsLease(tx)) return false;
    await deleteLocalState(tx, requestedKey);
    await _renewLease(tx);
    return true;
  });

  // ---- Upload (9.3, TX46, TX72 to TX74, TX85) ----------------------------

  /// Local transactions acknowledged in this call to [sync].
  int _pushed = 0;

  /// Pushes every waiting transaction, oldest first, counting them in
  /// [_pushed]. Throws [SyncError] when the server cannot be
  /// reached, or when it refuses a transaction for the first time: the
  /// order is kept and the next round tries again (TX72, TX85).
  Future<void> _pushAll() async {
    while (true) {
      final batch = await _nextTransaction();
      if (batch.isEmpty) return;
      for (var start = 0; start < batch.length; start += tuning.maxPushSize) {
        final part = batch.sublist(
          start,
          math.min(start + tuning.maxPushSize, batch.length),
        );
        try {
          await server.push([for (final c in part) PushChange.of(c)]);
        } on SyncError catch (e) {
          if (e.kind == SyncErrorKind.transient) rethrow;
          // Refused: the rest of this transaction is not sent either.
          final rest = batch.sublist(start);
          if (await _refused(rest, e)) rethrow;
          break; // quarantined: go on with the next transaction
        }
        await _acknowledge(part);
        if (start + part.length == batch.length) _pushed++;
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
        for (final c in changes) {
          await tx.execute('DELETE FROM sync_outbox WHERE seq = ?', [c.seq]);
        }
        await _renewLease(tx);
      });

  /// Records a refusal of [changes]. The first time, they stay waiting and
  /// the round stops (returns true: rethrow); the second time, they are
  /// quarantined and later transactions go ahead (TX85).
  Future<bool> _refused(List<OutboxChange> changes, SyncError e) =>
      db.transaction((tx) async {
        final again = changes.any((c) => c.attempts >= 1);
        for (final c in changes) {
          await tx.execute(
            'UPDATE sync_outbox SET attempts = attempts + 1, last_error = ?, '
            'state = ? WHERE seq = ?',
            [
              e.toString(),
              again ? OutboxState.quarantined.name : OutboxState.pending.name,
              c.seq,
            ],
          );
        }
        return !again;
      });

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

  // ---- Download (9.4, TX68, TX69, TX78 to TX80) ---------------------------

  /// Pulls pages until done, applying each with its cursor. Returns how
  /// many changes were applied.
  Future<int> _pullAll() async {
    var applied = 0;
    var cursor = await readLocalState(db, cursorKey);
    while (true) {
      final page = await server.pull(cursor);
      if (page.reset) return applied + await _reset();
      applied += page.changes.length;
      await _applyPage(page.changes, page.cursor);
      cursor = page.cursor;
      if (page.done) return applied;
    }
  }

  Future<void> _applyPage(List<PulledChange> changes, String? cursor) async {
    final touched = <String>{};
    try {
      await db.transaction((tx) async {
        final unsent = await _unsentRows(tx);
        for (final c in changes) {
          touched.addAll(await _apply(tx, c, unsent));
        }
        if (cursor != null) await writeLocalState(tx, cursorKey, cursor);
        await _renewLease(tx);
      });
    } on SyncError {
      rethrow;
    } catch (e) {
      throw _BrokenPage('a pulled page could not be applied: $e');
    }
    if (touched.isNotEmpty) _changes.add(touched);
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
        final removed = await _forgetItem(
          tx,
          c.itemId ?? c.rowId,
          purged: true,
        );
        await _reread(tx, unsent);
        return removed;
      case PulledRemoval(table: 'item_access'):
        await tx.execute('DELETE FROM item_access WHERE id = ?', [c.rowId]);
        final itemId = c.itemId ?? c.rowId.split(':').first;
        final removed = await _forgetItem(tx, itemId, purged: false);
        await _reread(tx, unsent);
        return {'item_access', ...removed};
      case PulledRemoval():
        final table = _table(c.table);
        if (table == null) return const {};
        if (table.kind == TableKind.synced && _isUnsent(unsent, c)) {
          return const {}; // the local change wins (TX69)
        }
        await tx.execute('DELETE FROM ${c.table} WHERE id = ?', [c.rowId]);
        return {c.table};
    }
  }

  Table? _table(String name) {
    for (final t in tendSchema.tables) {
      if (t.name == name && t.kind != TableKind.localOnly) return t;
    }
    return null; // a table this app does not know yet: ignored
  }

  /// The rows with changes not yet acknowledged (TX69), read once per
  /// transaction as "table/id" (QS15). Applying pulled changes never adds
  /// to the outbox, but forgetting an item or replacing an entry takes
  /// from it: those re-read the set ([_reread]) so later changes in the
  /// same page are not skipped for changes that are gone (QS21).
  Future<Set<String>> _unsentRows(SqlRunner tx) async => {
    for (final r in await tx.getAll(
      'SELECT DISTINCT table_name, row_id FROM sync_outbox',
    ))
      '${r['table_name']}/${r['row_id']}',
  };

  Future<void> _reread(SqlRunner tx, Set<String> unsent) async {
    final now = await _unsentRows(tx);
    unsent
      ..clear()
      ..addAll(now);
  }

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
    final table = _table(c.table);
    if (table == null) return const {};
    if (table.kind == TableKind.synced && _isUnsent(unsent, c)) {
      return const {}; // the local change wins until it is sent (TX69)
    }
    final touched = {c.table};
    if (c.table == 'item_access') {
      // A changed kind of access is a revoke and a grant (TX80): what was
      // read under the old access goes; the new rows follow.
      final was = await tx.getAll(
        'SELECT access FROM item_access WHERE id = ?',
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
      for (final d in dup) {
        await _replaceEntry(tx, d['id'] as String, c.id);
      }
      if (dup.isNotEmpty) await _reread(tx, unsent);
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

  /// The local entry [old] gives way to the pulled entry [kept] with the
  /// same idempotency key (9.4): it goes with its unsent upload, and what
  /// named it, as a void or a correction, names [kept] instead. Those
  /// changes are sent again, since the server refused them or would.
  Future<void> _replaceEntry(SqlRunner tx, String old, String kept) async {
    await tx.execute('DELETE FROM entries WHERE id = ?', [old]);
    await tx.execute(
      "DELETE FROM sync_outbox WHERE table_name = 'entries' AND row_id = ?",
      [old],
    );
    for (final column in const ['voids', 'supersedes']) {
      await tx.execute('UPDATE entries SET $column = ? WHERE $column = ?', [
        kept,
        old,
      ]);
    }
    await rewriteQueuedEntries(tx, resend: true, (data) {
      final named = [
        for (final column in const ['voids', 'supersedes'])
          if (data[column] == old) column,
      ];
      return named.isEmpty ? null : {...data, for (final c in named) c: kept};
    });
  }

  /// JSON from the server as SQLite stores it (TX16): numbers and text as
  /// they are, anything else (a JSON object sent as one) as JSON text.
  static Object? _sqlValue(Object? v) => switch (v) {
    null || String() || num() => v,
    bool b => b ? 1 : 0,
    _ => jsonEncode(v),
  };

  /// The received-only rows of [itemId]: what the person read through
  /// access they no longer have (TX80).
  Future<Set<String>> _dropReceived(SqlRunner tx, String itemId) async {
    await tx.execute('DELETE FROM partner_items WHERE id = ?', [itemId]);
    for (final table in const [
      'partner_item_versions',
      'shared_entries',
      'item_members',
    ]) {
      await tx.execute('DELETE FROM $table WHERE item_id = ?', [itemId]);
    }
    return {
      'partner_items',
      'partner_item_versions',
      'shared_entries',
      'item_members',
    };
  }

  /// The item is purged on the server (TX76), or this person may no longer
  /// read it (TX80): it and all its rows go from every table, with its
  /// unsent changes, which the server would refuse. A purge also writes the
  /// audit line (TX24).
  Future<Set<String>> _forgetItem(
    SqlRunner tx,
    String itemId, {
    required bool purged,
  }) async {
    final removed = await deleteItemRows(tx, itemId);
    if (purged && removed.containsKey('items')) {
      await appendPurgeRecord(
        tx,
        PurgeRecord(itemId: itemId, at: _clock().toUtc(), removed: removed),
      );
    }
    return removed.keys.toSet();
  }

  /// The cursor is too old (9.4): pull everything into memory, then in one
  /// transaction replace what the server gave before, keeping rows with
  /// unsent changes (mark and sweep).
  Future<int> _reset() async {
    final rows = <PulledRow>[];
    String? cursor;
    while (true) {
      final page = await server.pull(cursor);
      if (page.reset) {
        throw const SyncError.transient('the server asked to reset twice');
      }
      rows.addAll(page.changes.whereType<PulledRow>());
      cursor = page.cursor;
      await _renewLeaseNow(); // each page, as a normal pull does (QS23)
      if (page.done) break;
    }
    final touched = <String>{};
    await db.transaction((tx) async {
      final unsent = await _unsentRows(tx);
      final seen = <String, Set<String>>{};
      for (final r in rows) {
        seen.putIfAbsent(r.table, () => {}).add(r.id);
      }
      for (final t in tendSchema.tables) {
        if (t.kind == TableKind.received) {
          await tx.execute('DELETE FROM ${t.name}');
          touched.add(t.name);
        } else if (t.kind == TableKind.synced) {
          final local = await tx.getAll('SELECT id FROM ${t.name}');
          for (final row in local) {
            final id = row['id'] as String;
            if (seen[t.name]?.contains(id) ?? false) continue;
            if (unsent.contains('${t.name}/$id')) continue;
            await tx.execute('DELETE FROM ${t.name} WHERE id = ?', [id]);
            touched.add(t.name);
          }
        }
      }
      for (final r in rows) {
        touched.addAll(await _applyRow(tx, r, unsent));
      }
      if (cursor != null) await writeLocalState(tx, cursorKey, cursor);
      await _renewLease(tx);
    });
    if (touched.isNotEmpty) _changes.add(touched);
    return rows.length;
  }
}

class _BrokenPage implements Exception {
  const _BrokenPage(this.message);
  final String message;
}
