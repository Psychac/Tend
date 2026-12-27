import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'period.dart';

// ---------------------------------------------------------------------------
// Shared items ("one of us does it", 12.2), Anyone only (SO5)
//
// A shared item is judged on every member's effective entries together
// (SC1): the caller passes them all to `evaluateItem`. A duplicate `complete`
// by two members counts once, because a complete meets the period whatever
// the numbers say (E3). What this file adds is who gets the credit.

/// The entries results are worked out from (SC1): the person's [own], plus
/// [others]' shared entries on the shared items among [items]. Other
/// people's entries on anything else (a Together partner's copy) never count
/// toward this person's items, so they are left out. Returns [own] itself
/// when nothing is added, so a caller comparing identity sees no change.
List<Entry> entriesToJudge(
  Iterable<Item> items,
  List<Entry> own,
  Iterable<Entry> others,
) {
  if (others.isEmpty) return own;
  final shared = {
    for (final i in items)
      if (i.mode == ItemMode.shared) i.id,
  };
  final theirs = [
    for (final e in others)
      if (shared.contains(e.itemId)) e,
  ];
  return theirs.isEmpty ? own : [...own, ...theirs];
}

/// The member credited with a completed period (SY2): the one whose entry,
/// in fold order `(recordedAt, id)` (SY6), first made the period
/// met. Two members completing the same occurrence offline both keep their
/// entries; the earlier one is credited. Null when the period is not
/// completed.
///
/// [entries] are the period's effective entries in fold order (see
/// [entriesForOccurrence]); [judge] evaluates the period on a prefix of them.
String? creditFor(
  List<Entry> entries,
  PeriodResult result,
  PeriodResult Function(List<Entry> prefix) judge,
) {
  if (result.state != PeriodState.completed) return null;
  for (var i = 0; i < entries.length; i++) {
    final op = entries[i].op;
    if (op != EntryOp.add && op != EntryOp.set && op != EntryOp.complete) {
      continue;
    }
    if (judge(entries.sublist(0, i + 1)).state == PeriodState.completed) {
      return entries[i].userId;
    }
  }
  return null;
}

/// Completed periods per member over [periods] (SO6), for "You 2 · Sam 3".
/// The caller picks the window by the periods it passes. Members with none
/// are absent.
Map<String, int> doneCounts(Iterable<EvaluatedPeriod> periods) {
  final counts = <String, int>{};
  for (final p in periods) {
    final who = p.creditedTo;
    if (who != null) counts[who] = (counts[who] ?? 0) + 1;
  }
  return counts;
}

/// Who gets the credit for what [done], an entry on [view]'s item, made done
/// (SY2): the member credited with the period it counts for, or its writer
/// when it belongs to no completed period (an item with no schedule).
String creditOfEntry(ItemView view, Entry done) {
  for (final p in view.periods) {
    final o = p.occurrence;
    final counts = done.forPeriod == null
        ? o.contains(done.occurredOn)
        : o.key == done.forPeriod;
    if (counts && p.creditedTo != null) return p.creditedTo!;
  }
  return done.userId;
}
