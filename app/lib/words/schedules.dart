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
      final per = quotaPeriodWord(rule.period);
      return 'Any days in the $per';
    case AfterCompletion():
      final every = rule.n == 1
          ? 'Every ${everyUnitWord(rule.unit, 1)}'
          : 'Every ${rule.n} ${everyUnitWord(rule.unit, rule.n)}';
      return '$every, from when I last did it';
    case OneTime():
      return rule.dueOn == null
          ? 'Just once'
          : 'Just once, ${dueByWord(rule.dueOn!)}';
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

/// "5 km", "20 min": an amount with what it is counted in. A time with no
/// unit is in seconds (5.3).
String amountWord(num value, Measurement m) =>
    m.type == MeasureType.duration && m.unit == null
    ? '${formatAmount((value / 60).round())} min'
    : '${formatAmount(value)} ${m.unit ?? 'times'}';

/// What a day has of its own, amount first: "10 km" and "Long run".
List<String> ownWords(String? name, (num, Measurement)? amount) => [
  if (amount case (final value, final m)) amountWord(value, m),
  ?name,
];

/// The "Does it change?" row: "Same every time", or what differs.
String changesWord(Schedule schedule, Track? track) =>
    variesLine(schedule, track) ?? 'Same every time';

const _variesByDay = 'varies by day';

/// The amount of an item whose days differ (G3): "5 km, 10 on Sat", or
/// "5 to 10 km, varies by day" when more than two do or no day has the usual
/// one. Null when every day asks for the same.
String? varyingAmount(ScheduleRule rule, Track? track) {
  final target = track?.target;
  if (target == null) return null;
  final days = weekdaysOf(rule).toList()..sort();
  num on(int day) => target.dayOverrides[day] ?? target.value;
  final own = [
    for (final day in days)
      if (on(day) != target.value) day,
  ];
  if (own.isEmpty) return null;
  if (own.length <= 2 && own.length < days.length) {
    return [
      amountWord(target.value, track!.measurement),
      for (final day in own) '${formatAmount(on(day))} on ${weekdayShort(day)}',
    ].join(', ');
  }
  final all = days.map(on).toList()..sort();
  final most = amountWord(all.last, track!.measurement);
  return all.first == all.last
      ? most
      : '${formatAmount(all.first)} to $most, $_variesByDay';
}

/// What differs by weekday, in one line: "5 km, 10 on Sat · Long run on
/// Sat". Null when nothing does.
String? variesLine(Schedule schedule, Track? track) {
  final amount = varyingAmount(schedule.rule, track);
  final days = weekdaysOf(schedule.rule);
  final names = {
    for (final MapEntry(:key, :value)
        in (schedule.variations?.names ?? const <int, String>{}).entries)
      if (days.contains(key)) key: value,
  };
  final named = names.isEmpty
      ? null
      : names.length > 2
      ? _variesByDay
      : [
          for (final day in names.keys.toList()..sort())
            '${names[day]} on ${weekdayShort(day)}',
        ].join(', ');
  if (amount == null) return named;
  if (named == null || amount.endsWith(_variesByDay) && named == _variesByDay) {
    return amount;
  }
  return '$amount · $named';
}

/// The sentence for a version, reading the target for "3 times a week", and
/// saying what differs by weekday.
String versionSentence(ItemVersion v) {
  final rule = v.schedule.rule;
  final target = mainTrack(v)?.target;
  return rule is PeriodQuota && target != null
      ? quotaSentence(rule.period, target.value)
      : [
          scheduleSentence(v.schedule),
          ?variesLine(v.schedule, mainTrack(v)),
        ].join(' · ');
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
/// before has no [clock]: "Tomorrow, every day". An occurrence that has its
/// own [name] or [amount] says those instead of the schedule: "Long run ·
/// 10 km · 8:00 am".
String reminderLine(
  Schedule schedule, {
  String? clock,
  bool h24 = false,
  String? name,
  (num, Measurement)? amount,
}) {
  final own = [
    ?name,
    if (amount case (final value, final m)) amountWord(value, m),
  ].join(' · ');
  if (own.isNotEmpty) {
    return clock == null
        ? 'Tomorrow: $own'
        : '$own · ${slotLabel(clock, h24: h24)}';
  }
  final sentence = scheduleSentence(schedule);
  if (clock == null) {
    return 'Tomorrow, ${sentence[0].toLowerCase()}${sentence.substring(1)}';
  }
  return '$sentence · ${slotLabel(clock, h24: h24)}';
}
