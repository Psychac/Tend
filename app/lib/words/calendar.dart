import 'package:tend_domain/tend_domain.dart';

// Day and month names and dates in words, written once (UX spec 3). A
// weekday is DateTime's 1 (Monday) to 7 (Sunday); Sunday may also be 0, as
// `LocalDate.weekday0` gives it.

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String _day(int weekday) => _weekdays[(weekday - 1) % 7];

/// "Monday".
String weekdayName(int weekday) => _day(weekday);

/// "Mon".
String weekdayShort(int weekday) => _day(weekday).substring(0, 3);

/// "M".
String weekdayLetter(int weekday) => _day(weekday).substring(0, 1);

/// "January", for [month] 1 to 12.
String monthName(int month) => _months[month - 1];

/// "Jan", for [month] 1 to 12.
String monthShort(int month) => _months[month - 1].substring(0, 3);

/// Relative when close ("today", "tomorrow", "Tue"), absolute otherwise.
String formatDate(LocalDate date, LocalDate today) {
  final diff = today.daysUntil(date);
  if (diff == 0) return 'today';
  if (diff == 1) return 'tomorrow';
  if (diff == -1) return 'yesterday';
  if (diff > 1 && diff <= 6) return weekdayShort(date.isoWeekday);
  final md = '${date.day} ${monthShort(date.month)}';
  if (diff > 0) return '${weekdayShort(date.isoWeekday)} $md';
  return md;
}

/// A date in plain words with no relative part: "Tue 1 Dec". For sentences
/// that must not change from day to day.
String plainDate(LocalDate date) =>
    '${weekdayShort(date.isoWeekday)} ${date.day} ${monthShort(date.month)}';

/// A one-off's due date, the one way the screens say it: "by Tue 1 Dec"
/// (QS106).
String dueByWord(LocalDate due) => 'by ${plainDate(due)}';

/// How long before a date something shows: "On the day", "A day before",
/// "A week before", "Two weeks before", or "5 days before" (QS106).
String daysBeforeWord(int days) => switch (days) {
  0 => 'On the day',
  1 => 'A day before',
  7 => 'A week before',
  14 => 'Two weeks before',
  _ => '$days days before',
};

/// "3 days ago", "yesterday", "today".
String daysAgo(LocalDate then, LocalDate today) {
  final n = then.daysUntil(today);
  if (n <= 0) return 'today';
  if (n == 1) return 'yesterday';
  return '$n days ago';
}

/// "Friday 4 December".
String dateLine(LocalDate d) =>
    '${weekdayName(d.weekday0)} ${d.day} ${monthName(d.month)}';
