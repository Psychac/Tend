import 'dart:convert';

import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'sqlite_database.dart';
import 'store_test.dart' show base, entry, item, open, refused, t0, with_;

/// The phone's side of sync (tech spec 9.3 to 9.7, TX46, TX48, TX68, TX69,
/// TX72 to TX85), against [FakeSyncServer].

/// A server between the engine and [FakeSyncServer] that can fail on
/// purpose, and records what was pushed.
class Flaky implements SyncServer {
  Flaky(this.inner);

  final SyncServer inner;
  final pushes = <List<PushChange>>[];
  var pulls = 0;

  /// While set, every call fails as if offline.
  bool offline = false;

  /// While it returns true for a push, the server refuses it.
  bool Function(List<PushChange>)? refuse;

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
  Future<PullPage> pull(String? cursor) async {
    if (offline) throw const SyncError.transient('no network');
    pulls++;
    return inner.pull(cursor);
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
  }) async {
    final (db, store) = await open();
    await store.setLocalState(accountIdKey, uid);
    final flaky = Flaky(server.as(uid));
    final engine = SyncEngine(
      db,
      flaky,
      owner: owner,
      clock: clock ?? () => t0,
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

void main() {
  late FakeSyncServer server;
  setUp(() => server = FakeSyncServer());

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
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await a.sync();
      await b.sync();
      expect(await b.store.outbox(), isEmpty);
      expect((await b.sync()).pushed, 0);
    });

    test('the status goes syncing, then up to date (TX48)', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      final seen = <SyncState>[];
      final sub = a.engine.statuses.listen((s) => seen.add(s.state));
      await a.sync();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen, [SyncState.syncing, SyncState.upToDate]);
      expect(a.engine.status.pending, 0);
    });

    test('a second round pulls nothing new: the cursor is kept', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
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

  group('upload (TX72 to TX74)', () {
    test('transactions go oldest first, one push each', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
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

    test('offline: nothing is lost, and the wait doubles (TX85)', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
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
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await a.store.appendEntries([entry('bad', 'i1')]);
      await a.store.appendEntries([entry('e3', 'i1')]);
      a.server.refuse = (p) => p.any((c) => c.rowId == 'bad');

      final result = await a.sync();
      expect(result.pushed, 1);
      expect(server.row('entries', 'e3'), isNull);
      final out = await a.store.outbox();
      expect(out.map((c) => c.rowId), ['bad', 'e3']);
      expect(out.first.attempts, 1);
      expect(out.first.lastError, contains('refused on purpose'));
      expect(out.first.state, OutboxState.pending);
    });

    test('refused twice, it is quarantined and the rest go on', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await a.store.appendEntries([entry('bad', 'i1')]);
      await a.store.appendEntries([entry('e3', 'i1')]);
      a.server.refuse = (p) => p.any((c) => c.rowId == 'bad');

      await a.sync();
      final second = await a.sync();
      expect(server.row('entries', 'e3'), isNotNull);
      expect(second.status.state, SyncState.needsAttention);
      expect(second.status.quarantined, 1);
      expect((await a.engine.quarantined()).single.rowId, 'bad');
      expect(await a.ids('entries'), containsAll(['bad', 'e3']));
    });

    test('a quarantined change can be tried again', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await a.store.appendEntries([entry('bad', 'i1')]);
      a.server.refuse = (p) => p.any((c) => c.rowId == 'bad');
      await a.sync();
      await a.sync();

      a.server.refuse = null;
      await a.engine.retryQuarantined();
      final result = await a.sync();
      expect(result.status.state, SyncState.upToDate);
      expect(server.row('entries', 'bad'), isNotNull);
    });

    test('a quarantined change can be kept on this phone only', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await a.store.appendEntries([entry('bad', 'i1')]);
      a.server.refuse = (p) => p.any((c) => c.rowId == 'bad');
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
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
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
        final a = await Phone.signIn(server, 'u1');
        await a.store.save(base());
        final first = a.sync();
        final second = a.sync();
        final results = await Future.wait([first, second]);
        expect(identical(results[0], results[1]), isTrue);
        expect(a.server.pulls, 2); // the round it asked for
        expect(await a.store.outbox(), isEmpty);
        expect((await a.sync()).skipped, isFalse);
      },
    );

    test('a removed row is removed, and the change is announced', () async {
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(with_(base(), tags: [tag('t1')]));
      await a.sync();
      await b.sync();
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
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(with_(base(), tags: [tag('t1')]));
      await a.sync();
      await b.sync();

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
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await a.sync();
      await b.sync();

      await a.store.appendEntries([entry('ea', 'i1', key: 'same')]);
      await b.store.appendEntries([entry('eb', 'i1', key: 'same')]);
      await a.sync();
      final result = await b.sync();

      expect(result.status.state, SyncState.upToDate);
      expect(await b.ids('entries'), ['e1', 'ea']);
      expect(await b.store.outbox(), isEmpty);
    });

    test('a purge reaches the other phone, with its audit line', () async {
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await a.sync();
      await b.sync();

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

    test('a purge of a shared item reaches its member', () async {
      final a = await Phone.signIn(server, 'u1');
      final m = await Phone.signIn(server, 'u2');
      await a.store.save(base());
      await a.sync();
      final token = server.createInvite('u1', 'i1', 'shared');
      server.acceptInvite('u2', token);
      await m.sync();
      expect(await m.ids('items'), ['i1']);
      expect((await m.rows('item_access')).single['access'], 'member');

      await a.store.purgeItem('i1', userId: 'u1');
      await a.sync();
      await m.sync();
      expect(await m.ids('items'), isEmpty);
      expect(await m.ids('item_access'), isEmpty);
    });

    test('leaving Together takes the partner\'s rows away (TX80)', () async {
      final a = await Phone.signIn(server, 'u1');
      final p = await Phone.signIn(server, 'u2');
      await a.store.save(base());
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
      final pairing = server.acceptInvite('u2', token, itemId: 'j1')!;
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
      final a = await Phone.signIn(server, 'u1');
      final p = await Phone.signIn(server, 'u2');
      await a.store.save(base());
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
      final pairing = server.acceptInvite('u2', token, itemId: 'j1')!;
      await a.sync();

      final cheer = Cheer(
        id: 'c1',
        pairingId: pairing,
        fromUserId: 'u1',
        toUserId: 'u2',
        sentAt: t0,
      );
      await a.store.addCheer(cheer);
      await a.store.addCheer(cheer); // a second tap adds nothing
      expect((await a.sync()).pushed, 1);
      await p.sync();
      expect(
        [for (final c in (await p.store.loadSocial()).cheers) c.toRow()],
        [cheer.toRow()],
      );

      server.leavePairing('u2', pairing);
      await a.sync();
      await p.sync();
      expect(await p.ids('cheers'), ['c1']);
      expect(await a.ids('cheers'), ['c1']);

      // Once the pairing has ended, the server refuses a new one (TX29a),
      // and the cheer waits as refused instead of blocking other uploads.
      await a.store.addCheer(
        Cheer(
          id: 'c2',
          pairingId: pairing,
          fromUserId: 'u1',
          toUserId: 'u2',
          sentAt: t0,
        ),
      );
      await a.sync(); // a refusal is tried once more before it is set aside
      final after = await a.sync();
      expect(after.status.quarantined, 1);
    });

    test('SO11 a cheer is not sent while signed out', () async {
      final (_, s) = await open();
      final e = await refused(
        () => s.addCheer(
          Cheer(
            id: 'c1',
            pairingId: 'p1',
            fromUserId: 'u1',
            toUserId: 'u2',
            sentAt: t0,
          ),
        ),
      );
      expect(e.rule, 'SO11');
    });

    test('a reset replaces what came from the server (9.4)', () async {
      final a = await Phone.signIn(server, 'u1');
      final b = await Phone.signIn(server, 'u1');
      await a.store.save(with_(base(), tags: [tag('t1')]));
      await a.sync();
      await b.sync();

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
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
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
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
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

  group('the lease (TX84)', () {
    test(
      'another isolate\'s live lease: skip and ask it to run again',
      () async {
        final a = await Phone.signIn(server, 'u1');
        await a.store.save(base());
        await writeLocalState(
          a.db,
          SyncEngine.leaseKey,
          jsonEncode({
            'owner': 'background',
            'until': t0.add(const Duration(seconds: 30)).toIso8601String(),
          }),
        );
        final result = await a.sync();
        expect(result.skipped, isTrue);
        expect(a.server.pushes, isEmpty);
        expect(await readLocalState(a.db, SyncEngine.requestedKey), '1');
      },
    );

    test('an expired lease is taken over', () async {
      final a = await Phone.signIn(server, 'u1');
      await a.store.save(base());
      await writeLocalState(
        a.db,
        SyncEngine.leaseKey,
        jsonEncode({
          'owner': 'background',
          'until': t0.subtract(const Duration(seconds: 1)).toIso8601String(),
        }),
      );
      final result = await a.sync();
      expect(result.skipped, isFalse);
      expect(result.pushed, 1);
      expect(await readLocalState(a.db, SyncEngine.leaseKey), isNull);
    });
  });
}
