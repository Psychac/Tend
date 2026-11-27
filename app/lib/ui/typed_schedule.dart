import 'package:tend_domain/tend_domain.dart';

import 'custom_schedule_sheet.dart';

/// Reads a few simple phrases into a schedule ("every 3 days", "every 2 weeks",
/// "3 times a week", "every Monday", "daily"). Returns null for anything else;
/// the quick picks stay and saving is never blocked (UX 3.4).
When? parseTypedSchedule(String input, LocalDate today) {
  final s = input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return null;

  if (s == 'daily' || s == 'every day' || s == 'each day') {
    // S2: daily is Every(1, day), the same form the presets use.
    return When(Every(1, EveryUnit.day, today));
  }
  if (s == 'weekly' || s == 'every week') {
    return When(Every(1, EveryUnit.week, today));
  }
  if (s == 'monthly' || s == 'every month') {
    return When(Every(1, EveryUnit.month, today));
  }
  if (s == 'yearly' || s == 'annually' || s == 'every year') {
    return When(Every(1, EveryUnit.year, today));
  }

  // "of each month" and its variants, optional after a day of the month.
  const ofMonth = r'(?: of)?(?: the| each| every)? month| monthly';

  final last = RegExp('^(?:on )?(?:the )?last day(?:$ofMonth)?\$')
      .firstMatch(s);
  if (last != null) return const When(MonthDays({MonthDays.lastDay}));

  final monthDay = RegExp(
    '^(?:on )?(?:the )?(\\d{1,2})(?:st|nd|rd|th)?(?:$ofMonth)\$',
  ).firstMatch(s);
  if (monthDay != null) {
    final n = int.parse(monthDay.group(1)!);
    if (n < 1 || n > 31) return null;
    return When(MonthDays({n}));
  }

  final yearDate = _yearDate(s);
  if (yearDate != null) return When(YearDates([yearDate]));

  final every = RegExp(r'^every (\d{1,3}) (day|week|month|year)s?$')
      .firstMatch(s);
  if (every != null) {
    final n = int.parse(every.group(1)!);
    if (n < 1) return null;
    final unit = EveryUnit.values.byName(every.group(2)!);
    return When(Every(n, unit, today));
  }

  final quota = RegExp(r'^(\d{1,2}) (?:times?|x) (?:a|per|each) (week|month)$')
      .firstMatch(s);
  if (quota != null) {
    final n = int.parse(quota.group(1)!);
    if (n < 1) return null;
    final period = quota.group(2) == 'week'
        ? QuotaPeriod.week
        : QuotaPeriod.month;
    return When(PeriodQuota(period), times: n);
  }

  const days = {
    'monday': 1,
    'mon': 1,
    'tuesday': 2,
    'tue': 2,
    'tues': 2,
    'wednesday': 3,
    'wed': 3,
    'thursday': 4,
    'thu': 4,
    'thur': 4,
    'thurs': 4,
    'friday': 5,
    'fri': 5,
    'saturday': 6,
    'sat': 6,
    'sunday': 7,
    'sun': 7,
  };
  final day = RegExp(r'^every (\w+?)s?$').firstMatch(s);
  if (day != null) {
    final name = day.group(1)!;
    final n = days[name] ?? days[day.group(0)!.substring(6)];
    if (n != null) return When(Weekdays({n}));
  }

  // "first monday", "the last friday of the month", "every 2nd tuesday".
  const nths = {
    'first': 1,
    '1st': 1,
    'second': 2,
    '2nd': 2,
    'third': 3,
    '3rd': 3,
    'fourth': 4,
    '4th': 4,
    'last': -1,
  };
  final nth = RegExp('^(?:on |every )?(?:the )?(\\w+) (\\w+?)s?(?:$ofMonth)?\$')
      .firstMatch(s);
  if (nth != null) {
    final n = nths[nth.group(1)!];
    final w = days[nth.group(2)!] ?? days['${nth.group(2)!}s'];
    if (n != null && w != null) return When(NthWeekday(n, w));
  }
  return null;
}

const _months = {
  'jan': 1,
  'january': 1,
  'feb': 2,
  'february': 2,
  'mar': 3,
  'march': 3,
  'apr': 4,
  'april': 4,
  'may': 5,
  'jun': 6,
  'june': 6,
  'jul': 7,
  'july': 7,
  'aug': 8,
  'august': 8,
  'sep': 9,
  'sept': 9,
  'september': 9,
  'oct': 10,
  'october': 10,
  'nov': 11,
  'november': 11,
  'dec': 12,
  'december': 12,
};

/// "every year on 4 march", "yearly on march 4", "every 4th of march".
YearDate? _yearDate(String s) {
  final dayFirst = RegExp(
    r'^(?:every year on |yearly on |annually on |every )(?:the )?(\d{1,2})(?:st|nd|rd|th)?(?: of)? ([a-z]+)$',
  ).firstMatch(s);
  final monthFirst = RegExp(
    r'^(?:every year on |yearly on |annually on |every )([a-z]+) (\d{1,2})(?:st|nd|rd|th)?$',
  ).firstMatch(s);
  final int? month;
  final int day;
  if (dayFirst != null) {
    month = _months[dayFirst.group(2)!];
    day = int.parse(dayFirst.group(1)!);
  } else if (monthFirst != null) {
    month = _months[monthFirst.group(1)!];
    day = int.parse(monthFirst.group(2)!);
  } else {
    return null;
  }
  if (month == null || day < 1) return null;
  if (day > DateTime.utc(2024, month + 1, 0).day) return null;
  return YearDate(month, day);
}
