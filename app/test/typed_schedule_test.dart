import 'package:flutter_test/flutter_test.dart';
import 'package:tend/ui/typed_schedule.dart';
import 'package:tend_domain/tend_domain.dart';

void main() {
  final today = LocalDate.parse('2026-11-24');

  test('reads the simple phrases', () {
    expect(parseTypedSchedule('daily', today)!.sentence, 'Every day');
    expect(parseTypedSchedule('daily', today)!.rule, Every(1, EveryUnit.day, today)); // S2
    expect(parseTypedSchedule('Every 3 days', today)!.rule, isA<Every>());
    expect((parseTypedSchedule('every 2 weeks', today)!.rule as Every).n, 2);
    final q = parseTypedSchedule('3 times a week', today)!;
    expect(q.isQuota, isTrue);
    expect(q.times, 3);
    expect((parseTypedSchedule('every Monday', today)!.rule as Weekdays).days, {
      1,
    });
    expect(
      (parseTypedSchedule('every mondays', today)!.rule as Weekdays).days,
      {1},
    );
  });

  test('anything else is left alone', () {
    for (final s in ['', 'whenever', 'every 0 days', 'every blursday']) {
      expect(parseTypedSchedule(s, today), isNull, reason: s);
    }
  });
}
