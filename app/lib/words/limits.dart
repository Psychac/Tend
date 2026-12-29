import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'schedules.dart';
import 'status.dart';
import 'text.dart';

// Limits and things to stop, in words (UX spec 3.10). Calm: nothing here
// praises or blames.

/// "2", "2 cups", "60 min": what a limit allows. "times" goes without
/// saying.
String _allowed(num value, Measurement m) => value == 0
    ? 'none'
    : m.unit == null || m.unit == 'times'
    ? formatAmount(value)
    : amountWord(value, m);

/// What a limit allows: "At most 2", "At most 2 cups, 4 on Sat", "None, 2 on
/// Sat", or "At most 1 to 4, varies by day".
String limitWord(ScheduleRule rule, Track track) {
  final target = track.target!;
  final m = track.measurement;
  num on(int day) => target.dayOverrides[day] ?? target.value;
  final days = weekdaysOf(rule).toList()..sort();
  final own = [
    for (final day in days)
      if (on(day) != target.value) day,
  ];
  if (own.length > 2) {
    final all = days.map(on).toList()..sort();
    return 'At most ${formatAmount(all.first)} to '
        '${_allowed(all.last, m)}, varies by day';
  }
  return [
    target.value == 0 ? 'None' : 'At most ${_allowed(target.value, m)}',
    for (final day in own)
      '${on(day) == 0 ? 'none' : formatAmount(on(day))} on '
          '${weekdayShort(day)}',
  ].join(', ');
}

/// How long a limit is for: "a day", "a week", or the days that have one.
String limitPerWord(ScheduleRule rule) => switch (rule) {
  PeriodQuota(:final period) => 'a ${quotaPeriodWord(period)}',
  Weekdays(:final days) when days.length < 7 => lowerFirst(
    scheduleSentence(Schedule(rule)),
  ),
  _ => 'a day',
};

/// What a limit or something to stop is, where another item says how often:
/// "At most 2 a day". Null for something to do.
String? avoidedSentence(ItemVersion v) => switch (kindOf(v)) {
  HabitKind.build => null,
  HabitKind.stop => 'Counting the days',
  HabitKind.limit => _limitSentence(v.schedule.rule, mainTrack(v)!),
};

String _limitSentence(ScheduleRule rule, Track track) {
  final word = limitWord(rule, track);
  final per = limitPerWord(rule);
  return word.contains(',') || per.startsWith('every')
      ? '$word · ${capitalise(per)}'
      : '$word $per';
}

/// "counting from today", "counting from 3 Dec".
String countingFrom(LocalDate day, LocalDate today) =>
    'counting from ${lowerFirst(formatDate(day, today))}';

/// "12 days", "1 day".
String daysWord(int n) => '$n ${n == 1 ? 'day' : 'days'}';

/// The message after a use or a slip, given the item's view from [before] it
/// and [after] it: "Coffee: 1 left today", "Logged. That was 12 days."
String usedLine(ItemView before, ItemView after) {
  if (kindOf(after.version) != HabitKind.stop) {
    return '${after.item.name}: '
        '${lowerFirst(statusText(statusOf(after), after.today))}';
  }
  final days = before.daysSince ?? 0;
  return days < 1 ? 'Logged.' : 'Logged. That was ${daysWord(days)}.';
}

String _lastPeriod(QuotaPeriod? p) =>
    p == null ? 'yesterday' : 'last ${quotaPeriodWord(p)}';

/// The question about a period nothing was logged in: "Coffee: none
/// yesterday?"
String limitQuestion(ItemView v) =>
    '${v.item.name}: none ${_lastPeriod(limitPeriodOf(v))}?';

/// The message after answering it "None".
String saidNoneLine(ItemView v, {required bool past}) =>
    '${v.item.name}: none ${past ? _lastPeriod(limitPeriodOf(v)) : 'today'}';

/// A limit's week or month; null for a day.
QuotaPeriod? limitPeriodOf(ItemView v) => switch (v.version.schedule.rule) {
  PeriodQuota(:final period) => period,
  _ => null,
};
