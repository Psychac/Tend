import 'item_view.dart';
import 'local_date.dart';
import 'period.dart';
import 'week_grid.dart';

/// This week so far (UX spec 3.8), until the weekly review (DV6) replaces
/// it: per day, how many things were due and how many of those got done.
class WeekGlance {
  WeekGlance({
    required this.days,
    required this.due,
    required this.done,
    required this.onTime,
    required this.bestStreak,
  });

  /// The glance at [today] over [views], the week as [grid] places it (T2).
  /// A period counts on its due day; skipped and upcoming ones do not count.
  factory WeekGlance.of(
    Iterable<ItemView> views, {
    required LocalDate today,
    required WeekGrid grid,
  }) {
    final (start, _) = grid.weekOf(today);
    final days = [for (var d = start; !d.isAfter(today); d = d.addDays(1)) d];
    final due = {for (final d in days) d: 0};
    final done = {for (final d in days) d: 0};
    var onTime = 0;
    var best = 0;
    for (final view in views) {
      if (view.streak.best > best) best = view.streak.best;
      for (final p in view.periods) {
        final day = p.occurrence.dueOn;
        if (day == null || !due.containsKey(day)) continue;
        final state = p.result.state;
        if (state == PeriodState.skipped || state == PeriodState.upcoming) {
          continue;
        }
        due[day] = due[day]! + 1;
        if (state == PeriodState.completed) {
          done[day] = done[day]! + 1;
          if (p.result.daysLate == 0) onTime++;
        }
      }
    }
    return WeekGlance(
      days: days,
      due: due,
      done: done,
      onTime: onTime,
      bestStreak: best,
    );
  }

  /// From the week's first day to today.
  final List<LocalDate> days;
  final Map<LocalDate, int> due;
  final Map<LocalDate, int> done;

  /// Done on the day it was due, of everything done.
  final int onTime;
  final int bestStreak;

  int get doneTotal => done.values.fold(0, (a, b) => a + b);

  /// Whether everything due on [d] got done (and something was due).
  bool complete(LocalDate d) => (due[d] ?? 0) > 0 && done[d]! >= due[d]!;
}

/// The share of [view]'s periods judged this month that were completed, as
/// a whole percent; skipped ones count neither way. Null before any is
/// judged.
int? monthPercent(ItemView view) {
  final today = view.today;
  var done = 0;
  var judged = 0;
  for (final p in view.periods) {
    final start = p.occurrence.periodStart;
    if (start.year != today.year || start.month != today.month) continue;
    switch (p.result.state) {
      case PeriodState.completed:
        done++;
        judged++;
      case PeriodState.partial || PeriodState.failed:
        judged++;
      case PeriodState.open ||
          PeriodState.upcoming ||
          PeriodState.skipped ||
          PeriodState.tracked ||
          PeriodState.unconfirmed:
        break;
    }
  }
  return judged == 0 ? null : (done * 100 / judged).round();
}
