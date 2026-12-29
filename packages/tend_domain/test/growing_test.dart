// Growing a target (domain spec DV4a, DV4b) and an easier one (DV4c): when it
// is offered, how much, and what accepting it does.
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

final start = d('2026-11-01');

/// [n] days from 1 Nov, each with [amount].
List<Entry> days(int n, num amount, {int from = 0}) => [
  for (var i = from; i < from + n; i++)
    add(amount, on: start.addDays(i).toIso()),
];

Item counted(Track t, {Schedule? on, Policy policy = const Policy()}) =>
    itemOn(on ?? daily(), id: 'i1', tracks: [t], policy: policy);

RaiseOffer? offer(
  Item it,
  List<Entry> es,
  String today, {
  UserSettings? settings,
  List<Pause> pauses = const [],
}) => raiseOfferOf(
  buildItemView(it, entries: es, today: d(today), pauses: pauses),
  settings ?? UserSettings(),
);

bool grows(Item it) => canGrow(it, it.versions.single);

/// What [t] asks for once raised by 10%.
List<num> raised(Track t, [Schedule? on]) {
  final s = on ?? daily();
  return amountsOf(raisedTrack(t, s, 10), s).values.toList();
}

void main() {
  final km = amountTrack(5, 'km');

  group('DV4b when it is offered', () {
    test('after 21 in a row, today’s included once it is done', () {
      final it = counted(km);
      expect(offer(it, days(20, 5), '2026-11-20'), isNull);
      expect(offer(it, days(20, 5), '2026-11-21'), isNull); // today is open
      final o = offer(it, days(21, 5), '2026-11-21')!;
      expect((o.inARow, o.to.target!.value), (21, 6));
      expect(o.startsOn, d('2026-11-22'));
      expect(offer(it, days(30, 5), '2026-12-01')!.inARow, 30);
    });

    test('a miss or a short day ends the stretch, a skip does not', () {
      final it = counted(km);
      final miss = [...days(10, 5), ...days(20, 5, from: 11)];
      expect(offer(it, miss, '2026-12-01'), isNull);
      expect(
        offer(it, [...miss, add(4, on: '2026-11-11')], '2026-12-01'),
        isNull,
      );
      final skipped = [...miss, en(EntryOp.skip, on: '2026-11-11')];
      expect(offer(it, skipped, '2026-12-01')!.inARow, 30);
    });

    test('the number is a setting, and 0 is never', () {
      final it = counted(km);
      UserSettings after(int n) => UserSettings(suggestRaiseAfter: n);
      final week = days(7, 5);
      expect(offer(it, week, '2026-11-07', settings: after(7)), isNotNull);
      expect(offer(it, days(40, 5), '2026-12-10', settings: after(0)), isNull);
    });

    test('"Not now" starts the count again, "never" ends it', () {
      final it = counted(km);
      UserSettings said(LocalDate on) => UserSettings(raiseNotNow: {'i1': on});
      final not = said(d('2026-11-21'));
      expect(offer(it, days(41, 5), '2026-12-11', settings: not), isNull);
      expect(offer(it, days(42, 5), '2026-12-12', settings: not)!.inARow, 21);
      final never = said(UserSettings.neverAsk);
      expect(offer(it, days(90, 5), '2027-01-29', settings: never), isNull);
      // Said about another item.
      final other = UserSettings(raiseNotNow: {'i2': d('2026-11-21')});
      expect(offer(it, days(22, 5), '2026-11-22', settings: other), isNotNull);
    });

    test('not while it is paused or archived', () {
      final it = counted(km);
      expect(
        offer(it, days(25, 5), '2026-11-27', pauses: [pause('2026-11-26')]),
        isNull,
      );
    });

    test('only for a habit with an amount', () {
      RaiseOffer? of(Track t, {Schedule? on, Policy? policy}) => offer(
        counted(t, on: on, policy: policy ?? const Policy()),
        days(25, 30),
        '2026-11-25',
      );
      expect(of(Track.check()), isNull);
      expect(of(amountTrack(5, 'km')), isNotNull);
      expect(of(minutesTrack(20)), isNotNull);
      expect(of(countTrack(8, unit: 'glasses')), isNotNull);
      // Ticked once per time of day: two is how many times there are.
      expect(
        of(perSlotTrack(2), on: daily('2026-11-01', ['08:00', '20:00'])),
        isNull,
      );
      // A limit is not to be raised.
      expect(
        of(
          countTrack(40, unit: 'times', atMost: true),
          policy: const Policy(behaviour: Behaviour.avoidLimit),
        ),
        isNull,
      );
      // A chore keeps no streak and is not something to do more of.
      expect(
        grows(
          counted(
            amountTrack(2, 'litres'),
            on: const Schedule(AfterCompletion(3, EveryUnit.day)),
          ),
        ),
        isFalse,
      );
    });

    test('never for medicine', () {
      for (final unit in ['pills', 'Tablet', 'mg', 'drops', ' IU ', 'doses']) {
        expect(grows(counted(amountTrack(2, unit))), isFalse, reason: unit);
      }
      expect(grows(counted(amountTrack(2, 'pages'))), isTrue);
    });
  });

  group('DV4a how much', () {
    test('a tenth, to whole steps, one at least', () {
      expect(raised(amountTrack(5, 'km')), [6]);
      expect(raised(amountTrack(40, 'pages')), [44]);
      expect(raised(minutesTrack(20)), [25]);
      expect(raised(minutesTrack(60)), [65]);
      expect(raised(minutesTrack(120)), [130]);
      expect(raised(amountTrack(2.5, 'litres')), [3.5]);
      // Seconds, by whole minutes.
      expect(raised(count(1200, type: MeasureType.duration)), [1320]);
    });

    test('G3 every day by the same share, and none goes down', () {
      expect(raised(amountTrack(5, 'km', byDay: {6: 10})), [6, 11]);
      expect(raised(amountTrack(3, 'km', byDay: {6: 8})), [3, 9]);
      expect(raised(amountTrack(20, 'pages', byDay: {6: 40, 7: 10})), [
        22,
        44,
        11,
      ]);
    });

    test('G3c each line of a list', () {
      final list = Schedule(
        const Weekdays({2, 4}),
        variations: Variations.list(const [
          VariationLine('a', 'Short'),
          VariationLine('b', 'Long'),
        ], start: ListStart(start, 'a')),
      );
      final t = amountTrack(5, 'km', byLine: {'a': 5, 'b': 10});
      expect(raised(t, list), [6, 11]);
    });

    test('"3 times a week" becomes 4, and 7 stays', () {
      Item quota(int n) => counted(quotaTrack(n), on: weekly);
      final s = UserSettings(suggestRaiseAfterWeekly: 2);
      List<Entry> weeks(int each) => [
        for (final monday in [2, 9])
          for (var i = 0; i < each; i++)
            add(1, on: start.addDays(monday - 1 + i).toIso()),
      ];
      final o = offer(quota(3), weeks(3), mon, settings: s)!;
      expect((o.to.target!.value, o.startsOn), (4, d('2026-11-23')));
      expect(offer(quota(7), weeks(7), mon, settings: s), isNull);
    });
  });

  group('DV4b what comes round weekly', () {
    test('after 6 in a row, and Never is never', () {
      // 3 times a week from Monday 2 Nov, for [n] weeks.
      List<Entry> weeks(int n) => [
        for (var w = 0; w < n; w++)
          for (var i = 1; i <= 3; i++)
            add(1, on: start.addDays(7 * w + i).toIso()),
      ];
      final it = counted(quotaTrack(3), on: weekly);
      expect(offer(it, weeks(5), '2026-12-07'), isNull);
      final o = offer(it, weeks(6), '2026-12-14')!;
      expect((o.inARow, o.to.target!.value), (6, 4));
      expect(
        offer(
          it,
          weeks(6),
          '2026-12-14',
          settings: UserSettings(suggestRaiseAfter: 0),
        ),
        isNull,
      );
    });

    test('one day a week counts the same', () {
      final it = counted(km, on: const Schedule(Weekdays({6})));
      List<Entry> saturdays(int n) => [
        for (var w = 0; w < n; w++)
          add(5, on: d('2026-11-07').addDays(7 * w).toIso()),
      ];
      expect(offer(it, saturdays(5), '2026-12-06'), isNull);
      expect(offer(it, saturdays(6), '2026-12-13')!.inARow, 6);
    });

    test('which those are', () {
      for (final (rule, rarely) in <(ScheduleRule, bool)>[
        (Every(1, EveryUnit.day, start), false),
        (Every(7, EveryUnit.day, start), true),
        (Every(1, EveryUnit.week, start), true),
        (const Weekdays({1, 3, 5}), false),
        (const Weekdays({6}), true),
        (const MonthDays({1}), true),
        (const PeriodQuota(QuotaPeriod.month), true),
      ]) {
        expect(comesRarely(rule), rarely, reason: '${rule.toJson()}');
      }
    });
  });

  group('DV4c an easier target', () {
    final water = countTrack(8, unit: 'glasses');

    /// The offer after days with [amounts] from 1 Nov, the day after them.
    ShrinkOffer? lower(
      List<num> amounts, {
      Track? track,
      Schedule? on,
      UserSettings? settings,
      List<Entry> more = const [],
    }) {
      final o = targetOfferOf(
        buildItemView(
          counted(track ?? water, on: on),
          entries: [
            for (final (i, n) in amounts.indexed)
              if (n > 0) add(n, on: start.addDays(i).toIso()),
            ...more,
          ],
          today: start.addDays(amounts.length),
        ),
        settings ?? UserSettings(),
      );
      return o as ShrinkOffer?;
    }

    num? to(List<num> amounts, {Track? track}) =>
        lower(amounts, track: track)?.to.target!.value;

    test('what usually gets done, when 3 of the last 5 fell short', () {
      expect(to([6, 6, 8, 6, 8]), 6);
      expect(to([6, 8, 8, 6, 8]), isNull); // two of five
      expect(to([6, 6, 6, 6]), isNull); // too soon to say
      expect(to([1, 1, 1, 1, 1, 6, 6, 8, 6, 8]), 6); // the latest five
      expect(to([3, 5, 4, 7, 6]), 5);
    });

    test('a day with nothing done says nothing about how much', () {
      expect(to([0, 6, 0, 6, 8]), 6);
      // Done in full or not at all: the amount is not what is in the way.
      expect(to([0, 8, 0, 8, 0]), isNull);
      expect(to([0, 8, 0, 8, 8, 0]), isNull);
      expect(to([0, 0, 0, 2, 2]), isNull); // too little to go by
    });

    test('a skipped day is passed over', () {
      expect(
        lower([6, 6, 0, 8, 6], more: [en(EntryOp.skip, on: '2026-11-03')]),
        isNull, // four days, not five
      );
    });

    test('whole steps, one at least', () {
      expect(to([1, 1, 1, 1, 1], track: amountTrack(1.5, 'km')), 1);
      expect(to([0.5, 0.5, 0.5, 0.5, 0.5], track: km), 1);
      expect(
        to([0.5, 0.5, 0.5, 0.5, 0.5], track: amountTrack(1, 'km')),
        isNull,
      );
      expect(to([17, 17, 17, 17, 17], track: minutesTrack(30)), 15);
    });

    test('G3 every day by the same share', () {
      // Sunday 1 Nov to Saturday 7 Nov: 5 km, and 10 on Saturday.
      final o = lower([
        3,
        3,
        3,
        3,
        3,
        3,
        6,
      ], track: amountTrack(5, 'km', byDay: {6: 10}))!;
      expect(amountsOf(o.to, daily()).values, [3, 6]);
    });

    test('"5 times a week" becomes what most weeks have', () {
      final it = counted(quotaTrack(5), on: weekly);
      final o = targetOfferOf(
        buildItemView(
          it,
          entries: [
            for (final (w, n) in [3, 3, 5, 3, 4].indexed)
              for (var i = 1; i <= n; i++)
                add(1, on: start.addDays(7 * w + i).toIso()),
          ],
          // The last week is judged once its grace is over.
          today: d('2026-12-09'),
        ),
        UserSettings(),
      );
      expect(o, isA<ShrinkOffer>());
      expect(o!.to.target!.value, 3);
      expect(o.startsOn, d('2026-12-14'));
    });

    test('never for medicine, a limit, or once turned off', () {
      const low = <num>[1, 1, 1, 1, 1];
      expect(to(low, track: amountTrack(3, 'pills')), isNull);
      expect(to(low, track: amountTrack(3, 'pages')), 1);
      expect(lower(low, settings: UserSettings(suggestShrinkAfter: 0)), isNull);
      UserSettings said(LocalDate on) => UserSettings(shrinkNotNow: {'i1': on});
      expect(lower(low, settings: said(UserSettings.neverAsk)), isNull);
      // Five more after "Not now".
      final six = said(d('2026-11-06'));
      expect(lower([...low, 1, 1, 1, 1, 1], settings: six), isNull);
      expect(lower([...low, 1, 1, 1, 1, 1, 1], settings: six), isNotNull);
      // Turning down more is not turning down less.
      expect(
        lower(
          low,
          settings: UserSettings(raiseNotNow: {'i1': UserSettings.neverAsk}),
        ),
        isNotNull,
      );
    });

    test('accepted, today can be met, and past days stay as they were', () {
      final it = counted(water);
      final es = [
        for (final (i, n) in [6, 6, 8, 6, 8].indexed)
          add(n, on: start.addDays(i).toIso()),
        add(6, on: '2026-11-06'),
      ];
      final today = d('2026-11-06');
      final o =
          targetOfferOf(
                buildItemView(it, entries: es, today: today),
                UserSettings(),
              )!
              as ShrinkOffer;
      expect(o.startsOn, today);
      final v = changeTarget(
        ctx(at: DateTime.parse('2026-11-06T12:00:00Z')),
        it,
        to: o.to,
        startsOn: o.startsOn,
      ).require;
      final after = buildItemView(
        it.copyWith(versions: [...it.versions, v]),
        entries: es,
        today: today,
      );
      expect(after.periods.last.result.state, PeriodState.completed);
      expect(after.periods.first.result.state, isNot(PeriodState.completed));
      expect(targetOfferOf(after, UserSettings()), isNull);
    });
  });

  group('DV4a accepting it', () {
    WriteContext on(String day) => ctx(at: DateTime.parse('${day}T12:00:00Z'));

    test('starts with the next period, and the count starts again', () {
      final it = counted(km);
      final es = days(21, 5);
      final o = offer(it, es, '2026-11-21')!;
      final v = changeTarget(
        on('2026-11-21'),
        it,
        to: o.to,
        startsOn: o.startsOn,
      ).require;
      final after = it.copyWith(versions: [...it.versions, v]);
      // Today stays done, and nothing is offered while it waits.
      final now = buildItemView(after, entries: es, today: d('2026-11-21'));
      expect(now.periods.last.result.state, PeriodState.completed);
      expect(now.streak.current, 21);
      expect(offer(after, es, '2026-11-21'), isNull);
      // Then 6 it is, and 21 more before the next.
      expect(
        buildItemView(
          after,
          entries: es,
          today: d('2026-11-22'),
        ).streak.current,
        21,
      );
      final more = [...es, ...days(20, 6, from: 21)];
      expect(offer(after, more, '2026-12-11'), isNull);
      final again = [...es, ...days(21, 6, from: 21)];
      expect(offer(after, again, '2026-12-12')!.to.target!.value, 7);
    });

    test('taken back, it is as if it was never said', () {
      final it = counted(km);
      final es = days(21, 5);
      final c = on('2026-11-21');
      final from = d('2026-11-22');
      var now = it;
      for (final t in [amountTrack(6, 'km'), km]) {
        final v = changeTarget(c, now, to: t, startsOn: from).require;
        now = now.copyWith(
          versions: [
            ...now.versions,
            v.copyWith(createdAt: t0.add(Duration(seconds: nextN()))),
          ],
        );
      }
      expect(editedVersion(now, from).tracks.single.target!.value, 5);
      expect(offer(now, es, '2026-11-21')!.inARow, 21);
      expect(offer(now, days(22, 5), '2026-11-22')!.inARow, 22);
    });

    test('V3b another edit while it waits keeps it', () {
      final it = counted(km);
      final c = on('2026-11-21');
      final v = changeTarget(
        c,
        it,
        to: amountTrack(6, 'km'),
        startsOn: d('2026-11-22'),
      ).require;
      final waiting = it.copyWith(versions: [...it.versions, v]);
      final e = editVersion(
        c,
        waiting,
        schedule: it.versions.single.schedule,
        extra: {'note': 'x'},
      ).require;
      expect(e.effectiveFrom, d('2026-11-22'));
      expect(e.tracks.single.target!.value, 6);
    });

    test('VR8 a list goes on where it was', () {
      final list = Schedule(
        const Weekdays({1, 2, 3, 4, 5, 6, 7}),
        variations: Variations.list(const [
          VariationLine('a', 'Short'),
          VariationLine('b', 'Long'),
        ], start: ListStart(start, 'a')),
      );
      final it = counted(
        amountTrack(5, 'km', byLine: {'a': 5, 'b': 10}),
        on: list,
      );
      final es = days(21, 10);
      final before = buildItemView(it, entries: es, today: d('2026-11-22'));
      final v = changeTarget(
        on('2026-11-21'),
        it,
        to: raisedTrack(it.versions.single.tracks.single, list, 10),
        startsOn: d('2026-11-22'),
      ).require;
      final after = buildItemView(
        it.copyWith(versions: [...it.versions, v]),
        entries: es,
        today: d('2026-11-22'),
      );
      expect(nextLineOf(after), nextLineOf(before));
      expect(after.streak.current, 21);
    });
  });
}
