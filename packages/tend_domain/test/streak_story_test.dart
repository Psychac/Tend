import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

/// A daily habit from 1 Nov: x done, - missed, one letter a day. The day
/// after the last letter is today, still open.
StreakStory story(String days, {Policy policy = const Policy()}) {
  final first = d('2026-11-01');
  final it = itemOn(daily(), id: 'i1', policy: policy);
  return streakStoryOf(
    buildItemView(
      it,
      entries: [
        for (final (i, x) in days.split('').indexed)
          if (x == 'x') done(first.addDays(i).toIso()),
      ],
      today: first.addDays(days.length),
    ),
  );
}

void main() {
  test('K8 a miss the streak went on over is forgiven; one that ended it is '
      'not', () {
    final s = story('xx-xx--x-x');
    expect(s.forgiven.map((d) => d.day), [3, 9]);
    expect((s.state, s.current), (StreakState.going, 2));
  });

  test('K8 a miss before any streak is only a miss', () {
    expect(story('-x').forgiven, isEmpty);
  });

  test('K9 after one miss the next one decides', () {
    final s = story('xxx-');
    expect((s.state, s.current), (StreakState.atRisk, 3));
    expect(s.forgiven.map((d) => d.day), [4]);
    expect(story('xxx').state, StreakState.going);
  });

  test('K9 once it ends there is no streak, and the best stays', () {
    final s = story('xxx--');
    expect((s.state, s.current, s.best), (StreakState.ended, 0, 3));
    expect(s.forgiven, isEmpty);
    expect(story('').state, StreakState.none);
    expect(story('--').state, StreakState.none);
  });

  test('K9 a strict streak is never at risk, only going or over', () {
    const strict = Policy(missTolerance: 0);
    expect(story('xxx', policy: strict).state, StreakState.going);
    expect(story('xxx-', policy: strict).state, StreakState.ended);
  });

  test('K9 how much of the last 30 days, or of all there is so far', () {
    expect(story('').recent, isNull);
    expect(story('xx-').recent, (
      done: 2,
      of: 3,
      unit: EveryUnit.day,
      all: true,
    ));
    expect(story('-----${'x' * 29}-').recent, (
      done: 29,
      of: 30,
      unit: EveryUnit.day,
      all: false,
    ));
  });

  test('K9 "3 times a week" counts weeks, and set weekdays count times', () {
    final gym = itemOn(
      const Schedule(PeriodQuota(QuotaPeriod.week)),
      tracks: [count(1)],
      from: '2026-11-02',
    );
    final v = buildItemView(
      gym,
      entries: [en(EntryOp.add, itemId: gym.id, amount: 1, on: '2026-11-04')],
      today: d('2026-11-16'),
    );
    expect(streakStoryOf(v).recent?.unit, EveryUnit.week);
    final set = itemOn(const Schedule(Weekdays({1, 4})), id: 'i1');
    final w = buildItemView(
      set,
      entries: [done('2026-11-02')],
      today: d('2026-11-16'),
    );
    expect(streakStoryOf(w).recent?.unit, isNull);
  });
}
