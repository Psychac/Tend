import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'schedule.dart';

/// One gap in a chore's history: the interval the person actually kept,
/// against the one planned (CH6).
class KeptInterval {
  const KeptInterval({
    required this.from,
    required this.to,
    required this.plannedDays,
  });

  /// The day the gap starts: a completion, or a skip, cancel or fail, which
  /// restart the interval (CH4).
  final LocalDate from;

  /// The completion that ends the gap.
  final LocalDate to;

  /// Days from [from] to the planned next due, by the calendar ("every
  /// month" from 31 Jan is 28 days in 2026).
  final int plannedDays;

  /// Days from [from] to [to].
  int get keptDays => from.daysUntil(to);

  /// Days later than planned; negative when done early.
  int get daysOff => keptDays - plannedDays;

  @override
  String toString() =>
      'KeptInterval($from..$to kept $keptDays of $plannedDays)';
}

/// The intervals a chore was actually kept at, oldest first (CH6). Each gap
/// runs from one anchor of the chain (a completion, skip, cancel or fail:
/// [chainDates]) to the next, and is listed only when it ends in a
/// completion: a gap ending in a skip was not kept, it was dropped. The plan
/// is the `AfterCompletion` interval of the version in effect on the day the
/// gap starts; a gap that starts under any other schedule is left out.
/// Analytics only: it never feeds evaluation, streaks or strength.
List<KeptInterval> keptIntervals(Item item, Iterable<Entry> entries) {
  final effective = EntryLog(entries.where((e) => e.itemId == item.id))
      .effective;
  final completions = completionDatesOf(effective).toSet();
  final anchors = chainDates(effective);
  final out = <KeptInterval>[];
  for (var i = 0; i + 1 < anchors.length; i++) {
    final from = anchors[i];
    final to = anchors[i + 1];
    if (!completions.contains(to)) continue;
    final rule = versionInEffect(item.versions, from)?.schedule.rule;
    if (rule is! AfterCompletion) continue;
    final due = switch (rule.unit) {
      EveryUnit.day => from.addDays(rule.n),
      EveryUnit.week => from.addDays(7 * rule.n),
      EveryUnit.month => from.addMonths(rule.n),
      EveryUnit.year => from.addMonths(12 * rule.n),
    };
    out.add(KeptInterval(from: from, to: to, plannedDays: from.daysUntil(due)));
  }
  return out;
}

/// The average of [intervals]' kept days, or null when there are none.
double? averageKeptDays(Iterable<KeptInterval> intervals) {
  if (intervals.isEmpty) return null;
  final total = intervals.fold<int>(0, (s, k) => s + k.keptDays);
  return total / intervals.length;
}
