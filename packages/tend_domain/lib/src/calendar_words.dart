// Day and month names, written once (UX spec 3: words, never numbers, for
// days and months). A weekday is DateTime's 1 (Monday) to 7 (Sunday);
// Sunday may also be 0, as `LocalDate.weekday0` gives it.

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
