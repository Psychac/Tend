import 'dart:async';

import 'database.dart';
import 'local_state.dart';
import 'outbox.dart';
import 'outbox_upload.dart';
import 'pull_applier.dart';
import 'sync_lease.dart';
import 'sync_server.dart';

/// Where sync stands, for the UI (TX48). Solo use never depends on it.
enum SyncState {
  /// No account is signed in: nothing syncs (TX70).
  off,

  /// The last round could not reach the server; it will try again.
  offline,

  /// A round is under way, or the server was reached and changes still wait
  /// for a retry due soon (a first refusal, or the rounds ran out).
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

  /// Pulled rows and removals handled: applied, or skipped because a local
  /// change to the row is not sent yet (TX69).
  final int pulled;

  /// When the caller should try again (TX85): a backoff while offline, soon
  /// when the server was reached but changes still wait. Null when nothing
  /// waits.
  final Duration? retryAfter;

  /// Another isolate holds the lease; it was asked to run again (TX84).
  final bool skipped;
}

/// The sync engine's numbers, in one place (tech spec 9.3).
class SyncTuning {
  const SyncTuning({
    this.maxPushSize = maxPushChanges,
    this.leaseFor = const Duration(seconds: 60),
    this.maxRounds = 5,
    this.firstBackoff = const Duration(seconds: 2),
    this.maxBackoff = const Duration(minutes: 5),
    this.soonRetry = const Duration(seconds: 2),
    this.pullPageSize = 250,
  }) : assert(
         maxPushSize >= 1 && maxPushSize <= maxPushChanges,
         'a push carries 1 to $maxPushChanges changes',
       ),
       assert(
         pullPageSize >= 1 && pullPageSize <= maxPullChanges,
         'a pull page holds 1 to $maxPullChanges changes',
       );

  /// The most changes one push carries (TX73): never above what the server
  /// takes, [maxPushChanges].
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

  /// The wait before trying again when the server was reached but changes
  /// still wait: after a first refusal (TX85), or when [maxRounds] ran out.
  final Duration soonRetry;

  /// The most changes one pull page asks for (QS95). Each page is applied
  /// in one write transaction, which holds up the person's own writes, so
  /// pages are kept small enough to apply quickly on a slow phone; never
  /// above what the server gives, [maxPullChanges].
  final int pullPageSize;

  /// The wait after [failures] failed rounds in a row (1 or more). The
  /// doubling stops at 30: past that the shift would overflow, and the wait
  /// is long since capped at [maxBackoff].
  Duration backoff(int failures) {
    final wait = firstBackoff * (1 << (failures.clamp(1, 30) - 1));
    return wait > maxBackoff ? maxBackoff : wait;
  }
}

/// The phone's side of sync (tech spec 9.1 to 9.7): runs rounds and
/// reports status. Each round holds the [SyncLease] (one engine per
/// isolate; isolates share the database, TX84), sends the outbox with
/// [OutboxUpload], and writes pulled pages with [PullApplier].
class SyncEngine {
  SyncEngine(
    this.db,
    this.server, {
    required this.owner,
    DateTime Function()? clock,
    this.tuning = const SyncTuning(),
    this.beforeRound,
    void Function(String line)? onDiagnostic,
  }) : _lease = SyncLease(
         db,
         owner: owner,
         leaseFor: tuning.leaseFor,
         clock: clock ?? DateTime.now,
       ),
       _applier = PullApplier(clock: clock, onDiagnostic: onDiagnostic) {
    _upload = OutboxUpload(db, server, _lease, maxPushSize: tuning.maxPushSize);
  }

  final TendDatabase db;
  final SyncServer server;

  /// Names this engine in the lease: unique per isolate.
  final String owner;

  /// The engine's numbers: push size, lease, rounds and backoff.
  final SyncTuning tuning;

  final SyncLease _lease;
  late final OutboxUpload _upload;
  final PullApplier _applier;

  /// Runs once per call to [sync], holding the lease, before anything is
  /// sent: where the app loads and refreshes the session, so only one
  /// isolate ever spends a refresh token (9.9). A [SyncError] it throws ends
  /// the call as a failed round.
  final Future<void> Function()? beforeRound;

  static const cursorKey = 'sync_cursor';
  static const leaseKey = SyncLease.key;
  static const requestedKey = SyncLease.requestedKey;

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
      _failures++;
      var status = SyncStatus(SyncState.needsAttention, error: '$e');
      try {
        status = _statusOf(
          SyncState.needsAttention,
          await _upload.counts(),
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
    if (!await _lease.take()) {
      return SyncResult(_last, skipped: true);
    }
    var pushed = 0;
    var pulled = 0;
    // Offline, or a push refused for the first time: both retry by themselves.
    SyncError? failure;
    // A pull or token step that cannot go on as things are (refused, or a
    // page that does not apply): retrying soon would only fail again (QS62).
    String? stuck;
    try {
      try {
        await beforeRound?.call();
        // A token refresh can be slow (QS23).
        if (beforeRound != null) await _lease.renewNow();
      } on SyncError catch (e) {
        if (e.kind == SyncErrorKind.transient) {
          failure = e;
        } else {
          stuck = '$e';
        }
      }
      for (
        var round = 0;
        failure == null && stuck == null && round < tuning.maxRounds;
        round++
      ) {
        _report(_statusOf(SyncState.syncing, await _upload.counts()));
        try {
          final push = await _upload.pushAll();
          pushed += push.pushed;
          if (push.stoppedBy case final e?) {
            if (e.kind == SyncErrorKind.transient) throw e;
            // Refused: uploads wait, but the pull goes on, since it may
            // resolve the refusal (TX85).
            failure = e;
          }
          pulled += await _pullAll();
          if (failure != null) break;
        } on SyncError catch (e) {
          // From the pull (a refused push was caught above).
          if (e.kind == SyncErrorKind.transient) {
            failure = e;
          } else {
            stuck = '$e';
          }
          break;
        } on _BrokenPage catch (e) {
          stuck = e.message;
          break;
        }
        final again = _again;
        _again = false;
        if (!again && !await _lease.takeRequest()) break;
      }
    } finally {
      await _lease.release();
    }

    // Offline: back off, doubling (TX85). Reached, but changes still wait
    // (refused for the first time, or the rounds ran out): try again soon,
    // when a second refusal quarantines it. A stuck pull waits for the next
    // trigger and needs attention.
    final offline = failure?.kind == SyncErrorKind.transient;
    _failures = offline ? _failures + 1 : 0;
    final counts = await _upload.counts();
    final waiting =
        !offline && stuck == null && (failure != null || counts.pending > 0);
    final state = offline
        ? SyncState.offline
        : counts.quarantined > 0 || stuck != null
        ? SyncState.needsAttention
        : waiting
        ? SyncState.syncing
        : SyncState.upToDate;
    final retryAfter = offline
        ? tuning.backoff(_failures)
        : waiting
        ? tuning.soonRetry
        : null;
    final status = _statusOf(
      state,
      counts,
      error: stuck ?? failure?.toString(),
    );
    _report(status);
    return SyncResult(
      status,
      pushed: pushed,
      pulled: pulled,
      retryAfter: retryAfter,
    );
  }

  static SyncStatus _statusOf(
    SyncState state,
    ({int pending, int quarantined}) n, {
    String? error,
  }) => SyncStatus(
    state,
    pending: n.pending,
    quarantined: n.quarantined,
    error: error,
  );

  // ---- Refused changes (TX85) --------------------------------------------

  /// The changes the server refused for good, oldest first (TX85).
  Future<List<OutboxChange>> quarantined() => _upload.quarantined();

  /// "Try again": the refused changes wait to be sent again, in their old
  /// place in the order.
  Future<void> retryQuarantined() => _upload.retryQuarantined();

  /// "Keep on this phone only": the refused changes are never sent (TX85,
  /// QS26).
  Future<void> keepQuarantinedLocal() => _upload.keepQuarantinedLocal();

  // ---- Download (9.4) ----------------------------------------------------

  /// Pulls pages until done, applying each with its cursor. Returns how
  /// many changes were applied.
  Future<int> _pullAll() async {
    var applied = 0;
    var cursor = await readLocalState(db, cursorKey);
    while (true) {
      final page = await server.pull(cursor, limit: tuning.pullPageSize);
      if (page.reset) return applied + await _reset();
      applied += page.changes.length;
      await _applyPage(page.changes, page.cursor);
      cursor = page.cursor;
      if (page.done) return applied;
    }
  }

  Future<void> _applyPage(List<PulledChange> changes, String? cursor) async {
    final touched = await _write(
      (tx) => _applier.applyPage(tx, changes),
      cursor,
    );
    if (touched.isNotEmpty) _changes.add(touched);
  }

  /// Runs [apply] in a transaction with the new [cursor] and a renewed
  /// lease. A failure other than a [SyncError] is a page this app cannot
  /// apply.
  Future<Set<String>> _write(
    Future<Set<String>> Function(SqlRunner tx) apply,
    String? cursor,
  ) async {
    try {
      return await db.transaction((tx) async {
        final touched = await apply(tx);
        if (cursor != null) await writeLocalState(tx, cursorKey, cursor);
        await _lease.renew(tx);
        return touched;
      });
    } on SyncError {
      rethrow;
    } catch (e) {
      throw _BrokenPage('a pulled page could not be applied: $e');
    }
  }

  /// The cursor is too old (9.4): pull everything into memory, then in one
  /// transaction replace what the server gave before.
  Future<int> _reset() async {
    final rows = <PulledRow>[];
    String? cursor;
    while (true) {
      final page = await server.pull(cursor, limit: tuning.pullPageSize);
      if (page.reset) {
        throw const SyncError.transient('the server asked to reset twice');
      }
      rows.addAll(page.changes.whereType<PulledRow>());
      cursor = page.cursor;
      await _lease.renewNow(); // each page, as a normal pull does (QS23)
      if (page.done) break;
    }
    final touched = await _write((tx) => _applier.applyReset(tx, rows), cursor);
    if (touched.isNotEmpty) _changes.add(touched);
    return rows.length;
  }
}

class _BrokenPage implements Exception {
  const _BrokenPage(this.message);
  final String message;
}
