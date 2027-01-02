import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'limits.dart';
import 'text.dart';
import 'today.dart';

// What the top of an item's page says (UX spec 3.4): a title and a line.

typedef PageHead = ({String title, String? line});

/// "25 of the last 30 days", "3 of 3 days so far", "11 of the last 13 times".
String recentLine(RecentKept r) {
  final unit = r.unit == null
      ? (r.of == 1 ? 'time' : 'times')
      : everyUnitWord(r.unit!, r.of);
  return r.all
      ? '${r.done} of ${r.of} $unit so far'
      : '${r.done} of the last ${r.of} $unit';
}

String _count(int n, EveryUnit? unit) =>
    unit == null ? '$n in a row' : '$n ${everyUnitWord(unit, n)}';

/// A habit's page: its streak, what today decides after a miss, or, once it
/// has ended, how much was kept lately. Never a zero (rule 23).
PageHead habitHead(ItemView v, StreakStory s) {
  final unit = streakUnitOf(v.version.schedule.rule);
  final limit = kindOf(v.version) == HabitKind.limit;
  final recent = s.recent;
  final kept = recent == null ? null : recentLine(recent);
  final keptSentence = kept == null
      ? null
      : limit
      ? 'Within your limit $kept.'
      : '$kept.';
  final best = _count(s.best, unit);
  final average = limit ? averageUse(v) : null;
  // What a limit is for: how much it is, lately (AV8).
  final usual = average == null
      ? null
      : 'About ${formatAmount(num.parse(average.toStringAsFixed(1)))} a '
            '${switch (limitPeriodOf(v)) {
              null => 'day',
              final p => quotaPeriodWord(p),
            }}.';
  switch (s.state) {
    case StreakState.none:
      return (
        title: limit ? 'Counting from today' : 'Not started yet',
        line: limit ? null : 'The first time starts a streak.',
      );
    case StreakState.going:
      final first = s.current == 1;
      return (
        title: first
            ? '${unit == null ? 'The first' : '${capitalise(everyUnitWord(unit, 1))} 1'}'
                  ' of a new streak'
            : unit == null
            ? best == _count(s.current, unit)
                  ? '$best, and going'
                  : '${s.current} in a row, and going'
            : '${_count(s.current, unit)} going',
        line: [
          ?keptSentence,
          if (s.best > s.current)
            'Your longest was $best.'
          else if (!first)
            'Your longest streak yet.',
          ?usual,
        ].join(' '),
      );
    case StreakState.atRisk:
      final keep = _count(s.current, unit);
      final when = v.current == null
          ? 'next time'
          : switch (unit) {
              EveryUnit.week => 'this week',
              EveryUnit.month => 'this month',
              EveryUnit.year => 'this year',
              _ => 'today',
            };
      return (
        title: limit
            ? 'Stay within it $when to keep your $keep'
            : 'Do it $when to keep your $keep',
        line: [?keptSentence, ?usual].join(' '),
      );
    case StreakState.ended:
      final much = recent != null && recent.done * 2 >= recent.of;
      final since = v.lastDone;
      return (
        title: much || since == null || limit
            ? limit
                  ? 'Within your limit ${kept ?? 'so far'}'
                  : 'You did it ${switch (recent?.unit) {
                      null => '',
                      EveryUnit.day => 'on ',
                      _ => 'in ',
                    }}${kept ?? 'before'}'
            : 'Last done ${daysAgo(since, v.today)}',
        line: ['Your longest streak was $best.', ?usual].join(' '),
      );
  }
}

/// Something to stop: the days so far, and what still stands after a slip.
PageHead stopHead(ItemView v) {
  final s = stopCountOf(v);
  return (
    title: s.days < 1 ? 'Counting from today' : daysWord(s.days),
    line: [
      if (s.longest > s.days)
        'Your longest was ${daysWord(s.longest)}.'
      else if (s.days > 1)
        'Your longest yet.',
      if (s.recentKept < s.recentDays)
        '${s.recentKept} of the last ${s.recentDays} days without.',
    ].join(' '),
  );
}

/// A chore or a one-off: when it was last done, and when it is next for.
/// [doneWord] is who did it today, where that matters ("Done by Sam").
PageHead choreHead(ItemView v, {required bool doneToday, String? doneWord}) {
  final today = v.today;
  final last = v.lastDone;
  final due = v.current?.occurrence.dueOn;
  return (
    title: doneToday && !v.isDue
        ? doneWord ?? 'Done today'
        : last == null
        ? 'Not done yet'
        : 'Last done ${daysAgo(last, today)}',
    line: v.isOverdue && v.overdueSince != null
        ? 'Waiting ${sinceWord(v.overdueSince!, today)}'
        : v.isDue
        ? due != null && due.isAfter(today)
              ? capitalise(byDayWord(due, today))
              : 'For today'
        : v.nextDue == null
        ? null
        : 'Next ${onDayWord(v.nextDue!, today)}',
  );
}

/// How long after the time before it each of [days] was, latest first: "4
/// days", and "first time" for the one that starts it.
String gapWord(List<LocalDate> days, int i) => i == days.length - 1
    ? 'first time'
    : daysWord(days[i + 1].daysUntil(days[i]));
