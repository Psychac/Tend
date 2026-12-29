import 'entry.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'validate.dart';
import 'write.dart';
import 'write_target.dart';

// Notes on a completion (E12). A note is the `note` of an entry, so it is
// private (PV1), syncs and exports with it, and goes when the entry is undone.

/// The longest note, in characters.
const maxNoteLength = 1000;

/// [userId]'s entry on [day] that a note is read from and written to: the
/// one that has a note, else the last one that counts as done. Null when they
/// did nothing that day; only the person who did it can note it (SY3).
Entry? noteEntryOn(ItemView view, LocalDate day, String userId) {
  Entry? last;
  Entry? noted;
  for (final e in view.log.effective) {
    if (e.userId != userId || e.occurredOn != day || !countsAsDone(e)) continue;
    last = e;
    if (e.note != null) noted = e;
  }
  return noted ?? last;
}

/// [userId]'s notes on [view]'s item, the latest day first.
List<Entry> notesOf(ItemView view, String userId) {
  final byDay = <LocalDate, Entry>{
    for (final e in view.log.effective)
      if (e.userId == userId && e.note != null && countsAsDone(e))
        e.occurredOn: e,
  };
  return byDay.values.toList()
    ..sort((a, b) => b.occurredOn.compareTo(a.occurredOn));
}

/// Writes, changes or (with null or blank [note]) removes the note of an
/// entry (E12): a `void` of the entry and a copy of it with the new note,
/// appended together. Nothing about what was done changes, and the copy keeps
/// the original's `recordedAt`, so credit (SY2), the order entries are folded
/// in (SY6) and other people's "Lately" stay as they were.
WriteResult<List<Entry>> writeNote(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  required String entryId,
  required String? note,
}) {
  final text = note?.trim() ?? '';
  if (text.length > maxNoteLength) {
    return const WriteResult.refused([
      ValidationIssue('E12', 'A note can hold at most $maxNoteLength letters'),
    ]);
  }
  final undone = undoEntry(
    ctx,
    view,
    itemEntries: itemEntries,
    entryId: entryId,
  );
  if (!undone.ok) return WriteResult.refused(undone.issues);
  final old = itemEntries.firstWhere((e) => e.id == entryId);
  return WriteResult.ok([
    undone.require,
    Entry.fromRow({
      ...old.toRow(),
      'id': ctx.newId(),
      'device_id': ctx.deviceId,
      'supersedes': old.id,
      // Two phones noting one entry while offline write one copy, not two
      // that would both count (E8).
      'idempotency_key': 'note:${old.id}',
      'note': text.isEmpty ? null : text,
    }),
  ]);
}
