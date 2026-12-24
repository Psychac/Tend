import 'entry.dart';
import 'local_date.dart';
import 'period.dart';
import 'policy.dart';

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
  var current = 0;
  var best = 0;
  var misses = 0;
  for (final r in results) {
    final kind = switch (r.state) {
      PeriodState.completed => _Step.done,
      PeriodState.failed => _Step.miss,
      PeriodState.partial => switch (policy.partialPolicy) {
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
        current++;
        misses = 0;
        if (current > best) best = current;
      case _Step.miss:
        misses++;
        if (misses > policy.missTolerance) {
          current = 0;
          misses = 0;
        }
    }
  }
  return Streak(current: current, best: best);
}

enum _Step { done, miss, ignore }

/// Days since the latest effective entry with progress on the track (AV1,
/// HB3), or null when there is none. For avoid and as-needed items.
int? daysSinceLast(
  Iterable<Entry> effective,
  LocalDate today, {
  Iterable<EntryOp> ops = const [EntryOp.add, EntryOp.set, EntryOp.complete],
}) {
  LocalDate? last;
  for (final e in effective) {
    if (!ops.contains(e.op)) continue;
    if (e.op != EntryOp.complete && (e.amount ?? 0) <= 0) continue;
    if (last == null || e.occurredOn.isAfter(last)) last = e.occurredOn;
  }
  return last?.daysUntil(today);
}
