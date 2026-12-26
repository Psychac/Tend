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
  /// [snooze] ("In 1 hour").
  Future<void> schedule(
    PlannedNotification n, {
    required String body,
    required String snooze,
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
  });

  final String itemId;
  final LocalDate occurrence;
  final String? slot;

  /// The reminder it came from, for its own snooze (QS54). Null in a
  /// notification scheduled before it was recorded.
  final String? reminderId;

  String encode() => jsonEncode({
    'item': itemId,
    'occurrence': occurrence.toIso(),
    if (slot != null) 'slot': slot,
    if (reminderId != null) 'reminder': reminderId,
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
  );
}

/// [reconcileReminders] for what [controller] holds now: its data, items,
/// settings and clock. Every caller with a controller uses this (QS81).
Future<PlanDiff> replan(TendController controller, ReminderPort port) =>
    reconcileReminders(
      store: controller.store,
      port: port,
      data: controller.data,
      items: controller.items,
      settings: controller.settings,
      now: controller.now,
      zones: controller.zones,
      userId: controller.userId,
    );

/// Makes the OS match the plan (TX40). Plans the notifications for [data] at
/// [now], compares them with what was last scheduled (the store's record,
/// never the OS), and schedules or cancels only the difference. Returns the
/// difference, so callers can see what changed.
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
  UserSettings? settings,
  String userId = TendController.localUser,
}) async {
  // A controller passes what it already holds (QS96); otherwise worked out.
  final s = settings ?? SettingRow.toSettings(userId, data.settings);
  final planned = planReminders(
    items: items ?? data.assembledItems,
    entries: data.entries,
    reminders: data.reminders,
    pauses: data.pauses,
    overrides: data.overrides,
    settings: s,
    now: now,
    zones: zones,
  );
  // What each says, worded once: compared with what was recorded, so a
  // rename or a change of clock or snooze length reschedules it (QS34).
  String body(PlannedNotification p) =>
      reminderLine(p.schedule, clock: p.clock, h24: s.clock24);
  final reminders = {for (final r in data.reminders) r.id: r};
  String snooze(PlannedNotification p) =>
      snoozeLabel(snoozeMinutesFor(reminders[p.reminderId], s));
  String content(PlannedNotification p) =>
      '${p.title}\n${body(p)}\n${snooze(p)}';
  final diff = diffPlan(planned, await store.scheduled(), contentOf: content);

  var allowed = true;
  if (diff.toSchedule.isNotEmpty) allowed = await port.ensurePermission();
  // Without permission nothing is scheduled and nothing is recorded, so the
  // next run tries again once the person has allowed it.
  final toSchedule = allowed ? diff.toSchedule : const <PlannedNotification>[];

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

/// Keeps the OS in step with the controller (TX42): plans again whenever the
/// data changes, once things have been quiet for a moment, and one run at a
/// time. A failure is dropped, never thrown: reminders must not take the app
/// down, and the next change plans again from scratch.
class ReminderSync {
  ReminderSync({
    required this.controller,
    required this.port,
    this.quiet = const Duration(milliseconds: 400),
  });

  final TendController controller;
  final ReminderPort port;
  final Duration quiet;

  TendBackup? _seen;
  Timer? _timer;
  Future<void> _running = Future.value();

  /// Plans now, and again after every change.
  void start() {
    controller.addListener(_changed);
    unawaited(run());
  }

  void stop() {
    controller.removeListener(_changed);
    _timer?.cancel();
  }

  void _changed() {
    // Listeners also fire for the clock and for screens; only data matters.
    if (identical(controller.data, _seen)) return;
    _timer?.cancel();
    _timer = Timer(quiet, () => unawaited(run()));
  }

  /// Plans and reconciles once, after any run already under way.
  Future<void> run() => _running = _running.then((_) async {
    if (!controller.canWrite) return;
    _seen = controller.data;
    try {
      await replan(controller, port);
    } catch (_) {
      // Planned again at the next change or the next time the app opens.
    }
  });
}
