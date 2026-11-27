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
  return null;
}
