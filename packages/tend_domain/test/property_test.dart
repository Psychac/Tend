// Property tests (domain Q3, tech TX59). Each property is checked on random
// histories for several kinds of item, with fixed seeds so a failure always
// reproduces. A history is a mix of adds, sets, completes, skips, fails and
// voids over three weeks, with distinct (recordedAt, deviceId, id), as Q3
// requires.
import 'dart:math';

import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

final from = d('2026-11-01');
final to = d('2026-11-21');
final today = d('2026-11-22');

Track counted(num n, {Comparator c = Comparator.atLeast}) =>
    count(n, c: c, step: 1, agg: Aggregation.sum);

/// The kinds of item the properties run over.
final kinds = <String, Item>{
  'daily check': item([ver(Schedule(Every(1, EveryUnit.day, from)))]),
  'weekly quota': item([
    ver(const Schedule(PeriodQuota(QuotaPeriod.week)), tracks: [counted(3)]),
  ]),
  'weekdays, overdue': item([
    ver(
      const Schedule(Weekdays({1, 3, 5})),
      policy: const Policy(onMiss: OnMiss.overdue),
    ),
  ]),
  'limit 2': item([
    ver(
      Schedule(Every(1, EveryUnit.day, from)),
      tracks: [counted(2, c: Comparator.atMost)],
      policy: const Policy(behaviour: Behaviour.avoidLimit),
    ),
  ]),
  'chore every 5 days': item([
    ver(const Schedule(AfterCompletion(5, EveryUnit.day))),
  ]),
  'one-off': item([ver(Schedule(OneTime(d('2026-11-10'))))]),
};

/// A random history of [n] entries. Every entry has its own recordedAt
/// second; voids name an earlier entry that is not itself a void.
List<Entry> history(Random rnd, int n) {
  const ops = [
    EntryOp.add,
    EntryOp.add,
    EntryOp.add,
    EntryOp.set,
    EntryOp.complete,
    EntryOp.complete,
    EntryOp.skip,
    EntryOp.fail,
    EntryOp.void_,
  ];
  final out = <Entry>[];
  for (var i = 0; i < n; i++) {
    var op = ops[rnd.nextInt(ops.length)];
    final targets = [
      for (final e in out)
        if (e.op != EntryOp.void_) e,
    ];
    if (op == EntryOp.void_ && targets.isEmpty) op = EntryOp.add;
    out.add(
      Entry(
        id: 'e$i',
        userId: 'me',
        deviceId: rnd.nextBool() ? 'phone' : 'tablet',
        itemId: 'i1',
        op: op,
        amount: switch (op) {
          EntryOp.add => 1 + rnd.nextInt(2),
          EntryOp.set => rnd.nextInt(4),
          _ => null,
        },
        voids: op == EntryOp.void_
            ? targets[rnd.nextInt(targets.length)].id
            : null,
        occurredOn: from.addDays(rnd.nextInt(21)),
        recordedAt: t0.add(Duration(seconds: 10 * i + 1)),
        tz: 'UTC',
        idempotencyKey: 'k$i',
      ),
    );
  }
  return out;
}

/// Everything a result says, so two runs compare field by field.
List<String> fingerprint(List<EvaluatedPeriod> ps) => [
  for (final p in ps)
    [
      p.occurrence.periodStart,
      p.occurrence.periodEnd,
      p.occurrence.dueOn,
      p.result.state.name,
      p.result.progress.toDouble(),
      p.result.ratio.toStringAsFixed(6),
      p.result.skipReason?.name,
      p.result.overdue,
      p.result.daysLate,
      p.result.severity.name,
    ].join(' '),
];

List<EvaluatedPeriod> evaluate(Item it, List<Entry> es, {DateTime? asOf}) =>
    evaluateItem(
      item: it,
      entries: es,
      today: today,
      from: from,
      to: to,
      asOf: asOf,
    );

/// A copy of [e] with a new id, key and recordedAt: the same fact, logged
/// again.
Entry relogged(Entry e, int second) => Entry.fromRow({
  ...e.toRow(),
  'id': '${e.id}-again',
  'idempotency_key': '${e.idempotencyKey}-again',
  'recorded_at': formatInstant(t0.add(Duration(seconds: second))),
});

/// [es], then a void of [e], then [e] logged again.
List<Entry> voidedAndRelogged(List<Entry> es, Entry e) {
  final next = 10 * es.length + 1;
  final undo = Entry.fromRow({
    ...relogged(e, next).toRow(),
    'id': 'undo',
    'idempotency_key': 'undo',
    'op': 'void',
    'amount': null,
    'voids': e.id,
  });
  return [...es, undo, relogged(e, next + 1)];
}

const runsPerKind = 40;

void main() {
  for (final MapEntry(key: kind, value: it) in kinds.entries) {
    group('properties, $kind (Q3, TX59)', () {
      test('Q3 the result is independent of the order entries are given', () {
        final rnd = Random(kind.hashCode);
        for (var run = 0; run < runsPerKind; run++) {
          final es = history(rnd, 4 + rnd.nextInt(20));
          final want = fingerprint(evaluate(it, es));
          final shuffled = [...es]..shuffle(rnd);
          expect(fingerprint(evaluate(it, shuffled)), want, reason: 'run $run');
          final view = buildItemView(it, entries: es, today: today);
          final again = buildItemView(it, entries: shuffled, today: today);
          expect(statusOf(again), statusOf(view), reason: 'run $run');
          expect(again.streak.toString(), view.streak.toString());
        }
      });

      test(
        'Q3 voiding then re-adding the latest entry restores the result',
        () {
          final rnd = Random(kind.hashCode + 1);
          for (var run = 0; run < runsPerKind; run++) {
            final es = history(rnd, 4 + rnd.nextInt(20));
            final last = es.lastWhere((e) => e.op != EntryOp.void_);
            if (last.id != es.last.id) continue; // keep it last in fold order
            expect(
              fingerprint(evaluate(it, voidedAndRelogged(es, last))),
              fingerprint(evaluate(it, es)),
              reason: 'run $run',
            );
          }
        },
      );

      test('Q3 voiding then re-adding an add or complete on a day with no set '
          'restores the result', () {
        final rnd = Random(kind.hashCode + 2);
        var checked = 0;
        for (var run = 0; run < runsPerKind; run++) {
          final es = history(rnd, 4 + rnd.nextInt(20));
          final log = EntryLog(es);
          // Adds and completes commute with each other, but a set replaces
          // its day (E1): an add logged again after a set really does count
          // on top. So only entries on days with no set are re-added.
          final setDays = {
            for (final e in log.effective)
              if (e.op == EntryOp.set) e.occurredOn,
          };
          final live = [
            for (final e in log.effective)
              if ((e.op == EntryOp.add || e.op == EntryOp.complete) &&
                  !setDays.contains(e.occurredOn))
                e,
          ];
          if (live.isEmpty) continue;
          final pick = live[rnd.nextInt(live.length)];
          expect(
            fingerprint(evaluate(it, voidedAndRelogged(es, pick))),
            fingerprint(evaluate(it, es)),
            reason: 'run $run',
          );
          checked++;
        }
        expect(checked, greaterThan(runsPerKind ~/ 2));
      });

      test('Q3 E10 asOf before an entry was recorded ignores it', () {
        final rnd = Random(kind.hashCode + 3);
        for (var run = 0; run < runsPerKind; run++) {
          final es = history(rnd, 4 + rnd.nextInt(20));
          final cut = es[rnd.nextInt(es.length)].recordedAt;
          final known = [
            for (final e in es)
              if (!e.recordedAt.isAfter(cut)) e,
          ];
          expect(
            fingerprint(evaluate(it, es, asOf: cut)),
            fingerprint(evaluate(it, known)),
            reason: 'run $run',
          );
        }
      });

      test('Q2 evaluation is idempotent: the same inputs, the same result', () {
        final rnd = Random(kind.hashCode + 4);
        for (var run = 0; run < runsPerKind; run++) {
          final es = history(rnd, 4 + rnd.nextInt(20));
          expect(fingerprint(evaluate(it, es)), fingerprint(evaluate(it, es)));
        }
      });

      test('E8 SY1 the same entries delivered twice change nothing', () {
        final rnd = Random(kind.hashCode + 5);
        for (var run = 0; run < runsPerKind; run++) {
          final es = history(rnd, 4 + rnd.nextInt(20));
          expect(
            fingerprint(evaluate(it, [...es, ...es.reversed])),
            fingerprint(evaluate(it, es)),
            reason: 'run $run',
          );
        }
      });
    });
  }
}
