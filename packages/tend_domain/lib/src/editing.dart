import 'dart:convert';

import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'planning.dart';
import 'policy.dart';
import 'schedule.dart';
import 'track.dart';

// Editing an item (UX spec 3.5): what the Add and Edit screens need to know
// about a definition before it is saved. Pure, so the screens and the
// controller share one answer.

/// A version that is never saved: what [schedule], [tracks] and [policy]
/// would make for item [itemId], used to ask how it would behave (its
/// profile, its default miss, its frozen policy) before anything is written.
ItemVersion draftVersion({
  required String itemId,
  required LocalDate from,
  required Schedule schedule,
  required List<Track> tracks,
  Policy policy = const Policy(),
}) => ItemVersion(
  id: 'draft',
  itemId: itemId,
  effectiveFrom: from,
  tracks: tracks,
  schedule: schedule,
  policy: policy,
  createdAt: DateTime.utc(2000),
  createdBy: 'draft',
);

/// Whether saving [schedule], [tracks] and [policy] on an item of
/// [structure] whose version now is [current] changes what it expects, so a
/// new version is needed (V1, V3). Null [tracks], [policy] or [extra] mean
/// unchanged.
///
/// Tracks are compared as they would be saved, with the current ids (V4),
/// and the policy with its behaviour written in (U6), so an edit that
/// changes nothing never appends a version.
bool definitionChanged(
  ItemVersion current,
  Structure structure, {
  required Schedule schedule,
  List<Track>? tracks,
  Policy? policy,
  Map<String, Object?>? extra,
  required LocalDate today,
}) {
  String json(Object? o) => jsonEncode(o);
  if (json(schedule.toJson()) != json(current.schedule.toJson())) return true;
  if (extra != null && json(extra) != json(current.extra ?? const {})) {
    return true;
  }
  if (tracks != null) {
    final aligned = alignTracks(current.tracks, tracks, () => 'new');
    if (json([for (final t in aligned) t.toJson()]) !=
        json([for (final t in current.tracks) t.toJson()])) {
      return true;
    }
  }
  if (policy != null) {
    final wouldSave = frozenVersion(
      structure,
      draftVersion(
        itemId: current.itemId,
        from: today,
        schedule: schedule,
        tracks: tracks ?? current.tracks,
        policy: policy,
      ),
    ).policy;
    if (json(wouldSave.toJson()) != json(current.policy.toJson())) return true;
  }
  return false;
}

/// The reminder an edited item keeps when the person did not choose one
/// (10.1): the one it had, except that an item with no times and no
/// reminder gets the usual one for [schedule] once it has times. Reminders
/// turned off on a timed item stay off.
ReminderChoice carriedReminder(
  ReminderChoice had, {
  required bool hadTimes,
  required Schedule schedule,
}) => had.on || hadTimes ? had : ReminderChoice.defaultFor(schedule);

/// Why an entry cannot be logged for a past day (UX spec 3.6).
enum NotLoggable {
  /// The day is after today.
  future,

  /// The day is before the item's first version.
  beforeStart,

  /// No period of the item contains the day.
  notDue,

  /// Something else refused it.
  other,
}

/// Why [view]'s item cannot be logged on [date], seen on [today].
NotLoggable notLoggableReason(ItemView view, LocalDate date, LocalDate today) {
  if (date.isAfter(today)) return NotLoggable.future;
  final start = view.item.firstStart;
  if (date.isBefore(start)) return NotLoggable.beforeStart;
  if (!view.periods.any((p) => p.occurrence.contains(date))) {
    return NotLoggable.notDue;
  }
  return NotLoggable.other;
}
