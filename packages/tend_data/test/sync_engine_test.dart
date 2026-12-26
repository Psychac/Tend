import 'dart:convert';

import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'sqlite_database.dart';
import 'support/fixtures.dart' show base, entry, item, open, refused, t0, with_;

/// The phone's side of sync (tech spec 9.3 to 9.7, TX46, TX48, TX68, TX69,
/// TX72 to TX85), against [FakeSyncServer].

/// A server between the engine and [FakeSyncServer] that can fail on
/// purpose, and records what was pushed.
class Flaky implements SyncServer {
  Flaky(this.inner);

  final SyncServer inner;
  final pushes = <List<PushChange>>[];
  var pulls = 0;

  /// The page size each pull asked for.
  final limits = <int>[];

  /// While set, every call fails as if offline.
  bool offline = false;

  /// While it returns true for a push, the server refuses it.
  bool Function(List<PushChange>)? refuse;

  /// While set, every pull is refused, as the server does when signed out.
  bool refusePull = false;

  /// Runs before each pull is answered, as a write landing meanwhile.
  Future<void> Function()? onPull;

  @override
  Future<void> push(List<PushChange> changes) async {
    if (offline) throw const SyncError.transient('no network');
    if (refuse?.call(changes) ?? false) {
      throw const SyncError.refused('refused on purpose', code: '23514');
    }
    pushes.add(changes);
    await inner.push(changes);
  }

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) async {
    if (offline) throw const SyncError.transient('no network');
    pulls++;
    limits.add(limit);
    if (refusePull) {
      throw const SyncError.refused('sign in first', code: '42501');
    }
    await onPull?.call();
    return inner.pull(cursor, limit: limit);
  }
}

/// One phone signed in as [uid].
class Phone {
  Phone._(this.db, this.store, this.server, this.engine);

  static Future<Phone> signIn(
    FakeSyncServer server,
    String uid, {
    String owner = 'main',
    DateTime Function()? clock,
    SyncTuning tuning = const SyncTuning(),
  }) async {
    final (db, store) = await open();
    await store.moveToAccount(uid);
    final flaky = Flaky(server.as(uid));
    final engine = SyncEngine(
      db,
      flaky,
      owner: owner,
      clock: clock ?? () => t0,
      tuning: tuning,
    );
    return Phone._(db, store, flaky, engine);
  }

  final SqliteTestDatabase db;
  final TendDataStore store;
  final Flaky server;
  final SyncEngine engine;

  Future<SyncResult> sync() => engine.sync();

  Future<List<String>> ids(String table) async => [
    for (final r in await db.getAll('SELECT id FROM $table ORDER BY id'))
      r['id'] as String,
  ];

  Future<List<Map<String, Object?>>> rows(String table) =>
      db.getAll('SELECT * FROM $table ORDER BY id');
}

Tag tag(String id, {String name = 'tag'}) =>
    Tag(id: id, name: name, createdBy: 'u1');

Cheer cheer(String id, String pairing) => Cheer(
  id: id,
  pairingId: pairing,
  fromUserId: 'u1',
  toUserId: 'u2',
  sentAt: t0,
);

/// Writes another owner's lease that ends [secs] seconds after t0.
Future<void> leaseUntil(SqliteTestDatabase db, int secs) => writeLocalState(
  db,
  SyncEngine.leaseKey,
  jsonEncode({
    'owner': 'background',
    'until': t0.add(Duration(seconds: secs)).toIso8601String(),
  }),
);

void main() {
  late FakeSyncServer server;
  setUp(() => server = FakeSyncServer());

  /// Phone A signed in as u1 with [backup] (base by default) saved.
  Future<Phone> saved([TendBackup? backup]) async {
    final a = await Phone.signIn(server, 'u1');
    await a.store.save(backup ?? base());
    return a;
  }

  /// Phone A with [backup] synced, and phone [uid] (another of u1's phones
  /// by default) after its first round.
  Future<(Phone, Phone)> inSync({TendBackup? backup, String uid = 'u1'}) async {
    final a = await saved(backup);
    final b = await Phone.signIn(server, uid);
    await a.sync();
    await b.sync();
    return (a, b);
  }

  /// Phone A with base saved and an entry 'bad' the server refuses; [later]
  /// entries are added after it.
  Future<Phone> withRefused([List<String> later = const []]) async {
    final a = await saved();
    await a.store.appendEntries([entry('bad', 'i1')]);
    for (final id in later) {
      await a.store.appendEntries([entry(id, 'i1')]);
    }
    a.server.refuse = (p) => p.any((c) => c.rowId == 'bad');
    return a;
  }

  /// u1's phone with base synced, u2's phone, and the pairing of u1's i1
  /// with u2's j1.
  Future<(Phone, Phone, String)> paired() async {
    final a = await saved();
    final p = await Phone.signIn(server, 'u2');
    await a.sync();
    await server.as('u2').push([
      PushChange(
        table: 'items',
        rowId: 'j1',
        op: OutboxOp.put,
        data: item('j1', createdBy: 'u2').toRow(),
      ),
    ]);
    final token = server.createInvite('u1', 'i1', 'together');
    return (a, p, server.acceptInvite('u2', token, itemId: 'j1')!);
  }

  group('a round', () {
    test('signed out, nothing syncs (TX70)', () async {
      final (db, _) = await open();
      final engine = SyncEngine(db, Flaky(server.as('u1')), owner: 'main');
      final result = await engine.sync();
      expect(result.status.state, SyncState.off);
    });

    test('two phones of one account end up with the same rows', () async {
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(base());

      final pushed = await a.sync();
      expect(pushed.pushed, 1);
      expect(pushed.status.state, SyncState.upToDate);
      expect(await a.store.outbox(), isEmpty);

      final pulled = await b.sync();
      expect(pulled.status.state, SyncState.upToDate);
      for (final table in const ['items', 'item_versions', 'entries']) {
        expect(await b.rows(table), await a.rows(table), reason: table);
      }
      expect(await b.ids('item_access'), ['i1:u1']);
      expect(
        jsonEncode((await b.store.load()).items.single.toRow()),
        jsonEncode((await a.store.load()).items.single.toRow()),
      );
    });

    test('pulled rows produce no outbox rows', () async {
      final (_, b) = await inSync();
      expect(await b.store.outbox(), isEmpty);
      expect((await b.sync()).pushed, 0);
    });

    test('the status goes syncing, then up to date (TX48)', () async {
      final a = await saved();
      final seen = <SyncState>[];
      final sub = a.engine.statuses.listen((s) => seen.add(s.state));
      await a.sync();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen, [SyncState.syncing, SyncState.upToDate]);
      expect(a.engine.status.pending, 0);
    });

    test('a second round pulls nothing new: the cursor is kept', () async {
      final a = await saved();
      await a.sync();
      expect(await readLocalState(a.db, SyncEngine.cursorKey), isNotNull);
      final again = await a.sync();
      expect(again.pulled, 0);
    });

    test('small pages add up (TX79)', () async {
      server = FakeSyncServer(pageSize: 2);
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(
        base(entries: [for (var i = 0; i < 5; i++) entry('e$i', 'i1')]),
      );
      await a.sync();
      final pulled = await b.sync();
      expect(await b.ids('entries'), ['e0', 'e1', 'e2', 'e3', 'e4']);
      expect(b.server.pulls, greaterThan(3));
      expect(pulled.pulled, greaterThanOrEqualTo(8));
    });
  });

  test('QS104 the backoff caps itself however long it has failed', () {
    const t = SyncTuning();
    expect(t.backoff(1), const Duration(seconds: 2));
    expect(t.backoff(2), const Duration(seconds: 4));
    expect(t.backoff(1000), t.maxBackoff);
    expect(t.backoff(64), t.maxBackoff); // a shift this far would overflow
  });

  test('QS95 the engine asks for pages of its tuned size', () async {
    server = FakeSyncServer(); // would give up to 1,000 a page
    final a = await Phone.signIn(server, 'u1');
    final b = await Phone.signIn(
      server,
      'u1',
      tuning: const SyncTuning(pullPageSize: 2),
    );
    await a.store.save(
      base(entries: [for (var i = 0; i < 5; i++) entry('e$i', 'i1')]),
    );
    await a.sync();
    await b.sync();
    expect(await b.ids('entries'), ['e0', 'e1', 'e2', 'e3', 'e4']);
    expect(b.server.limits, everyElement(2));
    expect(b.server.pulls, greaterThan(3));
    expect(const SyncTuning().pullPageSize, lessThan(maxPullChanges));
  });

  group('upload (TX72 to TX74)', () {
    test('transactions go oldest first, one push each', () async {
      final a = await saved();
      await a.store.appendEntries([entry('e2', 'i1')]);
      final result = await a.sync();
      expect(result.pushed, 2);
      expect(
        [
          for (final p in a.server.pushes) [for (final c in p) c.rowId],
        ],
        [
          ['i1', 'v-i1', 'e1'],
          ['e2'],
        ],
      );
    });

    test('TX85 the backoff doubles up to its cap', () {
      const t = SyncTuning();
      expect(t.backoff(1), const Duration(seconds: 2));
      expect(t.backoff(3), const Duration(seconds: 8));
      expect(t.backoff(9), const Duration(minutes: 5));
      expect(t.backoff(30), const Duration(minutes: 5));
    });

    test('a big transaction goes in parts of maxPushSize', () async {
      final a = await Phone.signIn(server, 'u1');
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'x',
        tuning: const SyncTuning(maxPushSize: 2),
      );
      await a.store.save(
        base(entries: [for (var i = 0; i < 3; i++) entry('e$i', 'i1')]),
      );
      await engine.sync();
      expect(a.server.pushes.map((p) => p.length), [2, 2, 1]);
      expect(await a.store.outbox(), isEmpty);
    });

    test('QS59 an acknowledged transaction leaves the outbox in one '
        'statement', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(
        base(entries: [for (var i = 0; i < 5; i++) entry('e$i', 'i1')]),
      );
      a.db.executed.clear();
      await a.sync();
      expect(a.server.pushes, hasLength(1));
      expect(
        a.db.executed.where((s) => s.startsWith('DELETE FROM sync_outbox')),
        hasLength(1),
      );
      expect(await a.store.outbox(), isEmpty);
    });

    test('QS59 a refused transaction is marked in one statement', () async {
      final a = await saved();
      await a.sync();
      await a.store.appendEntries([
        entry('bad', 'i1'),
        entry('e4', 'i1'),
        entry('e5', 'i1'),
      ]);
      a.server.refuse = (p) => p.any((c) => c.rowId == 'bad');
      a.db.executed.clear();
      await a.sync();
      expect(
        a.db.executed.where((s) => s.startsWith('UPDATE sync_outbox')),
        hasLength(1),
      );
      final out = await a.store.outbox();
      expect(out.map((c) => c.rowId), ['bad', 'e4', 'e5']);
      expect(out.map((c) => c.attempts), [1, 1, 1]);
    });

    test('QS59 the outbox is indexed by transaction', () async {
      final a = await Phone.signIn(server, 'u1');
      final rows = await a.db.getAll(
        "SELECT sql FROM sqlite_master WHERE type = 'index' "
        "AND tbl_name = 'sync_outbox'",
      );
      expect(rows.map((r) => r['sql']), contains(contains('(tx_id, state)')));
    });

    test('offline: nothing is lost, and the wait doubles (TX85)', () async {
      final a = await saved();
      a.server.offline = true;

      final first = await a.sync();
      expect(first.status.state, SyncState.offline);
      expect(first.status.pending, 3);
      expect(first.retryAfter, const Duration(seconds: 2));
      expect((await a.sync()).retryAfter, const Duration(seconds: 4));
      expect((await a.sync()).retryAfter, const Duration(seconds: 8));

      a.server.offline = false;
      final back = await a.sync();
      expect(back.status.state, SyncState.upToDate);
      expect(back.retryAfter, isNull);
      expect(server.row('items', 'i1'), isNotNull);
    });

    test('refused once, the round stops and keeps the order', () async {
      final a = await withRefused(['e3']);
      final result = await a.sync();
      expect(result.pushed, 1);
      expect(server.row('entries', 'e3'), isNull);
      final out = await a.store.outbox();
      expect(out.map((c) => c.rowId), ['bad', 'e3']);
      expect(out.first.attempts, 1);
      expect(out.first.lastError, contains('refused on purpose'));
      expect(out.first.state, OutboxState.pending);
    });

    test('QS60 refused once, the server was reached: it says syncing and '
        'retries soon', () async {
      final a = await withRefused();
      final result = await a.sync();
      expect(result.status.state, SyncState.syncing);
      expect(result.status.pending, 1);
      expect(result.status.error, contains('refused on purpose'));
      expect(result.retryAfter, const SyncTuning().soonRetry);
    });

    test('QS60 a write queued during the round asks for a soon retry, not '
        'offline', () async {
      final a = await saved();
      var written = false;
      a.server.onPull = () async {
        if (written) return;
        written = true;
        await a.store.appendEntries([entry('late', 'i1')]);
      };
      final result = await a.sync();
      expect(result.status.state, SyncState.syncing);
      expect(result.status.pending, 1);
      expect(result.retryAfter, const SyncTuning().soonRetry);

      final next = await a.sync();
      expect(next.status.state, SyncState.upToDate);
      expect(next.retryAfter, isNull);
      expect(server.row('entries', 'late'), isNotNull);
    });

    test(
      'QS62 a refused pull needs attention and does not retry soon',
      () async {
        final a = await saved();
        a.server.refusePull = true;
        final result = await a.sync();
        expect(result.status.state, SyncState.needsAttention);
        expect(result.status.error, contains('sign in first'));
        expect(result.retryAfter, isNull);
      },
    );

    test('QS62 a refused token step needs attention and does not retry '
        'soon', () async {
      final a = await saved();
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'x',
        beforeRound: () async =>
            throw const SyncError.refused('token refused', code: '42501'),
      );
      final result = await engine.sync();
      expect(result.status.state, SyncState.needsAttention);
      expect(result.retryAfter, isNull);
      expect(a.server.pushes, isEmpty);
    });

    test('refused twice, it is quarantined and the rest go on', () async {
      final a = await withRefused(['e3']);
      await a.sync();
      final second = await a.sync();
      expect(server.row('entries', 'e3'), isNotNull);
      expect(second.status.state, SyncState.needsAttention);
      expect(second.status.quarantined, 1);
      expect((await a.engine.quarantined()).single.rowId, 'bad');
      expect(await a.ids('entries'), containsAll(['bad', 'e3']));
    });

    test('a quarantined change can be tried again', () async {
      final a = await withRefused();
      await a.sync();
      await a.sync();

      a.server.refuse = null;
      await a.engine.retryQuarantined();
      final result = await a.sync();
      expect(result.status.state, SyncState.upToDate);
      expect(server.row('entries', 'bad'), isNotNull);
    });

    test('QS26 a change kept on this phone still wins over a pulled copy, '
        'until it is changed again', () async {
      final (a, b) = await inSync(backup: with_(base(), tags: [tag('t1')]));
      await b.store.save(with_(base(), tags: [tag('t1', name: 'mine')]));
      b.server.refuse = (p) => p.any((c) => c.table == 'tags');
      await b.sync();
      await b.sync(); // refused twice: quarantined
      await b.engine.keepQuarantinedLocal();
      b.server.refuse = null;

      await a.store.save(with_(base(), tags: [tag('t1', name: 'theirs')]));
      await a.sync();
      final result = await b.sync();
      expect((await b.rows('tags')).single['name'], 'mine'); // kept (TX85)
      expect(result.status.pending, 0);
      expect(result.status.quarantined, 0);
      expect(server.row('tags', 't1')!['name'], 'theirs');

      // Changed again here: that change is sent like any other.
      await b.store.save(with_(base(), tags: [tag('t1', name: 'again')]));
      await b.sync();
      expect(server.row('tags', 't1')!['name'], 'again');
    });

    test('QS65 a new row kept on this phone reaches the server whole when '
        'changed again', () async {
      final a = await saved();
      await a.sync();
      await a.store.save(with_(base(), tags: [tag('t1', name: 'first')]));
      a.server.refuse = (p) => p.any((c) => c.table == 'tags');
      await a.sync();
      await a.sync(); // refused twice: quarantined
      await a.engine.keepQuarantinedLocal();
      a.server.refuse = null;

      await a.store.save(with_(base(), tags: [tag('t1', name: 'again')]));
      final queued = (await a.store.outbox()).single;
      expect(queued.op, OutboxOp.put);
      expect(queued.state, OutboxState.pending);
      await a.sync();
      expect(server.row('tags', 't1')!['name'], 'again');
      expect(await a.store.outbox(), isEmpty);
    });

    test('QS26 an entry kept on this phone survives a reset', () async {
      final a = await withRefused();
      await a.sync();
      await a.sync(); // 'bad' refused twice: quarantined
      await a.engine.keepQuarantinedLocal();
      a.server.refuse = null;

      // Another phone removes a row, and the server forgets the removal, so
      // this phone's next pull starts again from scratch (9.4).
      final b = await Phone.signIn(server, 'u1');
      await b.sync();
      await b.store.save(with_(await b.store.load(), tags: [tag('t9')]));
      await b.sync();
      await b.store.save(with_(await b.store.load(), tags: const []));
      await b.sync();
      server.pruneRemovals();

      await a.sync();
      expect(await a.ids('entries'), contains('bad'));
      expect(server.row('entries', 'bad'), isNull); // still never sent
    });

    test('a quarantined change can be kept on this phone only', () async {
      final a = await withRefused();
      await a.sync();
      await a.sync();

      await a.engine.keepQuarantinedLocal();
      final result = await a.sync();
      expect(result.status.state, SyncState.upToDate);
      expect(server.row('entries', 'bad'), isNull);
      expect(await a.ids('entries'), contains('bad'));
    });
  });

  group('download (TX68, TX69, TX76, TX80)', () {
    test('9.4 a pulled append-only row that differs is noted, and the '
        "server's copy kept", () async {
      final a = await saved();
      await a.sync();
      // The local copy drifts (it never should), and the next pull brings
      // the server's again.
      await a.db.execute("UPDATE entries SET note = 'drift' WHERE id = 'e1'");
      await a.db.execute('DELETE FROM local_state WHERE id = ?', [
        SyncEngine.cursorKey,
      ]);
      final lines = <String>[];
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'other',
        clock: () => t0,
        onDiagnostic: lines.add,
      );
      await engine.sync();
      expect(lines, [
        'sync: a pulled entries row differed from the local one; kept the '
            "server's",
      ]);
      expect((await a.rows('entries')).single['note'], 'n');
    });

    test(
      'QS20 a call while one runs joins it and asks for one more round',
      () async {
        final a = await saved();
        final first = a.sync();
        final second = a.sync();
        final results = await Future.wait([first, second]);
        expect(identical(results[0], results[1]), isTrue);
        expect(a.server.pulls, 2); // the round it asked for
        expect(await a.store.outbox(), isEmpty);
        expect((await a.sync()).skipped, isFalse);
      },
    );

    test('QS21 a row pulled after its item was forgotten in the same page '
        'is stored, not skipped for the forgotten unsent change', () async {
      final a = await saved(); // items/i1 waits in the outbox
      final item = Map<String, Object?>.of((await a.rows('items')).single);
      final engine = SyncEngine(
        a.db,
        _OnePage([
          // Removed from the item, then let back in, in one page.
          const PulledRemoval(
            table: 'item_access',
            rowId: 'i1:u1',
            itemId: 'i1',
          ),
          PulledRow(table: 'items', row: item),
        ]),
        owner: 'main',
        clock: () => t0,
      );
      await engine.sync();
      expect(await a.ids('items'), ['i1']);
      expect(await a.store.outbox(), isEmpty);
    });

    test('a removed row is removed, and the change is announced', () async {
      final (a, b) = await inSync(backup: with_(base(), tags: [tag('t1')]));
      expect(await b.ids('tags'), ['t1']);

      await a.store.save(with_(base(), tags: const []));
      await a.sync();
      final changed = <Set<String>>[];
      final sub = b.engine.changes.listen(changed.add);
      await b.sync();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(await b.ids('tags'), isEmpty);
      expect(changed.expand((c) => c), contains('tags'));
    });

    test('an unsent local change wins over a pulled row (TX69)', () async {
      final (a, b) = await inSync(backup: with_(base(), tags: [tag('t1')]));

      // B's rename is refused twice and stays on B; A's rename arrives.
      await b.store.save(with_(base(), tags: [tag('t1', name: 'mine')]));
      b.server.refuse = (p) => p.any((c) => c.table == 'tags');
      await b.sync();
      await a.store.save(with_(base(), tags: [tag('t1', name: 'theirs')]));
      await a.sync();
      await b.sync();

      expect(server.row('tags', 't1')!['name'], 'theirs');
      expect((await b.rows('tags')).single['name'], 'mine');
    });

    test('one occurrence done on two phones keeps the first entry', () async {
      final (a, b) = await inSync();

      await a.store.appendEntries([entry('ea', 'i1', key: 'same')]);
      await b.store.appendEntries([entry('eb', 'i1', key: 'same')]);
      await a.sync();
      final result = await b.sync();

      expect(result.status.state, SyncState.upToDate);
      expect(await b.ids('entries'), ['e1', 'ea']);
      expect(await b.store.outbox(), isEmpty);
    });

    test('a purge reaches the other phone, with its audit line', () async {
      final (a, b) = await inSync();

      await a.store.purgeItem('i1', userId: 'u1');
      await a.sync();
      await b.sync();

      for (final table in const ['items', 'item_versions', 'entries']) {
        expect(await b.ids(table), isEmpty, reason: table);
      }
      final log = await readPurgeLog(b.db);
      expect(log.single.itemId, 'i1');
      expect(log.single.removed['entries'], 1);
    });

    test('leaving Together takes the partner\'s rows away (TX80)', () async {
      final (_, p, pairing) = await paired();
      await p.sync();
      expect(await p.ids('partner_items'), ['i1']);
      expect(await p.ids('items'), ['j1']);

      server.leavePairing('u2', pairing);
      await p.sync();
      expect(await p.ids('partner_items'), isEmpty);
      expect(await p.ids('partner_item_versions'), isEmpty);
      expect(await p.ids('items'), ['j1']);
    });

    test('SO11 a cheer reaches the partner and stays after leaving', () async {
      final (a, p, pairing) = await paired();
      await a.sync();

      final c1 = cheer('c1', pairing);
      await a.store.addCheer(c1);
      await a.store.addCheer(c1); // a second tap adds nothing
      expect((await a.sync()).pushed, 1);
      await p.sync();
      expect(
        [for (final c in (await p.store.loadSocial()).cheers) c.toRow()],
        [c1.toRow()],
      );

      server.leavePairing('u2', pairing);
      await a.sync();
      await p.sync();
      expect(await p.ids('cheers'), ['c1']);
      expect(await a.ids('cheers'), ['c1']);

      // Once the pairing has ended, the server refuses a new one (TX29a),
      // and the cheer waits as refused instead of blocking other uploads.
      await a.store.addCheer(cheer('c2', pairing));
      await a.sync(); // a refusal is tried once more before it is set aside
      final after = await a.sync();
      expect(after.status.quarantined, 1);
    });

    test('SO11 a cheer is not sent while signed out', () async {
      final (_, s) = await open();
      final e = await refused(() => s.addCheer(cheer('c1', 'p1')));
      expect(e.rule, 'SO11');
    });

    test('a reset replaces what came from the server (9.4)', () async {
      final (a, b) = await inSync(backup: with_(base(), tags: [tag('t1')]));
      await a.store.save(with_(base(), tags: const []));
      await a.sync();
      server.pruneRemovals();

      await b.sync();
      expect(await b.ids('tags'), isEmpty);
      expect(await b.ids('items'), ['i1']);
      expect(await b.ids('entries'), ['e1']);
      expect((await b.sync()).pulled, 0);
    });
  });

  group('before a round (9.9)', () {
    test('runs holding the lease, before anything is sent', () async {
      final a = await saved();
      String? lease;
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'main',
        clock: () => t0,
        beforeRound: () async {
          lease = await readLocalState(a.db, SyncEngine.leaseKey);
          expect(a.server.pushes, isEmpty);
        },
      );
      expect((await engine.sync()).pushed, 1);
      expect(lease, contains('"owner":"main"'));
    });

    test('a failure there ends the call as a failed round', () async {
      final a = await saved();
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'main',
        clock: () => t0,
        beforeRound: () async =>
            throw const SyncError.transient('session could not be refreshed'),
      );
      final result = await engine.sync();
      expect(result.status.state, SyncState.offline);
      expect(result.retryAfter, const Duration(seconds: 2));
      expect(a.server.pushes, isEmpty);
      expect(await readLocalState(a.db, SyncEngine.leaseKey), isNull);
    });
  });

  group('never throws (QS22)', () {
    test('an unexpected error is a needs-attention result that backs off, '
        'with the lease released', () async {
      final a = await saved();
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'main',
        clock: () => t0,
        beforeRound: () async => throw StateError('not a SyncError'),
      );
      final result = await engine.sync();
      expect(result.status.state, SyncState.needsAttention);
      expect(result.status.error, contains('not a SyncError'));
      expect(result.status.pending, greaterThan(0));
      expect(result.retryAfter, const Duration(seconds: 2));
      expect(await readLocalState(a.db, SyncEngine.leaseKey), isNull);
    });

    test('a call joined to a failed round waits for the retry, not a round '
        'at once', () async {
      final a = await saved();
      var rounds = 0;
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'main',
        clock: () => t0,
        beforeRound: () async {
          rounds++;
          throw const SyncError.transient('no network');
        },
      );
      final results = await Future.wait([engine.sync(), engine.sync()]);
      await Future<void>.delayed(Duration.zero);
      expect(rounds, 1);
      expect(results.first.retryAfter, const Duration(seconds: 2));
    });
  });

  group('the lease (TX84)', () {
    test(
      'another isolate\'s live lease: skip and ask it to run again',
      () async {
        final a = await saved();
        await leaseUntil(a.db, 30);
        final result = await a.sync();
        expect(result.skipped, isTrue);
        expect(a.server.pushes, isEmpty);
        expect(await readLocalState(a.db, SyncEngine.requestedKey), '1');
      },
    );

    test('QS23 taken over during beforeRound: the round ends offline, '
        'sends nothing and leaves the new lease', () async {
      final a = await saved();
      final engine = SyncEngine(
        a.db,
        a.server,
        owner: 'main',
        clock: () => t0,
        beforeRound: () => leaseUntil(a.db, 600), // a slow token refresh
      );
      final result = await engine.sync();
      expect(result.status.state, SyncState.offline);
      expect(a.server.pushes, isEmpty);
      expect(
        await readLocalState(a.db, SyncEngine.leaseKey),
        contains('background'),
      );
    });

    test('QS23 taken over during a pull: the page is not applied', () async {
      final a = await saved();
      await a.sync();
      final b = await Phone.signIn(server, 'u1');
      final engine = SyncEngine(
        b.db,
        _TakenOverOnPull(server.as('u1'), b.db),
        owner: 'main',
        clock: () => t0,
      );
      final result = await engine.sync();
      expect(result.status.state, SyncState.offline);
      expect(await b.ids('items'), isEmpty);
      expect(await readLocalState(b.db, SyncEngine.cursorKey), isNull);
      expect(
        await readLocalState(b.db, SyncEngine.leaseKey),
        contains('background'),
      );
    });

    test('QS66 taken over during a refused push: the refusal is not '
        'counted here', () async {
      final a = await saved();
      final engine = SyncEngine(
        a.db,
        _TakenOverOnPush(server.as('u1'), a.db),
        owner: 'main',
        clock: () => t0,
      );
      final result = await engine.sync();
      expect(result.status.state, SyncState.offline);
      final out = await a.store.outbox();
      expect(out, isNotEmpty);
      expect(out.map((c) => c.attempts), everyElement(0));
      expect(out.map((c) => c.state), everyElement(OutboxState.pending));
    });

    test('QS83 erased during a pull: nothing is written back', () async {
      final a = await saved();
      await a.sync();
      final b = await Phone.signIn(server, 'u1');
      final engine = SyncEngine(
        b.db,
        _ErasedOnPull(server.as('u1'), b.store),
        owner: 'main',
        clock: () => t0,
      );
      final result = await engine.sync();
      expect(result.status.state, isNot(SyncState.upToDate));
      expect(await b.ids('items'), isEmpty);
      expect(await readLocalState(b.db, SyncEngine.cursorKey), isNull);
      expect(await readLocalState(b.db, accountIdKey), isNull);
    });

    test('an expired lease is taken over', () async {
      final a = await saved();
      await leaseUntil(a.db, -1);
      final result = await a.sync();
      expect(result.skipped, isFalse);
      expect(result.pushed, 1);
      expect(await readLocalState(a.db, SyncEngine.leaseKey), isNull);
    });
  });
}

/// A server with one page to pull, that refuses every push, so the pull
/// runs with the local changes still waiting.
class _OnePage implements SyncServer {
  _OnePage(this.changes);

  final List<PulledChange> changes;

  @override
  Future<void> push(List<PushChange> changes) async =>
      throw const SyncError.refused('refused on purpose', code: '23514');

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) async =>
      PullPage(changes: changes, cursor: 'c1', done: true);
}

/// A server whose pull lets another isolate take the lease first, as when a
/// round outlives its lease.
/// Erases the phone while a pull is under way (QS83).
class _ErasedOnPull implements SyncServer {
  _ErasedOnPull(this.inner, this.store);

  final SyncServer inner;
  final TendDataStore store;

  @override
  Future<void> push(List<PushChange> changes) => inner.push(changes);

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) async {
    final page = await inner.pull(cursor, limit: limit);
    await store.erase();
    return page;
  }
}

/// Refuses every push, after another isolate took the lease over (QS66).
class _TakenOverOnPush implements SyncServer {
  _TakenOverOnPush(this.inner, this.db);

  final SyncServer inner;
  final SqliteTestDatabase db;

  @override
  Future<void> push(List<PushChange> changes) async {
    await leaseUntil(db, 600);
    throw const SyncError.refused('refused on purpose', code: '23514');
  }

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) =>
      inner.pull(cursor, limit: limit);
}

class _TakenOverOnPull implements SyncServer {
  _TakenOverOnPull(this.inner, this.db);

  final SyncServer inner;
  final SqliteTestDatabase db;

  @override
  Future<void> push(List<PushChange> changes) => inner.push(changes);

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) async {
    await leaseUntil(db, 600);
    return inner.pull(cursor, limit: limit);
  }
}
