import 'package:flutter_test/flutter_test.dart';
import 'package:tend/ui/screens/typed_schedule.dart';
import 'package:tend_domain/tend_domain.dart';

void main() {
  final today = LocalDate.parse('2026-11-24');

  test('reads the simple phrases', () {
    expect(parseTypedSchedule('daily', today)!.sentence, 'Every day');
    expect(
      parseTypedSchedule('daily', today)!.rule,
      Every(1, EveryUnit.day, today),
    ); // S2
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

  test('reads days of the month, weekdays of the month and yearly dates', () {
    Object? rule(String s) => parseTypedSchedule(s, today)?.rule;
    expect(rule('yearly'), Every(1, EveryUnit.year, today));
    for (final s in [
      'last day of the month',
      'the last day of each month',
      'on the last day',
    ]) {
      expect(rule(s), const MonthDays({MonthDays.lastDay}), reason: s);
    }
    for (final s in [
      '15th of each month',
      'the 15th of every month',
      '15 monthly',
      'on the 15th of the month',
    ]) {
      expect(rule(s), const MonthDays({15}), reason: s);
    }
    for (final s in [
      'first monday',
      'the 1st monday of the month',
      'every first mondays',
    ]) {
      expect(rule(s), const NthWeekday(1, 1), reason: s);
    }
    expect(rule('last friday of each month'), const NthWeekday(-1, 5));
    for (final s in [
      'every year on 4 march',
      'yearly on march 4th',
      'every 4th of mar',
    ]) {
      expect(rule(s), const YearDates([YearDate(3, 4)]), reason: s);
    }
    expect(rule('every year on 29 feb'), const YearDates([YearDate(2, 29)]));
  });

  test('anything else is left alone', () {
    for (final s in [
      '',
      'whenever',
      'every 0 days',
      'every blursday',
      '32nd of each month',
      'fifth monday',
      'every year on 30 feb',
      'every year on 4 smarch',
    ]) {
      expect(parseTypedSchedule(s, today), isNull, reason: s);
    }
  });
}
