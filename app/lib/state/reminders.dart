import 'dart:async';
import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';

import '../data/store.dart';
import '../words/words.dart';
import 'controller.dart';

/// What the app asks of the operating system for reminders. The Android
/// version is in `notifications.dart`; tests use a fake.
abstract class ReminderPort {
  /// Asks for permission to notify, once something needs it (tech spec
  /// section 8: when the first reminder is set, not at launch). Returns
  /// whether reminders may be shown.
  Future<bool> ensurePermission();

  /// Schedules [n], replacing any notification with the same id, with
  /// [body] as the line under the name and its snooze button worded
  /// [snooze] ("In 1 hour"). With no [snooze] it has no buttons, Done
  /// neither: it only says how something stands (RM7).
  Future<void> schedule(
    PlannedNotification n, {
    required String body,
    required String? snooze,
  });

  /// Cancels the notification with [id], if it is still scheduled.
  Future<void> cancel(int id);
}

/// What a tap on Done needs to know, carried in the notification (TX44).
class ReminderPayload {
  const ReminderPayload({
    required this.itemId,
    required this.occurrence,
    this.slot,
    this.reminderId,
    this.lineId,
  });

  final String itemId;
  final LocalDate occurrence;
  final String? slot;

  /// The reminder it came from, for its own snooze (QS54). Null in a
  /// notification scheduled before it was recorded.
  final String? reminderId;

  /// The line of the item's list it named, so Done records what the person
  /// saw (VR7).
  final String? lineId;

  String encode() => jsonEncode({
    'item': itemId,
    'occurrence': occurrence.toIso(),
    if (slot != null) 'slot': slot,
    if (reminderId != null) 'reminder': reminderId,
    if (lineId != null) 'line': lineId,
  });

  /// Null if [text] is not one of ours.
  static ReminderPayload? decode(String? text) {
    if (text == null) return null;
    try {
      final j = jsonDecode(text) as Map<String, Object?>;
      return ReminderPayload(
        itemId: j['item'] as String,
        occurrence: LocalDate.parse(j['occurrence'] as String),
        slot: j['slot'] as String?,
        reminderId: j['reminder'] as String?,
        lineId: j['line'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static ReminderPayload of(PlannedNotification n) => ReminderPayload(
    itemId: n.itemId,
    occurrence: n.occurrenceKey,
    slot: n.slot,
    reminderId: n.reminderId,
    lineId: n.lineId,
  );
}

/// [reconcileReminders] for what [controller] holds now: its data, items,
/// settings and clock. Every caller with a controller uses this (QS81).
Future<PlanDiff> replan(
  TendController controller,
  ReminderPort port, {
  bool afresh = false,
}) => reconcileReminders(
  store: controller.store,
  port: port,
  data: controller.data,
  entries: controller.judgedEntries,
  items: controller.items,
  settings: controller.settings,
  now: controller.now,
  zones: controller.zones,
  userId: controller.userId,
  members: controller.itemMembers,
  afresh: afresh,
);

/// [replan] for as long as the app is open: every reminder set again the
/// first time (Android may have dropped them), then only what changes.
Future<void> Function() replanner(
  TendController controller,
  ReminderPort port,
) {
  var afresh = true;
  return () async {
    await replan(controller, port, afresh: afresh);
    afresh = false;
  };
}

/// Makes the OS match the plan (TX40). Plans the notifications for [data] at
/// [now], compares them with what was last scheduled (the store's record,
/// never the OS), and schedules or cancels only the difference. Returns the
/// difference, so callers can see what changed. [entries], when given, are
/// what results are worked out from (the controller's `judgedEntries`);
/// otherwise the person's own.
///
/// Android can drop what it was given without a word: a force stop does, and
/// a restore to a new phone brings the record without the alarms. So with
/// [afresh] every planned reminder is set again, recorded or not.
///
/// Safe to run again at any time: a notification is replaced by id, and the
/// record is written after the OS has been told, so a run cut short is put
/// right by the next one (TX42).
Future<PlanDiff> reconcileReminders({
  required TendStore store,
  required ReminderPort port,
  required TendBackup data,
  required DateTime now,
  required ZoneResolver zones,
  List<Item>? items,
  List<Entry>? entries,
  UserSettings? settings,
  String userId = TendController.localUser,
  List<ItemMember> members = const [],
  bool afresh = false,
}) async {
  // A controller passes what it already holds (QS96); otherwise worked out.
  final s = settings ?? SettingRow.toSettings(userId, data.settings);
  final plan = planReminders(
    items: items ?? data.assembledItems,
    // Other members' entries on shared items too (SC1), so another member's
    // done suppresses this phone's reminder (RM2).
    entries: entries ?? data.entries,
    reminders: data.reminders,
    pauses: data.pauses,
    overrides: data.overrides,
    settings: s,
    now: now,
    zones: zones,
    // On an item taken in turns, only this person's (SO3).
    members: members,
    me: userId,
  );
  // What each says, worded once: compared with what was recorded, so a
  // rename or a change of clock or snooze length reschedules it (QS34).
  String body(PlannedNotification p) => switch (p.status) {
    final status? => watchedLine(status),
    null => reminderLine(
      p.schedule,
      clock: p.clock,
      h24: s.clock24,
      name: p.name,
      amount: p.amount,
      myTurn: p.myTurn,
    ),
  };
  final reminders = {for (final r in data.reminders) r.id: r};
  String? snooze(PlannedNotification p) => p.status != null
      ? null
      : snoozeLabel(snoozeMinutesFor(reminders[p.reminderId], s));
  String content(PlannedNotification p) =>
      '${p.title}\n${body(p)}\n${snooze(p) ?? ''}'
      // Two lines can share a name; Done must still record the right one.
      '${p.lineId == null ? '' : '\n${p.lineId}'}';
  final diff = diffPlan(plan, await store.scheduled(), contentOf: content);

  var allowed = true;
  if (diff.toSchedule.isNotEmpty) allowed = await port.ensurePermission();
  // Without permission nothing is scheduled and nothing is recorded, so the
  // next run tries again once the person has allowed it. Setting known ones
  // again never asks for it.
  final toSchedule = !allowed
      ? const <PlannedNotification>[]
      : afresh
      ? plan.notifications
      : diff.toSchedule;

  for (final c in diff.toCancel) {
    await port.cancel(c.id);
  }
  for (final p in toSchedule) {
    await port.schedule(p, body: body(p), snooze: snooze(p));
  }
  await store.recordScheduled(
    add: [
      for (final p in toSchedule)
        ScheduledNotification.of(p, content: content(p)),
    ],
    remove: diff.toCancel,
  );
  return diff;
}

/// Records what a tap on a reminder's Done button means (TX44): the item is
/// done for its current occurrence, by the same write the screens use.
/// Returns false if nothing was written (the item is gone, or the write was
/// refused), which is never an error: the reminder was just out of date.
Future<bool> recordDone(
  TendController controller,
  ReminderPayload payload,
) async {
  final item = controller.reads.itemById(payload.itemId);
  if (item == null) return false;
  final entry = await controller.markDone(
    controller.reads.viewFor(item),
    slot: payload.slot,
    occurrence: payload.occurrence, // the one it reminded of (QS32)
    lineId: payload.lineId,
    once: true, // its repeat may have been pressed as well
  );
  return entry != null;
}

/// Records a reminder's snooze (RM3): the occurrence's reminders come back
/// after the reminder's own snooze, or the `snoozeMinutes` setting (QS54).
/// Returns false if nothing was written.
Future<bool> recordSnooze(
  TendController controller,
  ReminderPayload payload,
) async {
  final item = controller.reads.itemById(payload.itemId);
  if (item == null) return false;
  final entry = await controller.snooze(
    controller.reads.viewFor(item),
    minutes: controller.reads.snoozeMinutesOf(payload.reminderId),
    occurrence: payload.occurrence,
  );
  return entry != null;
}
