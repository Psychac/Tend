import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'clock.dart';
import 'text.dart';

// Schedules in plain words, never internal terms (UX spec 3.5).

/// Plain-words description of a schedule, never internal terms (UX 3.5).
String scheduleSentence(Schedule schedule) {
  final rule = schedule.rule;
  switch (rule) {
    case Every():
      final base = rule.n == 1
          ? 'Every ${everyUnitWord(rule.unit, 1)}'
          : 'Every ${rule.n} ${everyUnitWord(rule.unit, rule.n)}';
      final a = rule.anchor;
      return switch (rule.unit) {
        EveryUnit.week => '$base on ${weekdayName(a.isoWeekday)}',
        // N6: say which day, so "Every year" is not left without its date.
        EveryUnit.month => '$base on the ${ordinal(a.day)}',
        EveryUnit.year => '$base on ${a.day} ${monthShort(a.month)}',
        EveryUnit.day => base,
      };
    case Weekdays():
      if (rule.days.length == 7) return 'Every day';
      final days = rule.days.toList()..sort();
      return 'Every ${days.map(weekdayShort).join(', ')}';
    case MonthDays():
      final days = rule.days.toList()
        ..sort((a, b) {
          if (a == MonthDays.lastDay) return 1;
          if (b == MonthDays.lastDay) return -1;
          return a.compareTo(b);
        });
      final text = days.map(monthDayWord).join(', ');
      return 'On the $text of each month';
    case NthWeekday():
      final n = rule.n == -1 ? 'last' : ordinal(rule.n);
      return 'The $n ${weekdayName(rule.weekday)} of each month';
    case YearDates():
      final dates = rule.dates
          .map((d) => '${d.day} ${monthShort(d.month)}')
          .join(', ');
      return 'Every year on $dates';
    case SpecificDates():
      final n = rule.dates.length;
      return n == 1 ? 'On 1 date' : 'On $n dates';
    case PeriodQuota():
      final per = rule.period == QuotaPeriod.week ? 'week' : 'month';
      return 'Any days in the $per';
    case AfterCompletion():
      final every = rule.n == 1
          ? 'Every ${everyUnitWord(rule.unit, 1)}'
          : 'Every ${rule.n} ${everyUnitWord(rule.unit, rule.n)}';
      return '$every, from when I last did it';
    case OneTime():
      return rule.dueOn == null
          ? 'Just once'
          : 'Just once, by ${plainDate(rule.dueOn!)}';
    case AsNeeded():
      return 'No schedule';
    case Usage():
      return 'Every ${rule.every} units of use';
    case Triggered():
      return 'After ${rule.eventName}';
    case AnyOf():
      return 'Whichever comes first';
  }
}

/// "3 times a week", "Once a month": the sentence for a count-per-period
/// habit, given its target value.
String quotaSentence(QuotaPeriod period, num times) {
  final per = quotaPeriodWord(period);
  if (times == 1) return 'Once a $per';
  return '${formatAmount(times)} times a $per';
}

/// The sentence for a version, reading the target for "3 times a week".
String versionSentence(ItemVersion v) {
  final rule = v.schedule.rule;
  final target = mainTrack(v)?.target;
  return rule is PeriodQuota && target != null
      ? quotaSentence(rule.period, target.value)
      : scheduleSentence(v.schedule);
}

/// Plain words for a pick under "When": "Every week on Tuesday",
/// "3 times a week".
extension WhenWords on When {
  String get sentence {
    final r = rule;
    final n = times;
    return r is PeriodQuota && n != null
        ? quotaSentence(r.period, n)
        : scheduleSentence(Schedule(r));
  }
}

/// The line a reminder shows under the item's name (UX spec 4): the
/// schedule and the item's time, "Every day · 8:00 am". A warning the day
/// before has no [clock]: "Tomorrow, every day".
String reminderLine(Schedule schedule, {String? clock, bool h24 = false}) {
  final sentence = scheduleSentence(schedule);
  if (clock == null) {
    return 'Tomorrow, ${sentence[0].toLowerCase()}${sentence.substring(1)}';
  }
  return '$sentence · ${slotLabel(clock, h24: h24)}';
}
