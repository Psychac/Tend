import 'dart:math';

import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

final base = DateTime.utc(2026, 11, 19, 8, 0);
LocalDate d(String iso) => LocalDate.parse(iso);

int _n = 0;

Entry e({
  String? id,
  EntryOp op = EntryOp.add,
  num? amount,
  String on = '2026-11-19',
  int sec = 0,
  String device = 'd1',
  String? trackId,
  String? key,
  String? voids,
  String? forPeriod,
  String? subItemId,
}) {
  final n = ++_n;
  final eid = id ?? 'e$n';
  return Entry(
    id: eid,
    userId: 'u1',
    deviceId: device,
    itemId: 'i1',
    trackId: trackId,
    subItemId: subItemId,
    op: op,
    amount: amount,
    occurredOn: d(on),
    recordedAt: base.add(Duration(seconds: sec)),
    tz: 'UTC',
    idempotencyKey: key ?? 'k-$eid',
    voids: voids,
    forPeriod: forPeriod == null ? null : d(forPeriod),
  );
}

num day(Iterable<Entry> es, String on, {String track = 't'}) =>
    dayProgress(es, d(on), trackId: track, defaultTrackId: 't');

num period(
  Iterable<Entry> es, {
  Aggregation agg = Aggregation.sum,
  String track = 't',
}) => periodProgress(es, trackId: track, defaultTrackId: 't', aggregation: agg);

void main() {
  group('day progress (E1)', () {
    test('E1 add increments the day', () {
      final es = [e(amount: 2), e(amount: 3, sec: 1)];
      expect(day(es, '2026-11-19'), 5);
    });

    test('E1 set replaces what came before it', () {
      final es = [e(amount: 5), e(op: EntryOp.set, amount: 2, sec: 1)];
      expect(day(es, '2026-11-19'), 2);
    });

    test('E1 add after set builds on the set value', () {
      final es = [e(op: EntryOp.set, amount: 2), e(amount: 3, sec: 1)];
      expect(day(es, '2026-11-19'), 5);
    });

    test('E1 set 0 clears the day', () {
      final es = [e(amount: 5), e(op: EntryOp.set, amount: 0, sec: 1)];
      expect(day(es, '2026-11-19'), 0);
    });

    test('E1 set applies only to its own day, never the whole week', () {
      final es = [
        e(amount: 5, on: '2026-11-18'),
        e(op: EntryOp.set, amount: 1, on: '2026-11-19'),
      ];
      expect(day(es, '2026-11-18'), 5);
      expect(day(es, '2026-11-19'), 1);
    });

    test('E1 order is (recordedAt, deviceId, id), not list order', () {
      final first = e(op: EntryOp.set, amount: 9, device: 'a');
      final second = e(op: EntryOp.set, amount: 4, device: 'b');
      expect(day([second, first], '2026-11-19'), 4);
      expect(day([first, second], '2026-11-19'), 4);
    });

    test('E1 other tracks and other ops are ignored', () {
      final es = [
        e(amount: 2, trackId: 'other'),
        e(op: EntryOp.complete),
        e(op: EntryOp.skip),
        e(amount: 3),
      ];
      expect(day(es, '2026-11-19'), 3);
    });

    test('E1 an entry with no track counts for the default track', () {
      expect(day([e(amount: 2)], '2026-11-19', track: 't'), 2);
      expect(day([e(amount: 2)], '2026-11-19', track: 'other'), 0);
    });

    test('E1 a day with no entries has no progress', () {
      expect(day(const [], '2026-11-19'), 0);
    });
  });

  group('period progress (E2, G2, RT2)', () {
    final es = [
      e(amount: 2, on: '2026-11-16'),
      e(amount: 3, on: '2026-11-16', sec: 1),
      e(amount: 4, on: '2026-11-18'),
      e(op: EntryOp.set, amount: 0, on: '2026-11-19'),
    ];

    test('E2 sum adds the day values', () {
      expect(period(es), 9);
    });

    test('G2 distinctDays counts days with progress above zero', () {
      expect(period(es, agg: Aggregation.distinctDays), 2);
    });

    test('G2 three entries on one day are one day', () {
      final one = [e(amount: 1), e(amount: 1, sec: 1), e(amount: 1, sec: 2)];
      expect(period(one, agg: Aggregation.distinctDays), 1);
    });

    test('RT2 latest is the last day value', () {
      final r = [
        e(op: EntryOp.set, amount: 2, on: '2026-11-16'),
        e(op: EntryOp.set, amount: 5, on: '2026-11-18'),
      ];
      expect(period(r, agg: Aggregation.latest), 5);
    });

    test('RT2 the latest set in a day wins', () {
      final r = [
        e(op: EntryOp.set, amount: 2),
        e(op: EntryOp.set, amount: 4, sec: 1),
      ];
      expect(period(r, agg: Aggregation.latest), 4);
    });

    test('RT2 average is over the days that have a value', () {
      final r = [
        e(op: EntryOp.set, amount: 2, on: '2026-11-16'),
        e(op: EntryOp.set, amount: 4, on: '2026-11-18'),
      ];
      expect(period(r, agg: Aggregation.average), 3);
    });

    test('E2 an empty period has zero progress under every aggregation', () {
      for (final a in Aggregation.values) {
        expect(period(const [], agg: a), 0, reason: a.name);
      }
    });
  });

  group('targets and completion (G1, E3)', () {
    test('G1 atLeast is met at and above the value', () {
      const t = Target(Comparator.atLeast, 3);
      expect(targetMet(t, 2), isFalse);
      expect(targetMet(t, 3), isTrue);
      expect(targetMet(t, 4), isTrue);
    });

    test('G1 atMost is met at and below the value', () {
      const t = Target(Comparator.atMost, 2);
      expect(targetMet(t, 2), isTrue);
      expect(targetMet(t, 3), isFalse);
    });

    test('E3 a complete entry is a whole completion', () {
      expect(hasComplete([e(op: EntryOp.complete)]), isTrue);
      expect(hasComplete([e(amount: 1)]), isFalse);
    });

    test('E3 numeric entries beside a complete are still progress', () {
      final es = [e(op: EntryOp.complete), e(amount: 2, sec: 1)];
      expect(hasComplete(es), isTrue);
      expect(day(es, '2026-11-19'), 2);
    });

    test('C1 checking a sub-item is not a whole completion', () {
      expect(hasComplete([e(op: EntryOp.complete, subItemId: 's1')]), isFalse);
    });

    test('E3 a complete for another track does not count for this one', () {
      final es = [e(op: EntryOp.complete, trackId: 'other')];
      expect(hasComplete(es, trackId: 't'), isFalse);
      expect(hasComplete(es, trackId: 'other'), isTrue);
    });
  });

  group('resolutions (E9)', () {
    test('E9 the latest skip, fail or cancel wins', () {
      final skip = e(op: EntryOp.skip);
      final fail = e(op: EntryOp.fail, sec: 1);
      expect(latestResolution([skip, fail])!.id, fail.id);
      expect(
        latestResolution([fail, skip, e(op: EntryOp.cancel, sec: 2)])!.op,
        EntryOp.cancel,
      );
    });

    test('E9 no resolution gives null', () {
      expect(latestResolution([e(amount: 1)]), isNull);
    });
  });

  group('the entry log (E5, E6, E8, E10, E11)', () {
    test('E5 a void removes the entry it names', () {
      final a = e(id: 'a', amount: 2);
      final v = e(op: EntryOp.void_, voids: 'a', sec: 1);
      final log = EntryLog([a, v]);
      expect(log.effective, isEmpty);
      expect(log.all.length, 2);
    });

    test('E5 a void cannot itself be voided', () {
      final a = e(id: 'a', amount: 2);
      final v = e(id: 'v', op: EntryOp.void_, voids: 'a', sec: 1);
      final vv = e(op: EntryOp.void_, voids: 'v', sec: 2);
      expect(EntryLog([a, v, vv]).effective, isEmpty);
    });

    test('E5 to undo a void, write a new entry', () {
      final a = e(id: 'a', amount: 2);
      final v = e(op: EntryOp.void_, voids: 'a', sec: 1);
      final again = e(id: 'a2', amount: 2, sec: 2);
      expect(EntryLog([a, v, again]).effective.map((x) => x.id), ['a2']);
    });

    test('E5 a void naming a missing entry changes nothing', () {
      final a = e(id: 'a', amount: 2);
      final v = e(op: EntryOp.void_, voids: 'nope', sec: 1);
      expect(EntryLog([a, v]).effective.map((x) => x.id), ['a']);
    });

    test('E6 a correction is a void plus a superseding entry', () {
      final old = e(id: 'old', amount: 5);
      final v = e(op: EntryOp.void_, voids: 'old', sec: 1);
      final fix = e(id: 'fix', amount: 3, sec: 1);
      final log = EntryLog([old, v, fix]);
      expect(day(log.effective, '2026-11-19'), 3);
    });

    test('E8 the same idempotency key is one entry', () {
      final a = e(id: 'a', amount: 2, key: 'same');
      final b = e(id: 'b', amount: 2, key: 'same', sec: 1);
      final log = EntryLog([a, b]);
      expect(log.effective.length, 1);
      expect(day(log.effective, '2026-11-19'), 2);
    });

    test('E8 a retried sync arriving twice is written once', () {
      final a = e(id: 'a', amount: 2, key: 'k');
      expect(EntryLog([a, a]).effective.length, 1);
    });

    test('E10 asOf ignores entries recorded later', () {
      final a = e(id: 'a', amount: 2);
      final b = e(id: 'b', amount: 3, sec: 60);
      final log = EntryLog([a, b], asOf: base.add(const Duration(seconds: 30)));
      expect(log.effective.map((x) => x.id), ['a']);
    });

    test('E10 a void recorded after asOf has not happened yet', () {
      final a = e(id: 'a', amount: 2);
      final v = e(op: EntryOp.void_, voids: 'a', sec: 60);
      final before = EntryLog([
        a,
        v,
      ], asOf: base.add(const Duration(seconds: 30)));
      final after = EntryLog([a, v]);
      expect(before.effective.length, 1);
      expect(after.effective, isEmpty);
    });

    test('Q3 the result is independent of the order entries are given', () {
      final rnd = Random(7);
      final es = [
        e(amount: 2, sec: 1),
        e(op: EntryOp.set, amount: 6, sec: 2, device: 'a'),
        e(amount: 1, sec: 3),
        e(op: EntryOp.set, amount: 4, sec: 3, device: 'b'),
        e(id: 'x', amount: 9, sec: 4),
        e(op: EntryOp.void_, voids: 'x', sec: 5),
      ];
      final want = day(EntryLog(es).effective, '2026-11-19');
      for (var i = 0; i < 20; i++) {
        final shuffled = [...es]..shuffle(rnd);
        expect(day(EntryLog(shuffled).effective, '2026-11-19'), want);
      }
    });

    test('Q3 voiding then re-adding restores the same result', () {
      final a = e(id: 'a', amount: 4);
      final without = EntryLog([a, e(op: EntryOp.void_, voids: 'a', sec: 1)]);
      final back = EntryLog([
        a,
        e(op: EntryOp.void_, voids: 'a', sec: 1),
        e(id: 'a2', amount: 4, sec: 2),
      ]);
      expect(day(without.effective, '2026-11-19'), 0);
      expect(day(back.effective, '2026-11-19'), 4);
    });
  });

  group('which period an entry counts for (FP1)', () {
    final week = [d('2026-11-16'), d('2026-11-22')];

    test('FP1 an entry counts for the period containing occurredOn', () {
      final log = EntryLog([
        e(id: 'in', on: '2026-11-18'),
        e(id: 'out', on: '2026-11-25'),
      ]);
      expect(log.forPeriod(week[0], week[1]).map((x) => x.id), ['in']);
    });

    test('FP1 the period bounds are inclusive', () {
      final log = EntryLog([
        e(id: 'a', on: '2026-11-16'),
        e(id: 'b', on: '2026-11-22'),
      ]);
      expect(log.forPeriod(week[0], week[1]).length, 2);
    });

    test('FP1 forPeriod overrides the date', () {
      final early = e(id: 'early', on: '2026-11-25', forPeriod: '2026-11-16');
      final log = EntryLog([early]);
      expect(log.forPeriod(week[0], week[1]).map((x) => x.id), ['early']);
      expect(log.forPeriod(d('2026-11-23'), d('2026-11-29')), isEmpty);
    });

    test('FP2 done early is recorded for the next open period', () {
      final late = e(id: 'l', on: '2026-11-28', forPeriod: '2026-12-01');
      final log = EntryLog([late]);
      expect(log.forPeriod(d('2026-12-01'), d('2026-12-31')).length, 1);
      expect(log.forPeriod(d('2026-11-01'), d('2026-11-30')), isEmpty);
    });

    test(
      'FP3 an entry whose forPeriod matches no period is kept but unused',
      () {
        final orphan = e(id: 'o', forPeriod: '2026-11-17');
        final log = EntryLog([orphan]);
        expect(log.all.length, 1);
        expect(log.forPeriod(week[0], week[1]), isEmpty);
      },
    );

    test('FP1 voided entries do not count for a period', () {
      final a = e(id: 'a', on: '2026-11-18');
      final v = e(op: EntryOp.void_, voids: 'a', sec: 1);
      expect(EntryLog([a, v]).forPeriod(week[0], week[1]), isEmpty);
    });
  });
}
