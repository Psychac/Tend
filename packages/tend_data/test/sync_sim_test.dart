import 'dart:io';

import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart' as fx show item;
import 'support/fixtures.dart' show d, nid, t0, with_;
import 'sync_sim.dart';

/// The sync simulation (TX62): every row of tech spec 9.8 and every case
/// TX62 lists, each without faults and then on several seeds with dropped,
/// duplicated, delayed and reordered calls; and random runs with killed
/// phones, after which every phone must hold what a new phone pulls.

ItemVersion simVersion(String itemId, String uid) => ItemVersion(
  id: 'v-$itemId',
  itemId: itemId,
  effectiveFrom: d('2026-11-01'),
  tracks: [Track.check()],
  schedule: Schedule(Every(1, EveryUnit.day, d('2026-11-01'))),
  createdAt: t0,
  createdBy: uid,
);

class _Utc implements ZoneResolver {
  const _Utc();
  @override
  Duration offsetAt(String zone, DateTime instant) => Duration.zero;
}

/// What a person does on a phone, through the store as the screens do.
extension Acts on SimPhone {
  Future<void> edit(TendBackup Function(TendBackup b) change) async {
    final b = await store.load();
    await store.save(change(b), base: b);
  }

  Future<void> create(String itemId) async {
    final uid = await me();
    await edit(
      (b) => with_(
        b,
        items: [
          ...b.items,
          fx.item(itemId, createdBy: uid),
        ],
        versions: [...b.versions, simVersion(itemId, uid)],
      ),
    );
  }

  Future<void> rename(String itemId, {String? name, String? notes}) => edit(
    (b) => with_(
      b,
      items: [
        for (final i in b.items)
          i.id == itemId ? i.copyWith(name: name, notes: () => notes) : i,
      ],
    ),
  );

  Future<void> setTags(List<Tag> tags) => edit((b) => with_(b, tags: tags));

  Future<void> setPauses(List<Pause> Function(List<Pause>) f) =>
      edit((b) => with_(b, pauses: f(b.pauses)));

  /// Marks [itemId] done on [day]. The key names the occurrence and the
  /// person, so two phones of one person write one entry (E8).
  Future<Entry> done(
    String itemId, {
    String day = '2026-11-16',
    bool shared = true,
    DateTime? recordedAt,
    bool complete = false,
    String? id,
    String? line,
  }) async {
    final uid = await me();
    final e = Entry(
      id: id ?? nid(),
      userId: uid,
      deviceId: await deviceId(),
      itemId: itemId,
      op: complete ? EntryOp.complete : EntryOp.add,
      amount: complete ? null : 1,
      lineId: line,
      visibility: shared ? EntryVisibility.shared : EntryVisibility.private,
      occurredOn: d(day),
      recordedAt: recordedAt ?? world.now,
      tz: 'UTC',
      idempotencyKey: 'done:$itemId:$day:$uid',
    );
    await store.appendEntries([e]);
    return e;
  }

  /// Writes [text] on [target], as the note sheet does (E12).
  Future<void> note(Entry target, String text) async {
    final data = await store.load();
    final item = data.items.firstWhere((i) => i.id == target.itemId);
    final es = [
      for (final e in data.entries)
        if (e.itemId == item.id) e,
    ];
    final ctx = WriteContext(
      userId: await me(),
      deviceId: await deviceId(),
      deviceZone: 'UTC',
      clock: FixedClock(world.now),
      zones: const _Utc(),
      newId: nid,
    );
    final written = writeNote(
      ctx,
      buildItemView(
        item.copyWith(
          versions: [
            for (final v in data.versions)
              if (v.itemId == item.id) v,
          ],
        ),
        entries: es,
        today: ctx.todayFor('UTC'),
      ),
      itemEntries: es,
      entryId: target.id,
      note: text,
    );
    await store.appendEntries(written.require);
  }

  Future<Entry> undo(Entry target) async {
    final uid = await me();
    final e = Entry(
      id: nid(),
      userId: uid,
      deviceId: await deviceId(),
      itemId: target.itemId,
      op: EntryOp.void_,
      visibility: target.visibility,
      occurredOn: target.occurredOn,
      recordedAt: world.now,
      tz: 'UTC',
      idempotencyKey: 'void:${target.id}',
      voids: target.id,
    );
    await store.appendEntries([e]);
    return e;
  }

  /// [itemId]'s periods from 15 to 17 Nov as this phone's screens judge
  /// them: its own entries plus other members' on shared items (SC1).
  Future<List<EvaluatedPeriod>> judged(String itemId) async {
    final data = await store.load();
    final items = data.assembledItems;
    return evaluateItem(
      item: items.firstWhere((i) => i.id == itemId),
      entries: entriesToJudge(items, data.entries, await store.othersEntries()),
      today: d('2026-11-17'),
      from: d('2026-11-15'),
      to: d('2026-11-17'),
    );
  }

  /// The 16 Nov period of [itemId], as [judged].
  Future<EvaluatedPeriod> monday(String itemId) async =>
      (await judged(itemId))
          .firstWhere((p) => p.occurrence.periodStart == d('2026-11-16'));

  /// Whose turn [itemId] is, as this phone's screens show it (SO3).
  Future<String?> turn(String itemId) async {
    final data = await store.load();
    final items = data.assembledItems;
    final item = items.firstWhere((i) => i.id == itemId);
    final judged = entriesToJudge(
      items,
      data.entries,
      await store.othersEntries(),
    );
    return turnsOf(
      buildItemView(
        item,
        entries: [
          for (final e in judged)
            if (e.itemId == itemId) e,
        ],
        today: occurredOnFor(world.now, 'UTC', const _Utc(), UserSettings()),
      ),
      await store.itemMembers(),
    )?.now;
  }

  /// Makes it [first]'s turn on [itemId] (SO3a).
  Future<void> giveTurn(String itemId, String? first) async {
    final data = await store.load();
    final ctx = WriteContext(
      userId: await me(),
      deviceId: await deviceId(),
      deviceZone: 'UTC',
      clock: FixedClock(world.now),
      zones: const _Utc(),
      newId: nid,
    );
    final version = startTurns(
      ctx,
      data.assembledItems.firstWhere((i) => i.id == itemId),
      first: first,
    ).require;
    await edit((b) => with_(b, versions: [...b.versions, version]));
  }

  Future<Item?> item(String id) async {
    for (final i in (await store.load()).items) {
      if (i.id == id) return i;
    }
    return null;
  }
}

/// [phones] sync a few times under the faults (in a new random order each
/// time if [shuffle]); then the world settles and must have converged.
Future<void> syncSome(
  World w,
  List<SimPhone> phones, {
  bool shuffle = false,
}) async {
  for (var i = 0; i < 4; i++) {
    for (final p in shuffle ? ([...phones]..shuffle(w.random)) : phones) {
      w.advance(const Duration(seconds: 3));
      await p.sync();
      if (w.chance(0.3)) w.commitOneHeld();
    }
  }
  await w.settle();
  await expectConverged(w);
}

/// Two people. u1 has phones a1 and a2 and the items i1 (just me), s1
/// (shared with u2) and t1 (together with u2's own copy tb1). u2 has the
/// phone b.
class People {
  People._(this.w, this.a1, this.a2, this.b);
  final World w;
  final SimPhone a1, a2, b;

  static Future<People> start(Faults faults, int seed) async {
    final w = World(seed: seed, pageSize: 7);
    final a1 = await w.phone('u1');
    final a2 = await w.phone('u1');
    final b = await w.phone('u2');
    for (final id in ['i1', 's1', 't1']) {
      await a1.create(id);
    }
    await b.create('tb1');
    await a1.done('s1', day: '2026-11-15'); // history before sharing
    await w.settle();
    w.server.acceptInvite('u2', w.server.createInvite('u1', 's1', 'shared'));
    w.server.acceptInvite(
      'u2',
      w.server.createInvite('u1', 't1', 'together'),
      itemId: 'tb1',
    );
    await w.settle();
    w.faults = faults;
    return People._(w, a1, a2, b);
  }

  /// Every phone syncs a few times, in random order, under the faults;
  /// then the world settles and must have converged.
  Future<void> syncAndSettle() => syncSome(w, w.phones, shuffle: true);

  void offline(List<SimPhone> phones, [bool off = true]) {
    for (final p in phones) {
      p.net.partitioned = off;
    }
  }
}

Future<List<String>> entryIds(SimPhone p, String table) async => [
  for (final r in await p.db.getAll('SELECT id FROM $table ORDER BY id'))
    r['id'] as String,
];

Future<String?> name(SimPhone p, String table, String id) async {
  final rows = await p.db.getAll('SELECT name FROM $table WHERE id = ?', [id]);
  return rows.isEmpty ? null : rows.single['name'] as String;
}

void main() {
  final runs = [
    (Faults.none, 1),
    for (var seed = 1; seed <= 6; seed++) (Faults.chaos, seed),
  ];

  for (final (faults, seed) in runs) {
    final exact = faults == Faults.none;
    group('$faults, seed $seed:', () {
      // ---- The rows of 9.8 ---------------------------------------------

      test('one shared occurrence done offline by both people keeps both '
          'entries (SY1, SY2)', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a1, s.b]);
        final mine = await s.a1.done('s1');
        final theirs = await s.b.done('s1');
        s.offline([s.a1, s.b], false);
        await s.syncAndSettle();

        expect(await s.a1.ids('entries'), contains(mine.id));
        expect(await s.a1.ids('shared_entries'), contains(theirs.id));
        expect(await s.b.ids('entries'), contains(theirs.id));
        expect(await s.b.ids('shared_entries'), contains(mine.id));
      });

      test('an offline double completion reconciles to one, credited the '
          'same on every phone (SC1, SY2)', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a1, s.b]);
        // u2 marks it first, but u1's phone uploads first.
        await s.b.done('s1', complete: true, recordedAt: t0);
        await s.a1.done(
          's1',
          complete: true,
          recordedAt: t0.add(const Duration(minutes: 1)),
        );
        s.offline([s.a1], false);
        await s.a1.sync();
        s.offline([s.b], false);
        await s.syncAndSettle();

        for (final p in s.w.phones) {
          final monday = await p.monday('s1');
          expect(monday.result.state, PeriodState.completed, reason: '$p');
          expect(monday.creditedTo, 'u2', reason: '$p');
        }
      });

      test(
        'two people offline do different lines of a shared list: every '
        'phone agrees on what was done and what is next (VR5, VR7)',
        () async {
          final s = await People.start(faults, seed);
          await s.a1.edit(
            (b) => with_(
              b,
              versions: [
                ...b.versions,
                simVersion('s1', 'u1').copyWith(
                  id: 'v-list',
                  createdAt: t0.add(const Duration(minutes: 1)),
                  schedule: Schedule(
                    Every(1, EveryUnit.day, d('2026-11-01')),
                    variations: Variations.list(const [
                      VariationLine('a', 'Deep'),
                      VariationLine('b', 'Quick'),
                    ], start: ListStart(d('2026-11-16'), 'a')),
                  ),
                ),
              ],
            ),
          );
          await s.syncAndSettle();
          s.offline([s.a1, s.b]);
          await s.a1.done('s1', complete: true, recordedAt: t0, line: 'a');
          await s.b.done(
            's1',
            complete: true,
            recordedAt: t0.add(const Duration(minutes: 1)),
            line: 'b',
          );
          s.offline([s.a1, s.b], false);
          await s.syncAndSettle();

          for (final p in s.w.phones) {
            final days = [
              for (final e in await p.judged('s1')) e.occurrence.name,
            ];
            // Both did Monday; the later one counts, so Tuesday is Deep.
            expect(days, [null, 'Quick', 'Deep'], reason: '$p');
          }
        },
      );

      test('a same-millisecond tie between two people is credited the same '
          'on every phone (SY6, fix list SH1)', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a1, s.b]);
        // The lower id wins, whatever the devices are called.
        await s.b.done('s1', complete: true, recordedAt: t0, id: 'tie-b');
        await s.a1.done('s1', complete: true, recordedAt: t0, id: 'tie-a');
        s.offline([s.a1, s.b], false);
        await s.syncAndSettle();

        for (final p in s.w.phones) {
          expect((await p.monday('s1')).creditedTo, 'u1', reason: '$p');
        }
      });

      test('a member\'s undo reopens the shared occurrence on every phone '
          '(SY3, E5)', () async {
        final s = await People.start(faults, seed);
        final theirs = await s.b.done('s1', complete: true);
        await s.syncAndSettle();
        expect((await s.a1.monday('s1')).result.state, PeriodState.completed);
        await s.b.undo(theirs);
        await s.syncAndSettle();

        for (final p in s.w.phones) {
          final monday = await p.monday('s1');
          expect(monday.result.state, isNot(PeriodState.completed));
          expect(monday.creditedTo, isNull, reason: '$p');
        }
      });

      test('an undo retracts only the voider\'s own entry (SY3)', () async {
        final s = await People.start(faults, seed);
        final e = await s.a1.done('i1');
        await s.syncAndSettle();
        await s.a2.undo(e); // the same person, on the other phone
        final theirs = await s.b.done('s1');
        await s.syncAndSettle();

        final undone = await s.a1.db.getAll(
          'SELECT id FROM entries WHERE voids = ?',
          [e.id],
        );
        expect(undone, hasLength(1));
        // u1 does not hold u2's entry as their own, so cannot void it.
        await expectLater(s.a1.undo(theirs), throwsA(isA<StorageViolation>()));
      });

      test('two edits to a shared definition: the later upload wins '
          '(SY4)', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a1, s.b]);
        await s.a1.rename('s1', name: 'from u1');
        await s.b.rename('s1', name: 'from u2');
        s.offline([s.a1]);
        s.offline([s.b], false);
        await s.b.sync();
        s.offline([s.a1], false);
        await s.syncAndSettle();

        final names = {
          for (final p in s.w.phones) await name(p, 'items', 's1'),
        };
        expect(names, hasLength(1));
        if (exact) expect(names.single, 'from u1');
      });

      test('SO3 every phone agrees whose turn it is, and the turn given '
          'last wins (SO3a)', () async {
        final s = await People.start(faults, seed);
        Future<Set<String?>> turns() async => {
          for (final p in s.w.phones) await p.turn('s1'),
        };
        expect(await turns(), {null});

        // Both say it at once, offline; u1 uploads last but said it first.
        s.offline([s.a1, s.b]);
        await s.a1.giveTurn('s1', 'u2');
        s.w.advance(const Duration(minutes: 1));
        await s.b.giveTurn('s1', 'u1');
        s.offline([s.b], false);
        await s.b.sync();
        s.offline([s.a1], false);
        await s.syncAndSettle();
        expect(await turns(), {'u1'});

        s.w.advance(const Duration(minutes: 1));
        final day = occurredOnFor(
          s.w.now,
          'UTC',
          const _Utc(),
          UserSettings(),
        ).toIso();
        final mine = await s.a1.done('s1', day: day, complete: true);
        await s.syncAndSettle();
        expect(await turns(), {'u2'});

        s.w.advance(const Duration(minutes: 1));
        await s.a1.undo(mine);
        await s.syncAndSettle();
        expect(await turns(), {'u1'});
      });

      test('Together copies never conflict', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a1, s.b]);
        await s.a1.rename('t1', name: 'mine');
        await s.b.rename('tb1', name: 'theirs');
        s.offline([s.a1, s.b], false);
        await s.syncAndSettle();

        expect(await name(s.a2, 'items', 't1'), 'mine');
        expect(await name(s.b, 'items', 'tb1'), 'theirs');
        expect(await name(s.b, 'partner_items', 't1'), 'mine');
      });

      test('clock skew: every phone folds entries in the same order '
          '(SY6, TX6)', () async {
        final s = await People.start(faults, seed);
        await s.a1.done('i1', day: '2026-11-16', recordedAt: t0);
        await s.a2.done(
          'i1',
          day: '2026-11-17',
          recordedAt: t0.subtract(const Duration(hours: 5)),
        );
        await s.syncAndSettle();

        Future<List<String>> folded(SimPhone p) async {
          final entries = (await p.store.load()).entries.toList()
            ..sort(Entry.compareForFold);
          return [for (final e in entries) e.id];
        }

        expect(await folded(s.a1), await folded(s.a2));
      });

      test(
        'period boundaries: the item zone travels unchanged (9.8)',
        () async {
          final s = await People.start(faults, seed);
          await s.syncAndSettle();
          expect((await s.b.item('s1'))!.timezone, 'Asia/Kolkata');
        },
      );

      test('a pause end set twice: the earliest wins, in either order '
          '(L4, TX29)', () async {
        final s = await People.start(faults, seed);
        final pause = Pause(
          id: 'p1',
          itemId: 'i1',
          from: d('2026-12-01'),
          createdAt: t0,
          createdBy: 'u1',
        );
        await s.a1.setPauses((p) => [...p, pause]);
        await s.syncAndSettle();

        s.offline([s.a1, s.a2]);
        await s.a1.setPauses((p) => [pause.close(d('2026-12-10'))]);
        await s.a2.setPauses((p) => [pause.close(d('2026-12-20'))]);
        s.offline([s.a1, s.a2], false);
        await s.a1.sync(); // the earlier end reaches the server first
        await s.syncAndSettle();

        for (final p in [s.a1, s.a2]) {
          expect((await p.rows('pauses')).single['to_date'], '2026-12-10');
        }
      });

      test('item metadata edited on two phones: per column, both '
          'stay', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a1, s.a2]);
        await s.a1.rename('i1', name: 'renamed');
        await s.a2.rename('i1', notes: 'a note');
        s.offline([s.a1, s.a2], false);
        await s.syncAndSettle();

        for (final p in [s.a1, s.a2]) {
          final i = (await p.item('i1'))!;
          expect(i.name, 'renamed');
          expect(i.notes, 'a note');
        }
      });

      test('a row the phone changed during a round keeps its change until '
          'it is sent (TX69)', () async {
        final s = await People.start(faults, seed);
        await s.a1.rename('i1', name: 'from a1');
        await s.a1.sync();
        s.w.faults = Faults.none;
        s.a1.net.partitioned = true;
        s.a2.net.beforePull = () => s.a2.rename('i1', name: 'from a2');
        await s.a2.sync();
        if (exact) expect(await name(s.a2, 'items', 'i1'), 'from a2');
        s.a1.net.partitioned = false;
        s.w.faults = faults;
        await s.syncAndSettle();

        // With faults, a1's rename may land later and win; the phones agree.
        if (exact) {
          for (final p in [s.a1, s.a2]) {
            expect(await name(p, 'items', 'i1'), 'from a2');
          }
        }
      });

      test('an item purged while another phone has unsent rows for it '
          '(9.4, L3)', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a2]);
        await s.a2.done('i1', day: '2026-11-03');
        await s.a1.store.purgeItem('i1', userId: 'u1');
        await s.a1.sync();
        s.offline([s.a2], false);
        await s.syncAndSettle();

        expect(await s.a2.item('i1'), isNull);
        expect(
          await s.a2.db.getAll("SELECT id FROM entries WHERE item_id = 'i1'"),
          isEmpty,
        );
        expect((await readPurgeLog(s.a2.db)).map((p) => p.itemId), ['i1']);
      });

      // ---- The other cases of TX62 -------------------------------------

      test('one occurrence done offline on two phones of one person writes '
          'one entry (E8)', () async {
        final s = await People.start(faults, seed);
        s.offline([s.a1, s.a2]);
        await s.a1.done('i1', day: '2026-11-01');
        await s.a2.done('i1', day: '2026-11-01');
        s.offline([s.a1, s.a2], false);
        await s.syncAndSettle();

        final rows = await s.a1.db.getAll(
          "SELECT id FROM entries WHERE idempotency_key = 'done:i1:2026-11-01:u1'",
        );
        expect(rows, hasLength(1));
      });

      test('a note written offline on two phones of one person keeps one '
          'entry (E12, E8)', () async {
        final s = await People.start(faults, seed);
        final e = await s.a1.done('i1', day: '2026-11-01');
        await s.syncAndSettle();
        s.offline([s.a1, s.a2]);
        await s.a1.note(e, 'one');
        await s.a2.note(e, 'two');
        s.offline([s.a1, s.a2], false);
        await s.syncAndSettle();

        for (final p in [s.a1, s.a2]) {
          final kept = EntryLog([
            for (final x in (await p.store.load()).entries)
              if (x.itemId == 'i1' && x.occurredOn == d('2026-11-01')) x,
          ]).effective;
          expect(kept, hasLength(1));
          expect(kept.single.note, isIn(['one', 'two']));
          expect(kept.single.recordedAt, e.recordedAt);
        }
        // The phone whose note gave way can still change it.
        final now = EntryLog([
          for (final x in (await s.a2.store.load()).entries)
            if (x.itemId == 'i1') x,
        ]).effective.last;
        await s.a2.note(now, 'three');
        await s.syncAndSettle();
        final last = EntryLog([
          for (final x in (await s.a1.store.load()).entries)
            if (x.itemId == 'i1') x,
        ]).effective;
        expect(last.single.note, 'three');
      });

      test('a push applied but not acknowledged is replayed '
          'harmlessly (TX73)', () async {
        final s = await People.start(faults, seed);
        await s.a1.done('i1', day: '2026-11-02');
        s.a1.killable.killAt(
          (sql, _) => sql.startsWith('DELETE FROM sync_outbox WHERE tx_id'),
        );
        await s.a1.sync(); // the server applied it; the phone died
        expect(await s.a1.store.outbox(), isNotEmpty);
        await s.syncAndSettle();
        expect(await s.a2.ids('entries'), await s.a1.ids('entries'));
      });

      test('a crash between applying a page and saving the cursor applies '
          'nothing twice (TX68)', () async {
        final s = await People.start(faults, seed);
        await s.a1.setTags([const Tag(id: 'tag1', name: 'x', createdBy: 'u1')]);
        await s.a1.done('i1', day: '2026-11-04');
        await s.a1.sync();
        s.a2.killable.killAt(
          (sql, args) =>
              sql.contains('local_state') &&
              args.contains(SyncEngine.cursorKey),
        );
        await s.a2.sync();
        await s.syncAndSettle();
        expect(await s.a2.ids('tags'), ['tag1']);
      });

      test('a save from a stale screen keeps rows pulled meanwhile '
          '(TX82)', () async {
        final s = await People.start(faults, seed);
        final screen = await s.a2.store.load();
        await s.a1.rename('i1', name: 'renamed on a1');
        await s.syncAndSettle();
        final next = with_(
          screen,
          items: [
            for (final i in screen.items)
              i.id == 'i1' ? i.copyWith(notes: () => 'from a stale screen') : i,
          ],
        );
        await s.a2.store.save(next, base: screen);
        await s.syncAndSettle();

        final i = (await s.a1.item('i1'))!;
        expect(i.name, 'renamed on a1');
        expect(i.notes, 'from a stale screen');
      });

      test(
        'joining fills in history; leaving forgets the item (TX80)',
        () async {
          final s = await People.start(faults, seed);
          // u1's entry from before the share came with the grant.
          expect(await s.b.ids('shared_entries'), hasLength(1));
          final kept = await s.b.done('s1', day: '2026-11-17');
          await s.syncAndSettle();
          s.offline([s.b]);
          await s.b.done('s1', day: '2026-11-01'); // never sent
          s.w.server.leaveItem('u2', 's1');
          s.offline([s.b], false);
          await s.syncAndSettle();

          expect(await s.b.item('s1'), isNull);
          expect(
            await s.b.db.getAll("SELECT id FROM entries WHERE item_id = 's1'"),
            isEmpty,
          );
          expect(await s.b.ids('shared_entries'), isNot(contains('s1')));
          // u1 still sees what u2 did before leaving (SO2).
          expect(await s.a1.ids('shared_entries'), [kept.id]);
        },
      );

      test('a purge on one phone reaches the member\'s phone', () async {
        final s = await People.start(faults, seed);
        await s.a1.store.purgeItem('s1', userId: 'u1');
        await s.syncAndSettle();
        expect(await s.b.item('s1'), isNull);
        expect(await s.b.ids('item_access'), isNot(contains('s1:u2')));
        expect(await s.b.ids('shared_entries'), isEmpty);
      });

      test(
        'a refusal holds the line once, then the rest go on (TX85)',
        () async {
          final s = await People.start(faults, seed);
          s.offline([s.b]);
          await s.b.done('s1', day: '2026-11-05'); // refused: s1 is purged
          await s.b.done('tb1', day: '2026-11-05');
          await s.a1.store.purgeItem('s1', userId: 'u1');
          await s.a1.sync();
          s.offline([s.b], false);
          await s.syncAndSettle();

          expect(await s.b.item('s1'), isNull);
          expect(
            s.w.server.rows('entries').map((r) => r['item_id']),
            contains('tb1'),
          );
        },
      );

      test('a phone offline past the retention window resets (9.4)', () async {
        final s = await People.start(faults, seed);
        await s.a1.setTags([
          const Tag(id: 'tag1', name: 'x', createdBy: 'u1'),
          const Tag(id: 'tag2', name: 'y', createdBy: 'u1'),
        ]);
        await s.syncAndSettle();
        s.offline([s.a2]);
        await s.a1.setTags([const Tag(id: 'tag2', name: 'z', createdBy: 'u1')]);
        await s.a1.store.purgeItem('i1', userId: 'u1');
        await s.a1.sync();
        s.w.server.pruneRemovals();
        await s.a2.done('t1', day: '2026-11-06'); // unsent through the reset
        s.offline([s.a2], false);
        await s.syncAndSettle();

        expect(await s.a2.ids('tags'), ['tag2']);
        expect(await s.a2.item('i1'), isNull);
      });

      // ---- Signing in (9.9, TX49, TX86) --------------------------------

      test('a phone used alone signs in and uploads everything, with no '
          'duplicates (TX49)', () async {
        final w = World(seed: seed, pageSize: 7);
        final p = await w.phone('u1', signedIn: false);
        for (final id in ['i1', 'i2']) {
          await p.create(id);
        }
        final e = await p.done('i1', day: '2026-11-14');
        await p.undo(e);
        await p.done('i1', day: '2026-11-15');
        await p.done('i2');
        await p.setTags([const Tag(id: 'tg', name: 'x', createdBy: localUser)]);
        await w.settle(); // signed out: nothing goes anywhere (TX70)
        expect(await p.store.outbox(), isEmpty);
        final before = await p.snapshot();

        w.faults = faults;
        expect(await p.signIn(), AccountMove.moved);
        await syncSome(w, [p]);

        // A new phone of the account pulls exactly what this one had, once
        // each, now the account's.
        final fresh = await w.phone('u1');
        await w.settle();
        for (final table in ['items', 'item_versions', 'entries', 'tags']) {
          expect(await fresh.ids(table), [
            for (final r in before[table]!) r['id'] as String,
          ], reason: table);
        }
        for (final r in await fresh.rows('entries')) {
          expect(r['user_id'], 'u1');
        }
        expect(await fresh.ids('entries'), hasLength(4));
      });

      test('a second phone signing in to an account with data pulls it and '
          'adds its own (TX49)', () async {
        final w = World(seed: seed, pageSize: 7);
        final a1 = await w.phone('u1');
        await a1.create('i1');
        await a1.done('i1');
        await w.settle();
        final a2 = await w.phone('u1', signedIn: false);
        await a2.create('i2');
        final mine = await a2.done('i2');
        w.faults = faults;

        expect(await a2.signIn(), AccountMove.moved);
        await syncSome(w, [a1, a2]);

        for (final p in [a1, a2]) {
          expect(await p.ids('items'), ['i1', 'i2']);
          expect(await p.ids('entries'), hasLength(2));
          expect(await p.ids('entries'), contains(mine.id));
        }
      });

      test('signing in again to the same account carries on (TX86)', () async {
        final w = World(seed: seed, pageSize: 7);
        final p = await w.phone('u1');
        await p.create('i1');
        await w.settle();
        w.faults = faults;
        p.net.partitioned = true; // changes made while away
        final e = await p.done('i1');
        await p.sync();

        expect(await p.signIn(), AccountMove.alreadyThis);
        p.net.partitioned = false;
        await syncSome(w, [p]);
        final fresh = await w.phone('u1');
        await w.settle();
        expect(await fresh.ids('entries'), [e.id]);
      });
    });
  }

  test('L2c a pause on a Shared item reaches everyone on it, and any of them '
      'ends it', () async {
    final w = World();
    final a = await w.phone('u1');
    final b = await w.phone('u2');
    await a.create('s1');
    await a.create('i1');
    Pause on(String id, String? item, String by) => Pause(
      id: id,
      itemId: item,
      from: d('2026-11-16'),
      createdAt: t0,
      createdBy: by,
    );
    // From before it was shared, so what came then agrees too.
    await a.setPauses((_) => [on('old', 's1', 'u1').close(d('2026-11-16'))]);
    await w.settle();
    w.server.acceptInvite('u2', w.server.createInvite('u1', 's1', 'shared'));
    await w.settle();
    expect(await b.ids('pauses'), ['old']);

    await b.setPauses((ps) => [...ps, on('p1', 's1', 'u2')]);
    await a.setPauses((ps) => [...ps, on('mine', 'i1', 'u1')]);
    await b.setPauses((ps) => [...ps, on('all', null, 'u2')]);
    await w.settle();
    // One on an item of one's own, or of everything, stays one's own.
    expect(await a.ids('pauses'), ['mine', 'old', 'p1']);
    expect(await b.ids('pauses'), ['all', 'old', 'p1']);

    await a.setPauses(
      (ps) => [for (final p in ps) p.id == 'p1' ? p.close(d('2026-11-18')) : p],
    );
    await w.settle();
    for (final p in [a, b]) {
      final row = (await p.rows('pauses')).singleWhere((r) => r['id'] == 'p1');
      expect((row['to_date'], row['created_by']), ('2026-11-18', 'u2'));
      expect(await p.store.outbox(), isEmpty);
    }
  });

  test('SC1a a member is sent the creator\'s week start, and no other '
      'setting', () async {
    final w = World();
    final a = await w.phone('u1');
    final b = await w.phone('u2');
    Future<void> set(SimPhone p, UserSettings s) async => p.edit(
      (x) => x.copyWith(
        settings: [
          for (final r in x.settings)
            if (r.userId != p.uid) r,
          ...SettingRow.of(p.uid, s, w.now),
        ],
      ),
    );
    Future<UserSettings> held(SimPhone p) async =>
        SettingRow.toSettings(p.uid, (await p.store.load()).settings);

    final sunday = UserSettings(dayStartHour: 4)
        .withWeekStart(DateTime.sunday, d('2026-10-01'));
    await set(a, sunday);
    await set(b, UserSettings(clock24: true));
    await a.create('s1');
    await w.settle();
    expect((await held(b)).others, isEmpty);

    w.server.acceptInvite('u2', w.server.createInvite('u1', 's1', 'shared'));
    await w.settle();
    Future<int> weekOn(SimPhone p) async {
      final item = (await p.store.load()).items.singleWhere(
        (i) => i.id == 's1',
      );
      return (await held(p)).weeksOf(item).weekStartOn(d('2027-01-06'));
    }

    expect((await held(b)).weekStart, DateTime.monday);
    expect(await weekOn(b), DateTime.sunday);
    expect(
      {
        for (final r in await b.rows('settings'))
          if (r['user_id'] == 'u1') r['key'],
      },
      {'weekStart', 'weekStartChanges'},
    );
    // The creator is told nothing of the member's.
    expect((await held(a)).others, isEmpty);

    // Changed later, and the member's own change sends nothing of it back.
    await set(a, sunday.withWeekStart(DateTime.saturday, d('2026-12-01')));
    await set(b, (await held(b)).copyWith(snoozeMinutes: 5));
    await w.settle();
    expect(await weekOn(b), DateTime.saturday);
    expect(await weekOn(a), DateTime.saturday);
    expect(await b.store.outbox(), isEmpty);
  });

  test('SO10 after a pair ends, either copy can be used for another', () async {
    final w = World();
    final a = await w.phone('u1');
    final b = await w.phone('u2');
    w.server
      ..setProfile('u1', 'Asha')
      ..setProfile('u2', 'Sam');
    await a.create('t1');
    await b.create('tb1');
    await w.settle();
    Future<TogetherView?> view(SimPhone p, String itemId) async => togetherView(
      me: p.uid,
      item: (await p.store.load()).items.singleWhere((i) => i.id == itemId),
      entries: const [],
      social: await p.store.loadSocial(),
      today: d('2026-11-16'),
    );

    w.server.acceptInvite(
      'u2',
      w.server.createInvite('u1', 't1', 'together'),
      itemId: 'tb1',
    );
    await w.settle();
    final first = (await view(a, 't1'))!.pairing.id;
    w.server.leavePairing('u2', first);
    await w.settle();
    expect(await view(a, 't1'), isNull);

    // Sam asks this time.
    w.server.acceptInvite(
      'u1',
      w.server.createInvite('u2', 'tb1', 'together'),
      itemId: 't1',
    );
    await w.settle();
    for (final (p, id) in [(a, 't1'), (b, 'tb1')]) {
      final v = (await view(p, id))!;
      expect(v.pairing.id, isNot(first));
      expect(v.waiting, isFalse);
    }
  });

  test('SO7 SO8 a pairing reaches both phones as a Together item', () async {
    final w = World();
    final a = await w.phone('u1');
    final b = await w.phone('u2');
    w.server.setProfile('u1', 'Asha');
    w.server.setProfile('u2', 'Sam');
    await a.create('t1');
    await b.create('tb1');
    await w.settle();
    final token = w.server.createInvite(
      'u1',
      't1',
      'together',
      goal: const PairGoal(20).toJson(),
    );
    w.server.acceptInvite('u2', token, itemId: 'tb1');
    await a.done('t1', day: '2026-11-15');
    await b.done('tb1', day: '2026-11-15');
    await b.done('tb1', day: '2026-11-16');
    await w.settle();

    Future<TogetherView> viewOn(SimPhone p, String itemId) async {
      final data = await p.store.load();
      return togetherView(
        me: p.uid,
        item: data.items.singleWhere((i) => i.id == itemId),
        entries: data.entries,
        social: await p.store.loadSocial(),
        today: d('2026-11-16'),
      )!;
    }

    final mine = await viewOn(a, 't1');
    expect(mine.partnerName, 'Sam');
    expect(mine.partnerItem?.id, 'tb1');
    expect((mine.mine, mine.theirs, mine.goal?.perMonth), (1, 2, 20));
    final theirs = await viewOn(b, 'tb1');
    expect(theirs.partnerName, 'Asha');
    expect((theirs.mine, theirs.theirs), (2, 1));
  });

  // ---- Random runs ----------------------------------------------------

  // TEND_SIM_RUNS=500 dart test test/sync_sim_test.dart for a longer hunt.
  final randomRuns =
      int.tryParse(Platform.environment['TEND_SIM_RUNS'] ?? '') ?? 25;
  for (var seed = 1; seed <= randomRuns; seed++) {
    test('random run $seed converges', () async {
      final s = await People.start(Faults.chaos, seed);
      final w = s.w;
      final r = w.random;
      final purged = <String>{};
      final left = <String>{};

      Future<void> act(SimPhone p) async {
        final items = [
          for (final i in (await p.store.load()).items)
            if (!purged.contains(i.id)) i.id,
        ];
        if (items.isEmpty) return;
        final itemId = items[r.nextInt(items.length)];
        switch (r.nextInt(10)) {
          case 0 || 1 || 2:
            await p.done(
              itemId,
              day: '2026-11-1${r.nextInt(5)}',
              shared: r.nextBool(),
            );
          case 3:
            final own = (await p.store.load()).entries
                .where((e) => e.op != EntryOp.void_)
                .toList();
            if (own.isNotEmpty) await p.undo(own[r.nextInt(own.length)]);
          case 4 || 5:
            await p.rename(
              itemId,
              name: r.nextBool() ? '${p.name} ${r.nextInt(99)}' : null,
              notes: r.nextBool() ? 'note ${r.nextInt(99)}' : null,
            );
          case 6:
            if (p.uid == 'u1') {
              await p.setTags([
                for (var t = 0; t < 3; t++)
                  if (r.nextBool())
                    Tag(id: 'tag$t', name: 'n${r.nextInt(9)}', createdBy: 'u1'),
              ]);
            }
          case 7:
            await p.setPauses(
              (ps) => ps.isEmpty
                  ? [
                      Pause(
                        id: 'pause-${p.uid}',
                        itemId: null,
                        from: d('2026-12-01'),
                        createdAt: t0,
                        createdBy: p.uid,
                      ),
                    ]
                  : [
                      for (final x in ps)
                        x.close(d('2026-12-${10 + r.nextInt(15)}')),
                    ],
            );
          case 8:
            if (p.uid == 'u1' && itemId == 'i1' && r.nextInt(4) == 0) {
              await p.store.purgeItem('i1', userId: 'u1');
              purged.add('i1');
            } else if (p.uid == 'u2' &&
                itemId == 's1' &&
                left.isEmpty &&
                r.nextInt(4) == 0) {
              try {
                w.server.leaveItem('u2', 's1');
                left.add('s1');
              } on SyncError {
                // not a member any more
              }
            }
          default:
            p.net.partitioned = r.nextInt(3) == 0;
        }
      }

      for (var step = 0; step < 60; step++) {
        final p = w.phones[r.nextInt(w.phones.length)];
        w.advance(Duration(seconds: 1 + r.nextInt(30)));
        switch (r.nextInt(6)) {
          case 0 || 1 || 2:
            try {
              await act(p);
            } on StorageViolation {
              // a screen would not have offered it
            }
          case 3:
            await p.sync();
          case 4:
            w.commitOneHeld();
          default:
            p.killable.killAfter(r.nextInt(40));
            await p.sync();
            p.killable.disarm();
        }
      }
      await w.settle();
      await expectConverged(w);
    });
  }
}
