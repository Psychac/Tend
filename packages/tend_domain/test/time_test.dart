import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

/// Kolkata at +05:30, and a test zone that springs forward at 01:00 UTC on
/// 29 Mar 2026 (local 02:00 becomes 03:00).
class FakeZones implements ZoneResolver {
  @override
  Duration offsetAt(String zone, DateTime instant) => switch (zone) {
    'Asia/Kolkata' => const Duration(hours: 5, minutes: 30),
    'Europe/Test' =>
      instant.isBefore(DateTime.utc(2026, 3, 29, 1))
          ? const Duration(hours: 1)
          : const Duration(hours: 2),
    _ => Duration.zero,
  };
}

final zones = FakeZones();

DateTime next(DateTime at, String zone, {int dayStartHour = 0}) =>
    nextDayStart(at, zone, zones, UserSettings(dayStartHour: dayStartHour));

void main() {
  group('the next day start (T1, TX10)', () {
    test('T1 midnight in UTC', () {
      expect(
        next(DateTime.utc(2026, 11, 17, 9), 'UTC'),
        DateTime.utc(2026, 11, 18),
      );
    });

    test('T1 exactly at the turn, the next one is a day later', () {
      expect(
        next(DateTime.utc(2026, 11, 18), 'UTC'),
        DateTime.utc(2026, 11, 19),
      );
    });

    test('T1 the zone offset and the day start hour both count', () {
      // 01:30 on 18 Nov in Kolkata, before a 04:00 day start: still the
      // 17th, which ends at 04:00 local, 22:30 UTC.
      expect(
        next(DateTime.utc(2026, 11, 17, 20), 'Asia/Kolkata', dayStartHour: 4),
        DateTime.utc(2026, 11, 17, 22, 30),
      );
    });

    test('T1 the night clocks go forward, midnight still turns the day', () {
      expect(
        next(DateTime.utc(2026, 3, 28, 12), 'Europe/Test'),
        DateTime.utc(2026, 3, 28, 23),
      );
    });

    test('T1 when the start hour is skipped, the day turns at the jump', () {
      // Day start 02:00 local, which does not exist on 29 Mar: the day turns
      // when the clock jumps to 03:00, at 01:00 UTC.
      expect(
        next(DateTime.utc(2026, 3, 28, 12), 'Europe/Test', dayStartHour: 2),
        DateTime.utc(2026, 3, 29, 1),
      );
    });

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
            final why = '$zone $hour $at';
            expect(turn.isAfter(at), isTrue, reason: why);
            expect(
              occurredOnFor(turn, zone, zones, s),
              today.addDays(1),
              reason: why,
            );
            expect(
              occurredOnFor(
                turn.subtract(const Duration(minutes: 1)),
                zone,
                zones,
                s,
              ),
              today,
              reason: why,
            );
          }
        }
      }
    });
  });
}
