// Shared items, "one of us does it" (12.2, v0.3 step 1): judged on every
// member's entries, credited to the earliest, counted per member.
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  Item shared(Schedule s, {List<Track>? tracks}) =>
      item([ver(s, tracks: tracks)], mode: ItemMode.shared);

  List<EvaluatedPeriod> judge(
    Item it,
    List<Entry> es, {
    String from = mon,
    String to = mon,
    String today = wed,
  }) => evaluateItem(
    item: it,
    entries: es,
    today: d(today),
    from: d(from),
    to: d(to),
  );

  Entry by(
    String user,
    EntryOp op, {
    String on = mon,
    num? amount,
    int sec = 0,
    String device = 'd1',
    String? voids,
    String? id,
  }) => en(
    op,
    on: on,
    user: user,
    device: user == 'u1' ? device : 'd-$user',
    amount: amount,
    voids: voids,
    id: id,
    recordedAt: t0.add(Duration(seconds: sec)),
  );

  group('SC1 a shared item is met by any member', () {
    test('SC1 the other member\'s done meets my shared item', () {
      final out = judge(shared(daily()), [by('u2', EntryOp.complete)]);
      expect(out.single.result.state, PeriodState.completed);
    });

    test('SC1 two members both done the same day: kept, counted once', () {
      final it = shared(daily());
      final out = judge(
        it,
        [
          by('u1', EntryOp.complete, sec: 10),
          by('u2', EntryOp.complete, sec: 20),
        ],
        to: tue,
        today: tue,
      );
      expect(out.map((p) => p.result.state), [
        PeriodState.completed,
        PeriodState.open,
      ]);
    });

    test('SC1 members\' counts add up toward one target', () {
      final it = shared(weekly, tracks: [count(3)]);
      final out = judge(it, [
        by('u1', EntryOp.add, amount: 2, sec: 1),
        by('u2', EntryOp.add, amount: 1, sec: 2, on: tue),
      ]);
      expect(out.single.result.progress, 3);
      expect(out.single.result.state, PeriodState.completed);
    });
  });

  group('SY2 credit', () {
    test('SY2 an offline double completion is credited to the earlier '
        'recordedAt, whichever arrived first', () {
      final it = shared(daily());
      final mine = by('u1', EntryOp.complete, sec: 50);
      final theirs = by('u2', EntryOp.complete, sec: 40);
      expect(judge(it, [mine, theirs]).single.creditedTo, 'u2');
      expect(judge(it, [theirs, mine]).single.creditedTo, 'u2');
    });

    test('SY2 SY6 a tie on recordedAt is broken by entry id, never by the '
        'device, which a received entry lacks (SH1)', () {
      final it = shared(daily());
      final mine = by('u1', EntryOp.complete, sec: 5, id: 'a', device: 'zz');
      final theirs = by('u2', EntryOp.complete, sec: 5, id: 'b');
      // On Sam's phone my entry arrives with no device; on mine, his does.
      final onSams = mine.copyWith(deviceId: '');
      final onMine = theirs.copyWith(deviceId: '');
      expect(judge(it, [mine, onMine]).single.creditedTo, 'u1');
      expect(judge(it, [onSams, theirs]).single.creditedTo, 'u1');
    });

    test('SY2 a counted period is credited to whoever reached the target', () {
      final it = shared(weekly, tracks: [count(3)]);
      final out = judge(it, [
        by('u1', EntryOp.add, amount: 2, sec: 1),
        by('u2', EntryOp.add, amount: 1, sec: 2),
        by('u1', EntryOp.add, amount: 1, sec: 3),
      ]);
      expect(out.single.creditedTo, 'u2');
    });

    test('SY2 no credit on an open period or on a just-me item', () {
      expect(
        judge(shared(weekly, tracks: [count(3)]), [
          by('u1', EntryOp.add, amount: 1),
        ]).single.creditedTo,
        isNull,
      );
      expect(
        judge(item([ver(daily())]), [
          by('u1', EntryOp.complete),
        ]).single.creditedTo,
        isNull,
      );
    });
  });

  group('SY3 in the fold', () {
    test(
      'SY3 another member\'s void of my entry is ignored; my own counts',
      () {
        final it = shared(daily());
        final mine = by('u1', EntryOp.complete, sec: 1, id: 'mine');
        final theirVoid = by('u2', EntryOp.void_, sec: 2, voids: 'mine');
        expect(
          judge(it, [mine, theirVoid], today: mon).single.result.state,
          PeriodState.completed,
        );
        final myVoid = by('u1', EntryOp.void_, sec: 3, voids: 'mine');
        expect(
          judge(it, [mine, theirVoid, myVoid], today: mon).single.result.state,
          PeriodState.open,
        );
      },
    );
  });

  test('SO6 completed periods per member over the days passed', () {
    final it = shared(daily());
    final out = judge(it, [
      by('u1', EntryOp.complete, on: mon, sec: 1),
      by('u2', EntryOp.complete, on: tue, sec: 2),
      by('u2', EntryOp.complete, on: wed, sec: 3),
      by('u1', EntryOp.complete, on: wed, sec: 4),
    ], to: wed);
    expect(doneCounts(out), {'u1': 1, 'u2': 2});
  });

  group('SY2 who a done entry is credited to', () {
    ItemView viewOf(Item it, List<Entry> es, String today) =>
        buildItemView(it, entries: es, today: d(today));

    test('SY2 the earlier member, whichever entry is asked about', () {
      final mine = by('u1', EntryOp.complete, sec: 20);
      final theirs = by('u2', EntryOp.complete, sec: 10);
      final v = viewOf(shared(daily()), [theirs, mine], mon);
      expect(creditOfEntry(v, mine), 'u2');
      expect(creditOfEntry(v, theirs), 'u2');
    });

    test('SY2 another day\'s entry is not mixed in', () {
      final theirs = by('u2', EntryOp.complete);
      final mine = by('u1', EntryOp.complete, on: tue, sec: 5);
      final v = viewOf(shared(daily()), [theirs, mine], tue);
      expect(creditOfEntry(v, theirs), 'u2');
      expect(creditOfEntry(v, mine), 'u1');
    });

    test('an item with no schedule: whoever wrote it', () {
      final theirs = by('u2', EntryOp.complete);
      final v = viewOf(shared(const Schedule(AsNeeded())), [theirs], mon);
      expect(creditOfEntry(v, theirs), 'u2');
    });
  });

  group('SO6 who did it', () {
    List<(String, String)> did(Item it, List<Entry> es, String today) => [
      for (final x in whoDidIt(buildItemView(it, entries: es, today: d(today))))
        (x.on.toIso(), x.userId),
    ];

    test('SO6 newest first, a double completion once, credited to the '
        'earlier (SY2)', () {
      expect(
        did(shared(daily()), [
          by('u1', EntryOp.complete, sec: 5),
          by('u1', EntryOp.complete, on: tue, sec: 30),
          by('u2', EntryOp.complete, on: tue, sec: 20),
        ], tue),
        [(tue, 'u2'), (mon, 'u1')],
      );
    });

    test('SO6 a count is one time, on the day it reached the target', () {
      expect(
        did(shared(weekly, tracks: [count(3)]), [
          by('u1', EntryOp.add, amount: 2, sec: 1),
          by('u2', EntryOp.add, amount: 1, sec: 2, on: tue),
        ], wed),
        [(tue, 'u2')],
      );
    });

    test('an item with no schedule: every time it was done', () {
      expect(
        did(shared(const Schedule(AsNeeded())), [
          by('u2', EntryOp.complete, sec: 1),
          by('u1', EntryOp.complete, sec: 2),
        ], mon),
        [(mon, 'u1'), (mon, 'u2')],
      );
    });
  });
}
