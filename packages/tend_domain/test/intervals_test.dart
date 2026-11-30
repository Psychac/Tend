import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String iso) => LocalDate.parse(iso);
final t0 = DateTime.utc(2026, 1, 1);

ItemVersion ver(Schedule s, String from, {String id = 'v1', Policy? policy}) =>
    ItemVersion(
      id: id,
      itemId: 'i1',
      effectiveFrom: d(from),
      tracks: [Track.check()],
      schedule: s,
      policy: policy ?? const Policy(),
      createdAt: t0,
      createdBy: 'u',
    );

Item item(List<ItemVersion> versions) => Item(
  id: 'i1',
  name: 'Clean the filter',
  timezone: 'UTC',
  createdBy: 'u',
  createdAt: t0,
  versions: versions,
);

int _n = 0;
Entry en(EntryOp op, String on, {String? voids, String? id}) {
  final n = ++_n;
  return Entry(
    id: id ?? 'e$n',
    userId: 'u',
    deviceId: 'd',
    itemId: 'i1',
    op: op,
    voids: voids,
    occurredOn: d(on),
    recordedAt: t0.add(Duration(seconds: n)),
    tz: 'UTC',
    idempotencyKey: 'k$n',
  );
}

Entry done(String on, {String? id}) => en(EntryOp.complete, on, id: id);

void main() {
  final every30 = ver(
    const Schedule(AfterCompletion(30, EveryUnit.day)),
    '2026-01-01',
  );

  group('no streak, no strength (CH6)', () {
    test('CH6 a chore never tracks a streak, even if its version says so', () {
      for (final rule in const [
        AfterCompletion(30, EveryUnit.day),
        Usage('odometer', 5000),
        AsNeeded(),
      ]) {
        final v = ver(
          Schedule(rule),
          '2026-01-01',
          policy: const Policy(trackStreak: true, onMiss: OnMiss.fail),
        );
        final info = profileOf(item([v]), v);
        expect(info.trackStreak, isFalse, reason: '$rule');
        expect(info.onMiss, OnMiss.overdue, reason: '$rule');
      }
    });

    test('TK2 a one-off never tracks a streak either', () {
      final v = ver(
        Schedule(OneTime(d('2026-02-01'))),
        '2026-01-01',
        policy: const Policy(trackStreak: true),
      );
      expect(profileOf(item([v]), v).trackStreak, isFalse);
    });

    test('CH6 a chore view has no streak to show', () {
      final it = item([every30]);
      final view = buildItemView(
        it,
        entries: [done('2026-01-01'), done('2026-01-29'), done('2026-03-05')],
        today: d('2026-03-10'),
      );
      expect(view.info.trackStreak, isFalse);
      expect(view.streak.current, 0);
      expect(view.streak.best, 0);
    });
  });

  group('intervals kept against planned (CH6)', () {
    test('CH6 each gap between completions, against the plan', () {
      final out = keptIntervals(item([every30]), [
        done('2026-01-01'),
        done('2026-01-29'),
        done('2026-03-11'),
        done('2026-04-10'),
      ]);
      expect([for (final k in out) k.keptDays], [28, 41, 30]);
      expect([for (final k in out) k.plannedDays], [30, 30, 30]);
      expect([for (final k in out) k.daysOff], [-2, 11, 0]);
      expect(averageKeptDays(out), closeTo(33, 0.001));
    });

    test('CH6 a skip restarts the interval and is not itself a kept gap', () {
      final out = keptIntervals(item([every30]), [
        done('2026-01-01'),
        en(EntryOp.skip, '2026-02-05'),
        done('2026-03-01'),
      ]);
      // 1 Jan to the skip was dropped, not kept; the skip to 1 Mar was.
      expect(out, hasLength(1));
      expect(out.single.from, d('2026-02-05'));
      expect(out.single.keptDays, 24);
    });

    test('CH6 an undone completion is not counted', () {
      final wrong = done('2026-01-15', id: 'oops');
      final out = keptIntervals(item([every30]), [
        done('2026-01-01'),
        wrong,
        en(EntryOp.void_, '2026-01-15', voids: 'oops'),
        done('2026-02-02'),
      ]);
      expect([for (final k in out) k.keptDays], [32]);
    });

    test('CH6 the plan is the version in effect when the gap starts', () {
      final every60 = ver(
        const Schedule(AfterCompletion(60, EveryUnit.day)),
        '2026-02-01',
        id: 'v2',
      );
      final out = keptIntervals(item([every30, every60]), [
        done('2026-01-01'),
        done('2026-02-03'),
        done('2026-04-01'),
      ]);
      expect([for (final k in out) k.plannedDays], [30, 60]);
    });

    test('CH6 a monthly plan follows the calendar', () {
      final monthly = ver(
        const Schedule(AfterCompletion(1, EveryUnit.month)),
        '2026-01-01',
      );
      final out = keptIntervals(item([monthly]), [
        done('2026-01-31'),
        done('2026-03-01'),
      ]);
      // 31 Jan plus a month is 28 Feb in 2026: 28 days planned, 29 kept.
      expect(out.single.plannedDays, 28);
      expect(out.single.daysOff, 1);
    });

    test('CH6 nothing to show with fewer than two anchors', () {
      expect(keptIntervals(item([every30]), [done('2026-01-01')]), isEmpty);
      expect(averageKeptDays(const []), isNull);
    });
  });
}
