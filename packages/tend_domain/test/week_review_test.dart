import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

/// Tuesday 24 Nov 2026: the week looked back at is Mon 16 to Sun 22.
const _now = '2026-11-24';

ItemView _seen(Item it, List<String> days, [String on = _now]) => buildItemView(
  it,
  entries: [for (final day in days) done(day, itemId: it.id)],
  today: d(on),
);

WeekReview? _review(List<ItemView> views, {String on = _now, WeekGrid? grid}) =>
    weekReviewOf(views, today: d(on), grid: grid ?? WeekGrid.monday);

List<String> _days(int from, int to) => [
  for (var n = from; n <= to; n++) '2026-11-${'$n'.padLeft(2, '0')}',
];

Item _gym({int times = 3}) => itemOn(
  weekly,
  id: 'gym',
  tracks: [count(times, agg: Aggregation.distinctDays)],
);

void main() {
  test('DV6 the last whole week, a line for each thing', () {
    final r = _review([
      _seen(itemOn(daily(), id: 'read'), _days(16, 21)),
      _seen(itemOn(daily(), id: 'vitamins'), _days(1, 22)),
    ])!;
    expect((r.start, r.end), (d('2026-11-16'), d('2026-11-22')));
    expect(
      [for (final i in r.items) '${i.view.item.id} ${i.done}/${i.of}'],
      ['vitamins 7/7', 'read 6/7'],
    );
    expect(r.items.first.all, isTrue);
    expect(r.quiet, isEmpty);
  });

  test('DV6 this week is not in it, and a first week has none yet', () {
    final started = itemOn(daily('2026-11-23'), id: 'new', from: '2026-11-23');
    expect(
      _review([
        _seen(started, [_now]),
      ]),
      isNull,
    );
    expect(_review([]), isNull);
  });

  test('DV6 "3 times a week" counts its times', () {
    final gymItem = _gym();
    final r = _review([
      buildItemView(
        gymItem,
        entries: [
          for (final day in [10, 16, 18, 20])
            en(EntryOp.add, on: '2026-11-$day', amount: 1, itemId: 'gym'),
        ],
        today: d(_now),
      ),
    ])!;
    final gym = r.items.single;
    expect((gym.times, gym.done, gym.of), (true, 3, 3));
    expect((gym.before, gym.beforeOf), (1, 3));
    expect(r.cameBack, same(gym));
  });

  test('DV6 only a habit that had mostly stopped came back', () {
    final steady = _seen(itemOn(daily(), id: 'a'), [
      ..._days(9, 13),
      ..._days(16, 22),
    ]);
    expect(_review([steady])!.cameBack, isNull);
    final stillQuiet = _seen(itemOn(daily(), id: 'b'), ['2026-11-16']);
    expect(_review([stillQuiet])!.cameBack, isNull);
    // One that had not begun has nothing to come back from.
    final fresh = _seen(
      itemOn(daily('2026-11-16'), id: 'c', from: '2026-11-16'),
      _days(16, 22),
    );
    expect(_review([fresh])!.cameBack, isNull);
  });

  test('DV6 a chore counts in the week it was done, and is never missing', () {
    final chore = itemOn(
      const Schedule(AfterCompletion(5, EveryUnit.day)),
      id: 'plants',
    );
    final r = _review([
      _seen(chore, ['2026-11-04', '2026-11-18']),
    ])!;
    final plants = r.items.single;
    expect((plants.done, plants.of, plants.onTime), (1, 0, false));
    expect(
      _review([
        _seen(chore, ['2026-11-04']),
      ]),
      isNull,
    );
  });

  test('DV6 a habit nothing was done for is only named as quiet', () {
    final r = _review([_seen(itemOn(daily(), id: 'walk'), const [])])!;
    expect(r.done, isEmpty);
    expect(r.quiet.single.view.item.id, 'walk');
  });

  test('DV6 DV4 its small wins are the ones reached in that week', () {
    final v = _seen(itemOn(daily('2026-11-16'), id: 'w', from: '2026-11-16'), [
      ..._days(16, 24),
    ]);
    final r = _review([v], on: '2026-11-24')!;
    expect([for (final w in r.wins) w.win.kind], [SmallWinKind.firstFullWeek]);
  });

  test('DV6 T2 the week follows the week start', () {
    final v = _seen(itemOn(daily()), _days(1, 22));
    final r = _review([v], grid: WeekGrid.fixed(DateTime.sunday))!;
    expect((r.start, r.end), (d('2026-11-15'), d('2026-11-21')));
  });
}
