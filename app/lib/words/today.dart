import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';

// Today's and You's own words (UX spec 3.1, 3.8).

/// The title over a group of Today's rows.
String todayGroupTitle(TodayGroup g) => switch (g) {
  TodayGroup.overdue => 'Waiting for you',
  TodayGroup.morning => 'Morning',
  TodayGroup.afternoon => 'Afternoon',
  TodayGroup.evening => 'Evening',
  TodayGroup.anytime => 'Anytime',
  TodayGroup.watched => 'Keeping an eye on',
};

/// The words for the week so far (UX spec 3.8).
extension WeekGlanceLine on WeekGlance {
  /// One plain, kind line about the week.
  String line() {
    final today = days.last;
    final past = days.where((d) => d != today && (due[d] ?? 0) > 0).toList();
    if (past.isEmpty && (due[today] ?? 0) == 0) {
      return 'A fresh week. Nothing was due yet.';
    }
    if (past.isNotEmpty && past.every(complete)) {
      return complete(today)
          ? 'Every day done so far.'
          : 'Every day done so far. Today is still open.';
    }
    final quiet = past.lastWhere((d) => !complete(d), orElse: () => today);
    final afterQuiet = past.where((d) => d.isAfter(quiet)).toList();
    if (quiet != today &&
        (afterQuiet.isNotEmpty || complete(today)) &&
        afterQuiet.every(complete)) {
      return 'Back on track after a quiet ${weekdayName(quiet.weekday0)}.';
    }
    if (complete(today)) return 'Today is done.';
    return doneTotal == 0
        ? 'Nothing done yet this week. One thing is a start.'
        : '$doneTotal done this week. Keep going.';
  }
}
