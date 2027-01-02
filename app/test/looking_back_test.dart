// Looking back in words (domain spec DV6, UX spec 3.8).

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/words/looking_back.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

/// A habit every day since 2 Nov, done on [days] of November.
ItemView _daily(String name, Iterable<int> days) => _view(
  name,
  Every(1, EveryUnit.day, d('2026-11-02')),
  [for (final n in days) _done(n)],
);

ItemView _gym(Iterable<int> days) => _view(
  'Gym',
  const PeriodQuota(QuotaPeriod.week),
  [for (final n in days) _done(n, amount: 1)],
  track: quotaTrack(3),
);

Entry Function(String) _done(int day, {num? amount}) =>
    (item) => Entry(
      id: '$item-$day',
      userId: 'u1',
      deviceId: 'd1',
      itemId: item,
      op: amount == null ? EntryOp.complete : EntryOp.add,
      amount: amount,
      occurredOn: LocalDate(2026, 11, day),
      recordedAt: DateTime.utc(2026, 11, day, 9),
      tz: 'UTC',
      idempotencyKey: '$item-$day',
    );

ItemView _view(
  String name,
  ScheduleRule rule,
  List<Entry Function(String)> entries, {
  Track? track,
}) {
  final at = DateTime.utc(2026, 11, 2);
  final item = Item(
    id: name,
    createdBy: 'u1',
    timezone: 'UTC',
    name: name,
    createdAt: at,
    versions: [
      ItemVersion(
        id: 'v-$name',
        itemId: name,
        effectiveFrom: d('2026-11-02'),
        schedule: Schedule(rule),
        tracks: [track ?? Track.check()],
        createdAt: at,
        createdBy: 'u1',
      ),
    ],
  );
  return buildItemView(
    item,
    entries: [for (final e in entries) e(name)],
    today: d('2026-11-24'),
  );
}

WeekReview _review(List<ItemView> views) =>
    weekReviewOf(views, today: d('2026-11-24'), grid: WeekGrid.monday)!;

Iterable<int> _from(int a, int b) => [for (var n = a; n <= b; n++) n];

void main() {
  test('DV6 a habit that came back leads, with where it came from', () {
    final r = _review([
      _gym([10, 16, 18, 20]),
      _daily('Read', _from(2, 22)),
    ]);
    final head = lookingBackHead(r);
    expect(head.title, 'Gym came back after a quiet week');
    expect(head.line, '3 times, after once the week before.');
    expect(lookingBackLead(r)?.view.item.name, 'Gym');
  });

  test('DV6 a week with nothing missed', () {
    final both = _review([
      _daily('Read', _from(2, 22)),
      _daily('Walk', _from(2, 22)),
    ]);
    expect(lookingBackHead(both).title, 'You kept everything going');
    final one = _review([_daily('Read', _from(2, 22))]);
    expect(lookingBackHead(one), (
      title: 'Read, the whole week',
      line: 'All 7 days.',
    ));
  });

  test('DV6 otherwise what went best, and the quiet ones by name only', () {
    final r = _review([
      _daily('Read', [..._from(2, 15), 16, 17, 18, 19, 20, 22]),
      _daily('Walk', const []),
      _daily('Stretch', const []),
    ]);
    expect(lookingBackHead(r), (title: 'Read went best', line: '6 of 7 days.'));
    expect(quietLine(r), 'Quiet last week: Walk and Stretch.');
  });

  test('DV6 a week with nothing in it is only quiet', () {
    final r = _review([_daily('Walk', const [])]);
    expect(lookingBackHead(r).title, 'A quiet week');
  });

  test('DV6 the week it was', () {
    expect(
      weekSpan(d('2026-11-30'), d('2026-12-06')),
      '30 November to 6 December',
    );
    expect(weekSpan(d('2026-11-09'), d('2026-11-15')), '9 to 15 November');
  });
}
