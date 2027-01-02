import 'entry.dart';
import 'evaluate.dart';
import 'local_date.dart';
import 'measure.dart';

/// Whether the completed period [p] was done in time (QS63): the last entry
/// that counted toward it happened by its due day, or by the end of its
/// period when that is later (a week's item is in time any day that week).
/// A period with nothing logged toward it (done by a rule) counts as in time.
bool doneOnTime(EvaluatedPeriod p, EntryLog log) {
  final o = p.occurrence;
  final dueOn = o.dueOn ?? o.periodStart;
  final end = o.periodEnd;
  final deadline = end != null && end.isAfter(dueOn) ? end : dueOn;
  final last = lastLoggedOn(p, log);
  return last == null || !last.isAfter(deadline);
}

/// The day of the last entry that counted toward [p], or null.
LocalDate? lastLoggedOn(EvaluatedPeriod p, EntryLog log) {
  LocalDate? last;
  for (final e in entriesForOccurrence(log, p.occurrence)) {
    if (!_counts.contains(e.op)) continue;
    if (last == null || e.occurredOn.isAfter(last)) last = e.occurredOn;
  }
  return last;
}

/// The entry kinds that move a period toward done.
const _counts = {EntryOp.add, EntryOp.set, EntryOp.reading, EntryOp.complete};
