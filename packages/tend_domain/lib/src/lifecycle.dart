import 'item.dart';
import 'local_date.dart';
import 'period.dart';

// ---------------------------------------------------------------------------
// Lifecycle (4.4)

/// The spans an item was archived for, from its events (L1): from the day an
/// `archive` event applies until the day before the next `restore`.
List<DateSpan> archivedSpans(Iterable<ItemEvent> events) {
  // Events recorded in the same instant keep the order they were given in
  // (the order they were appended), so list position breaks ties.
  final indexed =
      [
        for (final e in events)
          if (e.kind == ItemEventKind.archive ||
              e.kind == ItemEventKind.restore)
            e,
      ].asMap().entries.toList()..sort((a, b) {
        final c = a.value.recordedAt.compareTo(b.value.recordedAt);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
  final spans = <DateSpan>[];
  LocalDate? openFrom;
  for (final entry in indexed) {
    final e = entry.value;
    if (e.kind == ItemEventKind.archive) {
      openFrom ??= e.onDate;
    } else if (openFrom != null) {
      // Archived through the day before the restore. Restoring on the day it
      // was archived leaves no archived day at all.
      final to = e.onDate.addDays(-1);
      if (!to.isBefore(openFrom)) spans.add(DateSpan(openFrom, to));
      openFrom = null;
    }
  }
  if (openFrom != null) spans.add(DateSpan(openFrom));
  return spans;
}

/// Whether the item is archived now: its latest archive or restore event is
/// an archive (4.4). Of two events in the same instant, the one later in
/// [events] (appended later) wins.
bool isArchived(Iterable<ItemEvent> events) {
  ItemEvent? latest;
  for (final e in events) {
    if (e.kind != ItemEventKind.archive && e.kind != ItemEventKind.restore) {
      continue;
    }
    if (latest == null || !e.recordedAt.isBefore(latest.recordedAt)) {
      latest = e;
    }
  }
  return latest?.kind == ItemEventKind.archive;
}
