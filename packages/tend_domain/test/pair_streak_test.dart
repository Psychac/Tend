import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

/// Weeks start on Monday 2, 9, 16 and 23 Nov 2026; today is Wednesday 25.
const _now = '2026-11-25';

ItemView _gym(String id, List<String> days, {int times = 1}) => buildItemView(
  itemOn(
    weekly,
    id: id,
    from: '2026-11-02',
    tracks: [count(times, agg: Aggregation.distinctDays)],
  ),
  entries: [for (final day in days) add(1, on: '2026-11-$day', itemId: id)],
  today: d(_now),
);

int _streak(ItemView a, ItemView b, {String from = '2026-11-02'}) =>
    pairStreakOf(a, b, from: d(from), grid: WeekGrid.monday);

void main() {
  test('SO7a every week both kept counts', () {
    final a = _gym('a', ['03', '10', '17']);
    expect(_streak(a, _gym('b', ['04', '11', '18'])), 3);
  });

  test('SO7a this week counts once both have made it, and cannot end it', () {
    final a = _gym('a', ['03', '10', '17', '24']);
    expect(_streak(a, _gym('b', ['04', '11', '18', '25'])), 4);
    expect(_streak(a, _gym('b', ['04', '11', '18'])), 3);
  });

  test('SO7a a week only one kept pauses it; one neither kept ends it', () {
    final a = _gym('a', ['03', '10', '17']);
    expect(_streak(a, _gym('b', ['04', '18'])), 2);
    final gap = _gym('a', ['03', '17']);
    expect(_streak(gap, _gym('b', ['04', '18'])), 1);
  });

  test('SO7a it starts when the second of them joined', () {
    final a = _gym('a', ['03', '10', '17']);
    final b = _gym('b', ['04', '11', '18']);
    expect(_streak(a, b, from: '2026-11-12'), 2);
  });

  test('SO7a K4 each against their own schedule, one miss forgiven', () {
    ItemView walk(List<int> skip) => buildItemView(
      itemOn(daily('2026-11-02'), id: 'w', from: '2026-11-02'),
      entries: [
        for (var n = 2; n <= 22; n++)
          if (!skip.contains(n))
            done('2026-11-${'$n'.padLeft(2, '0')}', itemId: 'w'),
      ],
      today: d(_now),
    );
    final gym = _gym('b', ['04', '11', '18']);
    expect(_streak(walk(const []), gym), 3);
    expect(_streak(walk(const [5]), gym), 3);
    expect(_streak(walk(const [5, 6]), gym), 2);
  });
}
