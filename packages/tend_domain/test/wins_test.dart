// Small wins (domain spec DV4).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

/// 'x' done, '.' not done, one letter a day from 1 November 2026.
List<Entry> days(String marks) => [
  for (final (i, m) in marks.split('').indexed)
    if (m == 'x') done(d('2026-11-01').addDays(i).toIso()),
];

ItemView habit(
  String marks, {
  Schedule? schedule,
  Policy policy = const Policy(),
  String? today,
}) => buildItemView(
  itemOn(schedule ?? daily(), id: 'i1', policy: policy),
  entries: days(marks),
  today: today == null ? d('2026-11-01').addDays(marks.length - 1) : d(today),
);

List<String> winsOf(ItemView v) => [
  for (final w in smallWinsOf(v)) '${w.kind.name} ${w.on.day} ${w.count}',
];

void main() {
  group('DV4 first full week', () {
    test('every day: seven days done in a row', () {
      expect(winsOf(habit('xxxxxx')), isEmpty);
      expect(winsOf(habit('xxxxxxx')), ['firstFullWeek 7 7']);
    });

    test('a missed day starts the week again; it is won once', () {
      expect(winsOf(habit('xxx.xxxx')), isEmpty);
      expect(winsOf(habit('x.xxxxxxx')), ['firstFullWeek 9 7']);
      expect(
        winsOf(habit('xxxxxxx..xxxxxxx')).where((w) => w.startsWith('first')),
        hasLength(1),
      );
    });

    test('some weekdays: each of them once', () {
      // 1 Nov 2026 is a Sunday; Monday, Wednesday and Friday are 2, 4, 6.
      const mwf = Schedule(Weekdays({1, 3, 5}));
      expect(winsOf(habit('.x.x', schedule: mwf)), isEmpty);
      expect(winsOf(habit('.x.x.x', schedule: mwf)), ['firstFullWeek 6 3']);
    });

    test('times a week: the week that reaches its number', () {
      ItemView week(int n) => buildItemView(
        itemOn(weekly, id: 'i1', from: mon, tracks: [count(3)]),
        entries: [for (var i = 0; i < n; i++) add(1, on: '2026-11-${16 + i}')],
        today: d('2026-11-19'),
      );
      expect(winsOf(week(2)), isEmpty);
      expect(winsOf(week(3)), ['firstFullWeek 18 1']);
    });

    test('nothing for what is due once a week or less', () {
      for (final rule in [
        const Weekdays({7}),
        Every(1, EveryUnit.week, d('2026-11-01')),
        Every(7, EveryUnit.day, d('2026-11-01')),
      ]) {
        final v = habit('x......x......x', schedule: Schedule(rule));
        expect(winsOf(v), isEmpty, reason: '$rule');
      }
    });
  });

  test('DV4 the tenth time counts every time done, misses or not', () {
    expect(winsOf(habit('x.x.x.x.x.x.x.x.x')), isEmpty);
    expect(winsOf(habit('x.x.x.x.x.x.x.x.x.x')), ['tenth 19 10']);
  });

  group('DV4 best streak beaten', () {
    test('only past an earlier streak of three or more, once a streak', () {
      expect(winsOf(habit('xxxxxx')), isEmpty); // the first streak
      expect(winsOf(habit('xx..xxx')), isEmpty); // two is no record
      expect(winsOf(habit('xxx..xxx')), isEmpty); // level is not beaten
      expect(winsOf(habit('xxx..xxxx')), ['bestStreak 9 4']);
      expect(winsOf(habit('xxx..xxxxx')), ['bestStreak 9 4']);
    });

    test('a miss the streak forgives does not end it (K4)', () {
      expect(winsOf(habit('xxx.xxx')), isEmpty);
      expect(
        winsOf(habit('xxx.xxxx', policy: const Policy(missTolerance: 0))),
        ['bestStreak 8 4'],
      );
    });
  });

  test('DV4 a chore has no small wins (K6)', () {
    final chore = buildItemView(
      itemOn(
        const Schedule(AfterCompletion(1, EveryUnit.day)),
        id: 'i1',
        policy: const Policy(onMiss: OnMiss.overdue),
      ),
      entries: days('xxxxxxxxxxxx'),
      today: d('2026-11-12'),
    );
    expect(chore.info.trackStreak, isFalse);
    expect(smallWinsOf(chore), isEmpty);
  });

  group('DV4 what one entry earned', () {
    test('the win it adds, and nothing the day after', () {
      final six = habit('xxxxxx', today: '2026-11-07');
      final seven = habit('xxxxxxx');
      expect(newSmallWin(six, seven)?.kind, SmallWinKind.firstFullWeek);
      expect(newSmallWin(seven, habit('xxxxxxxx')), isNull);
      // Taken back by an undo, with nothing said.
      expect(newSmallWin(seven, six), isNull);
    });

    test('a past day that only moves a win is not a new one', () {
      final before = habit('x.x.x.x.x.x.x.x.x.x');
      final after = habit('xxx.x.x.x.x.x.x.x.x');
      expect(winsOf(after), ['tenth 17 10']);
      expect(newSmallWin(before, after), isNull);
    });

    test('two at once: the rarer one', () {
      // The tenth time is also a new best.
      final both = habit('x..xxxx..xxxxx');
      expect(winsOf(both), ['tenth 14 10', 'bestStreak 14 5']);
      expect(
        newSmallWin(habit('x..xxxx..xxxx.'), both)?.kind,
        SmallWinKind.bestStreak,
      );
    });
  });

  test('DV4 the week so far lists its wins, newest first', () {
    final a = habit('xxxxxxxxxx');
    expect(
      [
        for (final w in smallWinsSince([a], d('2026-11-07'))) w.win.kind,
      ],
      [SmallWinKind.tenth, SmallWinKind.firstFullWeek],
    );
    expect(smallWinsSince([a], d('2026-11-08')), hasLength(1));
  });
}
