// Growing a target (domain spec DV4a, DV4b): when a little more is offered,
// how much, and what accepting it does.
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
      final never = said(UserSettings.neverRaise);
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
      final s = UserSettings(suggestRaiseAfter: 2);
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

  group('DV4a accepting it', () {
    WriteContext on(String day) => ctx(at: DateTime.parse('${day}T12:00:00Z'));

    test('starts with the next period, and the count starts again', () {
      final it = counted(km);
      final es = days(21, 5);
      final o = offer(it, es, '2026-11-21')!;
      final v = raiseTarget(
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
        final v = raiseTarget(c, now, to: t, startsOn: from).require;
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
      final v = raiseTarget(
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
      final v = raiseTarget(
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
