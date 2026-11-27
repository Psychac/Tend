import 'local_date.dart';
import 'schedule.dart';

const _weekdayLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

/// Relative when close ("today", "tomorrow", "Tue"), absolute otherwise.
String formatDate(LocalDate date, LocalDate today) {
  final diff = today.daysUntil(date);
  if (diff == 0) return 'today';
  if (diff == 1) return 'tomorrow';
  if (diff == -1) return 'yesterday';
  if (diff > 1 && diff <= 6) return _weekdayShort[date.isoWeekday - 1];
  final md = '${date.day} ${_months[date.month - 1]}';
  if (diff > 0) return '${_weekdayShort[date.isoWeekday - 1]} $md';
  return md;
}

/// A date in plain words with no relative part: "Tue 1 Dec". For sentences
/// that must not change from day to day.
String plainDate(LocalDate date) =>
    '${_weekdayShort[date.isoWeekday - 1]} ${date.day} ${_months[date.month - 1]}';

/// "3 days ago", "yesterday", "today".
String daysAgo(LocalDate then, LocalDate today) {
  final n = then.daysUntil(today);
  if (n <= 0) return 'today';
  if (n == 1) return 'yesterday';
  return '$n days ago';
}

String _unitWord(EveryUnit u, int n) {
  final base = switch (u) {
    EveryUnit.day => 'day',
    EveryUnit.week => 'week',
    EveryUnit.month => 'month',
    EveryUnit.year => 'year',
  };
  return n == 1 ? base : '${base}s';
}

String _ordinal(int n) {
  if (n == -1) return 'last';
  final mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// Plain-words description of a schedule, never internal terms (UX 3.5).
String scheduleSentence(Schedule schedule) {
  final rule = schedule.rule;
  switch (rule) {
    case Every():
      final base = rule.n == 1
          ? 'Every ${_unitWord(rule.unit, 1)}'
          : 'Every ${rule.n} ${_unitWord(rule.unit, rule.n)}';
      final a = rule.anchor;
      return switch (rule.unit) {
        EveryUnit.week => '$base on ${_weekdayLong[a.isoWeekday - 1]}',
        // N6: say which day, so "Every year" is not left without its date.
        EveryUnit.month => '$base on the ${_ordinal(a.day)}',
        EveryUnit.year => '$base on ${a.day} ${_months[a.month - 1]}',
        EveryUnit.day => base,
      };
    case Weekdays():
      if (rule.days.length == 7) return 'Every day';
      final days = rule.days.toList()..sort();
      return 'Every ${days.map((d) => _weekdayShort[d - 1]).join(', ')}';
    case MonthDays():
      final days = rule.days.toList()
        ..sort((a, b) {
          if (a == MonthDays.lastDay) return 1;
          if (b == MonthDays.lastDay) return -1;
          return a.compareTo(b);
        });
      final text = days
          .map((d) => d == MonthDays.lastDay ? 'last day' : _ordinal(d))
          .join(', ');
      return 'On the $text of each month';
    case NthWeekday():
      final n = rule.n == -1 ? 'last' : _ordinal(rule.n);
      return 'The $n ${_weekdayLong[rule.weekday - 1]} of each month';
    case YearDates():
      final dates = rule.dates
          .map((d) => '${d.day} ${_months[d.month - 1]}')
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
          ? 'Every ${_unitWord(rule.unit, 1)}'
          : 'Every ${rule.n} ${_unitWord(rule.unit, rule.n)}';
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
  final per = period == QuotaPeriod.week ? 'week' : 'month';
  if (times == 1) return 'Once a $per';
  final n = times == times.roundToDouble() ? times.toInt() : times;
  return '$n times a $per';
}
