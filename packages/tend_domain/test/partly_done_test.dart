// Days with something done but not all of it (UX spec 3.2).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

/// Water, [target] glasses, from 1 Nov; [done] is how many on each date.
ItemView view(
  Map<String, num> done, {
  num target = 8,
  Comparator comparator = Comparator.atLeast,
  Schedule? schedule,
  String today = '2026-11-05',
}) {
  final at = DateTime.utc(2026, 11);
  final version = ItemVersion(
    id: 'v1',
    itemId: 'i1',
    effectiveFrom: d('2026-11-01'),
    tracks: [
      Track(
        id: 'main',
        measurement: const Measurement(MeasureType.quantity, unit: 'glasses'),
        target: Target(comparator, target),
      ),
    ],
    schedule: schedule ?? Schedule(Every(1, EveryUnit.day, d('2026-11-01'))),
    policy: const Policy(),
    createdAt: at,
    createdBy: 'u',
  );
  return buildItemView(
    Item(
      id: 'i1',
      structure: Structure.simple,
      name: 'Water',
      timezone: 'UTC',
      createdBy: 'u',
      createdAt: at,
      versions: [version],
    ),
    entries: [
      for (final (i, e) in done.entries.indexed)
        Entry(
          id: 'e$i',
          itemId: 'i1',
          userId: 'u',
          op: EntryOp.add,
          trackId: 'main',
          amount: e.value,
          occurredAt: DateTime.parse('${e.key}T09:00:00Z'),
          occurredOn: d(e.key),
          tz: 'UTC',
          idempotencyKey: 'k$i',
          recordedAt: at.add(Duration(seconds: i)),
          deviceId: 'dev',
        ),
    ],
    today: d(today),
  );
}

void main() {
  test('a day short of its target, with what is left; today too', () {
    expect(
      partlyDoneDays(view({'2026-11-01': 6, '2026-11-02': 8, '2026-11-05': 1})),
      {d('2026-11-01'): 2, d('2026-11-05'): 7},
    );
  });

  test('no rounding dust in what is left', () {
    expect(partlyDoneDays(view({'2026-11-01': 0.1}, target: 0.3)), {
      d('2026-11-01'): 0.2,
    });
  });

  test('not for an amount over a week, or a limit', () {
    expect(
      partlyDoneDays(
        view({
          '2026-11-02': 3,
        }, schedule: const Schedule(PeriodQuota(QuotaPeriod.week))),
      ),
      isEmpty,
    );
    expect(
      partlyDoneDays(view({'2026-11-01': 3}, comparator: Comparator.atMost)),
      isEmpty,
    );
  });
}
