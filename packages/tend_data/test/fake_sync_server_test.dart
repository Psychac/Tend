import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:test/test.dart';

/// The parts of [FakeSyncServer] the contract scenarios do not reach:
/// paging, the horizon, and reset (tech spec 9.4, TX78, TX79).
PushChange tag(String id, {String user = 'u1'}) => PushChange(
  table: 'tags',
  rowId: id,
  op: OutboxOp.put,
  data: {'id': id, 'name': id, 'created_by': user},
);

/// Pulls every page from [cursor] and returns the changes and the cursor.
Future<(List<PulledChange>, String?)> pullAll(
  SyncServer s,
  String? cursor,
) async {
  final out = <PulledChange>[];
  var pages = 0;
  while (true) {
    final page = await s.pull(cursor);
    out.addAll(page.changes);
    cursor = page.cursor;
    pages++;
    if (page.done) break;
    if (pages > 100) fail('pull never finished');
  }
  return (out, cursor);
}

List<String> ids(List<PulledChange> changes) => [
  for (final c in changes)
    switch (c) {
      PulledRow() => '${c.table}/${c.id}',
      PulledRemoval() => '-${c.table}/${c.rowId}',
    },
];

/// A push refused with the Postgres error [code].
Matcher refusedWith(String code) =>
    throwsA(isA<SyncError>().having((e) => e.code, 'code', code));

void main() {
  test('TX79 pages: small pages add up to the same as one big page', () async {
    final small = FakeSyncServer(pageSize: 2);
    final big = FakeSyncServer();
    for (final s in [small, big]) {
      for (var i = 0; i < 7; i++) {
        await s.as('u1').push([tag('t$i')]);
      }
    }

    final (pagedChanges, _) = await pullAll(small.as('u1'), null);
    final (allChanges, _) = await pullAll(big.as('u1'), null);
    expect(ids(pagedChanges), ids(allChanges));
    expect(pagedChanges, hasLength(7));

    var pages = 0;
    String? cursor;
    do {
      final page = await small.as('u1').pull(cursor);
      expect(page.changes.length, lessThanOrEqualTo(2));
      cursor = page.cursor;
      pages++;
      if (page.done) break;
    } while (true);
    expect(pages, 4);
  });

  test('QS95 a pull asks for at most so many changes', () async {
    final s = FakeSyncServer();
    for (var i = 0; i < 7; i++) {
      await s.as('u1').push([tag('t$i')]);
    }
    final seen = <String>[];
    String? cursor;
    while (true) {
      final page = await s.as('u1').pull(cursor, limit: 3);
      expect(page.changes.length, lessThanOrEqualTo(3));
      seen.addAll(ids(page.changes));
      cursor = page.cursor;
      if (page.done) break;
    }
    expect(seen, hasLength(7));
  });

  test(
    'TX79 a change made between two pages comes with the next pull',
    () async {
      final s = FakeSyncServer(pageSize: 2);
      for (var i = 0; i < 4; i++) {
        await s.as('u1').push([tag('t$i')]);
      }
      final first = await s.as('u1').pull(null);
      expect(first.done, isFalse);

      await s.as('u1').push([tag('t0', user: 'u1')..data!['name'] = 'renamed']);
      await s.as('u1').push([tag('late')]);

      final (rest, cursor) = await pullAll(s.as('u1'), first.cursor);
      final (next, _) = await pullAll(s.as('u1'), cursor);
      final all = ids([...first.changes, ...rest, ...next]);
      expect(all.toSet(), {
        'tags/t0',
        'tags/t1',
        'tags/t2',
        'tags/t3',
        'tags/late',
      });
      final t0 = [
        ...first.changes,
        ...rest,
        ...next,
      ].whereType<PulledRow>().lastWhere((r) => r.id == 't0');
      expect(t0.row['name'], 'renamed');
    },
  );

  test(
    'TX78 a pull stops before a transaction still open, and loses nothing',
    () async {
      final s = FakeSyncServer();
      await s.as('u1').push([tag('before')]);
      final held = s.hold('u1', [tag('held')]);
      await s.as('u1').push([tag('after')]);

      final (first, cursor) = await pullAll(s.as('u1'), null);
      expect(ids(first), ['tags/before']);

      held.commit();
      final (second, _) = await pullAll(s.as('u1'), cursor);
      expect(ids(second).toSet(), {'tags/held', 'tags/after'});
    },
  );

  test('a pull with nothing new is empty and done', () async {
    final s = FakeSyncServer();
    await s.as('u1').push([tag('t1')]);
    final (_, cursor) = await pullAll(s.as('u1'), null);
    final page = await s.as('u1').pull(cursor);
    expect(page.changes, isEmpty);
    expect(page.done, isTrue);
  });

  test('a cursor older than the kept removals gets a reset', () async {
    final s = FakeSyncServer();
    await s.as('u1').push([tag('t1')]);
    final (_, old) = await pullAll(s.as('u1'), null);
    await s.as('u1').push([tag('t2')]);
    s.pruneRemovals();

    final page = await s.as('u1').pull(old);
    expect(page.reset, isTrue);

    final (all, _) = await pullAll(s.as('u1'), null);
    expect(ids(all), ['tags/t1', 'tags/t2']);
  });

  test('nobody pulls another person\'s own rows', () async {
    final s = FakeSyncServer();
    await s.as('u1').push([tag('t1')]);
    final (theirs, _) = await pullAll(s.as('u2'), null);
    expect(theirs, isEmpty);
  });

  test('an unknown table or function is refused', () async {
    final s = FakeSyncServer();
    await expectLater(
      s.as('u1').push([
        const PushChange(table: 'nope', rowId: 'x', op: OutboxOp.put, data: {}),
      ]),
      refusedWith('42P01'),
    );
    await expectLater(
      s.as('u1').push([
        const PushChange(
          table: 'items',
          rowId: 'x',
          op: OutboxOp.call,
          data: {'fn': 'drop_everything', 'args': {}},
        ),
      ]),
      refusedWith('42883'),
    );
  });

  test('QS56 a push of more than the server takes is refused', () async {
    final s = FakeSyncServer();
    await expectLater(
      s.as('u1').push([for (var i = 0; i <= maxPushChanges; i++) tag('t$i')]),
      refusedWith('22023'),
    );
    await s.as('u1').push([
      for (var i = 0; i < maxPushChanges; i++) tag('t$i'),
    ]);
    final (all, _) = await pullAll(s.as('u1'), null);
    expect(all, hasLength(maxPushChanges));
    expect(
      () => SyncTuning(maxPushSize: maxPushChanges + 1),
      throwsA(isA<AssertionError>()),
    );
    expect(const SyncTuning().maxPushSize, maxPushChanges);
  });

  test('pages travel as JSON unchanged', () async {
    final s = FakeSyncServer(pageSize: 1);
    await s.as('u1').push([tag('t1'), tag('t2')]);
    final page = await s.as('u1').pull(null);
    final back = PullPage.fromJson(page.toJson());
    expect(back.cursor, page.cursor);
    expect(back.done, page.done);
    expect(ids(back.changes), ids(page.changes));
    expect(PullPage.fromJson(const PullPage.reset().toJson()).reset, isTrue);
  });
}
