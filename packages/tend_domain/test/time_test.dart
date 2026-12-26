import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  group('the next day start (T1, TX10)', () {
    // (name, now, zone, day start hour, expected next day start)
    final cases = [
      (
        'T1 midnight in UTC',
        DateTime.utc(2026, 11, 17, 9),
        'UTC',
        0,
        DateTime.utc(2026, 11, 18),
      ),
      (
        'T1 exactly at the turn, the next one is a day later',
        DateTime.utc(2026, 11, 18),
        'UTC',
        0,
        DateTime.utc(2026, 11, 19),
      ),
      // 01:30 on 18 Nov in Kolkata, before a 04:00 day start: still the 17th,
      // which ends at 04:00 local, 22:30 UTC.
      (
        'T1 the zone offset and the day start hour both count',
        DateTime.utc(2026, 11, 17, 20),
        'Asia/Kolkata',
        4,
        DateTime.utc(2026, 11, 17, 22, 30),
      ),
      (
        'T1 the night clocks go forward, midnight still turns the day',
        DateTime.utc(2026, 3, 28, 12),
        'Europe/Test',
        0,
        DateTime.utc(2026, 3, 28, 23),
      ),
      // Day start 02:00 local, which does not exist on 29 Mar: the day turns
      // when the clock jumps to 03:00, at 01:00 UTC.
      (
        'T1 when the start hour is skipped, the day turns at the jump',
        DateTime.utc(2026, 3, 28, 12),
        'Europe/Test',
        2,
        DateTime.utc(2026, 3, 29, 1),
      ),
    ];
    for (final (name, at, zone, hour, want) in cases) {
      test(name, () {
        final s = UserSettings(dayStartHour: hour);
        expect(nextDayStart(at, zone, zones, s), want);
      });
    }

    test('T1 it is always the first instant of the next tracking date', () {
      for (final zone in ['UTC', 'Asia/Kolkata', 'Europe/Test']) {
        for (final hour in [0, 2, 4, 23]) {
          final s = UserSettings(dayStartHour: hour);
          for (
            var at = DateTime.utc(2026, 3, 26);
            at.isBefore(DateTime.utc(2026, 4, 2));
            at = at.add(const Duration(minutes: 47))
          ) {
            final today = occurredOnFor(at, zone, zones, s);
            final turn = nextDayStart(at, zone, zones, s);
            final justBefore = turn.subtract(const Duration(minutes: 1));
            final why = '$zone $hour $at';
            expect(turn.isAfter(at), isTrue, reason: why);
            expect(
              occurredOnFor(turn, zone, zones, s),
              today.addDays(1),
              reason: why,
            );
            expect(
              occurredOnFor(justBefore, zone, zones, s),
              today,
              reason: why,
            );
          }
        }
      }
    });
  });

  group('wall clock to instant (TX38, QS72)', () {
    test('QS72 a time skipped by the clocks lands on the jump, either side '
        'of UTC', () {
      // 02:30 does not exist: the clock goes from 02:00 to 03:00.
      expect(
        instantOfWallClock(d('2026-03-29'), 2, 30, 'Europe/Test', zones),
        DateTime.utc(2026, 3, 29, 1),
      );
      expect(
        instantOfWallClock(d('2026-03-08'), 2, 30, 'America/Test', zones),
        DateTime.utc(2026, 3, 8, 7),
      );
    });

    test('QS72 a time the clocks go through twice is the first', () {
      expect(
        instantOfWallClock(d('2026-10-25'), 2, 30, 'Europe/Back', zones),
        DateTime.utc(2026, 10, 25, 0, 30),
      );
    });

    test('QS72 an ordinary time either side of a change is exact', () {
      for (final (date, zone, want) in [
        ('2026-03-07', 'America/Test', DateTime.utc(2026, 3, 7, 14)),
        ('2026-03-09', 'America/Test', DateTime.utc(2026, 3, 9, 13)),
        ('2026-10-24', 'Europe/Back', DateTime.utc(2026, 10, 24, 7)),
        ('2026-10-26', 'Europe/Back', DateTime.utc(2026, 10, 26, 8)),
      ]) {
        expect(instantOfWallClock(d(date), 9, 0, zone, zones), want);
        expect(localToInstant(d(date), '09:00', zone, zones), want);
      }
    });
  });
}
