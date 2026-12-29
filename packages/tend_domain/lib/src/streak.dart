import 'entry.dart';
import 'local_date.dart';
import 'period.dart';
import 'policy.dart';
import 'schedule.dart';

// ---------------------------------------------------------------------------
// Streak (7.4)

/// The current and best run of consecutive periods (K5).
class Streak {
  const Streak({required this.current, required this.best});
  final int current;
  final int best;

  @override
  String toString() => 'Streak(current $current, best $best)';
}

/// The streak over [results], oldest first (K1 to K5, K7).
///
/// `completed` extends it, `failed` breaks it, and `skipped`, `tracked`,
/// `unconfirmed`, `open` and `upcoming` are ignored (an open period never
/// breaks a streak, K5). `partial` follows `partialPolicy` (K3). A miss is
/// forgiven while fewer than `missTolerance` misses in a row have happened
/// (K4); the next one ends the streak. Tolerance 0 is a strict streak.
Streak streakOf(Iterable<PeriodResult> results, Policy policy) {
  final s = StreakCounter(policy.partialPolicy, policy.missTolerance);
  for (final r in results) {
    s.add(r.state);
  }
  return Streak(current: s.current, best: s.best);
}

/// Counts a streak one period at a time, by the rules of [streakOf].
class StreakCounter {
  StreakCounter(this.partialPolicy, this.missTolerance);
  final PartialPolicy partialPolicy;
  final int missTolerance;

  int get current => _current;
  int get best => _best;
  var _current = 0;
  var _best = 0;
  var _misses = 0;

  void add(PeriodState state) {
    final kind = switch (state) {
      PeriodState.completed => _Step.done,
      PeriodState.failed => _Step.miss,
      PeriodState.partial => switch (partialPolicy) {
        PartialPolicy.neutral => _Step.ignore,
        PartialPolicy.miss => _Step.miss,
        PartialPolicy.done => _Step.done,
      },
      _ => _Step.ignore,
    };
    switch (kind) {
      case _Step.ignore:
        break;
      case _Step.done:
        _current++;
        _misses = 0;
        if (_current > _best) _best = _current;
      case _Step.miss:
        _misses++;
        if (_misses > missTolerance) {
          _current = 0;
          _misses = 0;
        }
    }
  }
}

enum _Step { done, miss, ignore }

/// Days since the latest effective entry that [countsAsDone] (AV1, HB3),
/// or null when there is none. For avoid and as-needed items.
int? daysSinceLast(Iterable<Entry> effective, LocalDate today) =>
    lastDoneOn(effective)?.daysUntil(today);

/// The latest day an effective entry [countsAsDone], or null.
LocalDate? lastDoneOn(Iterable<Entry> effective) {
  LocalDate? last;
  for (final e in effective) {
    if (countsAsDone(e) && (last == null || e.occurredOn.isAfter(last))) {
      last = e.occurredOn;
    }
  }
  return last;
}

/// What one step of [rule]'s streak is: a day, a week, a month or a year
/// (a "3 week streak"). Null when the steps are not even (set dates, a
/// one-off, as needed): the streak is then just a count in a row.
EveryUnit? streakUnitOf(ScheduleRule rule) => switch (rule) {
  PeriodQuota(period: QuotaPeriod.week) => EveryUnit.week,
  PeriodQuota(period: QuotaPeriod.month) => EveryUnit.month,
  Every(:final unit) || AfterCompletion(:final unit) => unit,
  Weekdays() => EveryUnit.day,
  MonthDays(:final days) when days.length == 1 => EveryUnit.month,
  MonthDays() => EveryUnit.day,
  NthWeekday() => EveryUnit.month,
  YearDates(:final dates) when dates.length == 1 => EveryUnit.year,
  _ => null,
};
