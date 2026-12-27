import 'core.dart';
import 'crc32.dart';
import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'lifecycle.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'period.dart';
import 'reminder.dart';
import 'schedule.dart';
import 'settings.dart';
import 'slots.dart';
import 'time.dart';

// The reminder planner (10.1, tech spec TX39 to TX43). Pure: it says which
// notifications should exist; an adapter reconciles that with the OS. The OS
// is never the source of truth (TX40).

/// A notification the planner wants scheduled.
class PlannedNotification {
  const PlannedNotification({
    required this.key,
    required this.id,
    required this.itemId,
    required this.reminderId,
    required this.occurrenceKey,
    this.slot,
    required this.scheduledFor,
    required this.title,
    required this.schedule,
    this.clock,
  });

  /// Stable: the same reminder for the same occurrence and slot always has the
  /// same key (TX39).
  final String key;

  /// A deterministic positive 31-bit id derived from [key], for the OS.
  final int id;
  final String itemId;
  final String reminderId;

  /// The occurrence this is for (`Occurrence.key`).
  final LocalDate occurrenceKey;
  final String? slot;

  /// When it fires, as a UTC instant.
  final DateTime scheduledFor;
  final String title;

  /// The schedule the reminder is for; the app words the line under the
  /// name from it and [clock] (UX spec 4).
  final Schedule schedule;

  /// The item's time ("08:00"), or null for a warning the day before.
  final String? clock;

  @override
  String toString() => 'Planned($key @ ${formatInstant(scheduledFor)})';
}

/// The key of a notification (TX39): item, occurrence, slot, reminder and,
/// for a repeat, which repeat.
String notificationKey(
  String itemId,
  LocalDate occurrenceKey, {
  String? slot,
  required String reminderId,
  int repeat = 0,
}) => '$itemId|${occurrenceKey.toIso()}|${slot ?? '-'}|$reminderId|$repeat';

/// The OS id for a notification key.
int notificationIdFor(String key) => crc32(key) & 0x7FFFFFFF;

/// A notification the OS currently has scheduled, as remembered in the
/// `scheduled_notifications` table (TX40).
class ScheduledNotification {
  const ScheduledNotification({
    required this.key,
    required this.id,
    required this.reminderId,
    required this.itemId,
    required this.occurrenceKey,
    required this.scheduledFor,
    this.content,
  });

  final String key;
  final int id;
  final String reminderId;
  final String itemId;
  final LocalDate occurrenceKey;
  final DateTime scheduledFor;

  /// What the notification said, as the app worded it (title, line and
  /// buttons), so a rename or a wording setting reschedules it (QS34).
  /// Null for a row recorded before this was kept: rescheduled once.
  final String? content;

  /// The row for `scheduled_notifications`. The row id is the key.
  Map<String, Object?> toRow() => {
    'id': key,
    'notification_key': key,
    'notification_id': id,
    'reminder_id': reminderId,
    'item_id': itemId,
    'occurrence_key': occurrenceKey.toIso(),
    'scheduled_for': formatInstant(scheduledFor),
    'content': content,
  };

  factory ScheduledNotification.fromRow(Map<String, Object?> row) =>
      ScheduledNotification(
        key: field<String>(row, 'notification_key'),
        id: field<int>(row, 'notification_id'),
        reminderId: field<String>(row, 'reminder_id'),
        itemId: field<String>(row, 'item_id'),
        occurrenceKey: LocalDate.parse(field<String>(row, 'occurrence_key')),
        scheduledFor: parseInstant(field<String>(row, 'scheduled_for')),
        content: row['content'] as String?,
      );

  /// The record of [p] once scheduled saying [content] (see [diffPlan]).
  static ScheduledNotification of(PlannedNotification p, {String? content}) =>
      ScheduledNotification(
        key: p.key,
        id: p.id,
        reminderId: p.reminderId,
        itemId: p.itemId,
        occurrenceKey: p.occurrenceKey,
        scheduledFor: p.scheduledFor,
        content: content,
      );
}

/// What to do to the OS to match the plan (TX40).
class PlanDiff {
  const PlanDiff({
    required this.toSchedule,
    required this.toCancel,
    required this.unchanged,
  });

  /// New or changed (a time that moved, or what it says): schedule these, replacing any with
  /// the same id.
  final List<PlannedNotification> toSchedule;

  /// Scheduled but no longer wanted.
  final List<ScheduledNotification> toCancel;

  /// Already scheduled correctly.
  final int unchanged;
}

/// Compares the plan with what the OS has, so only what changed is touched.
/// A notification is unchanged when its time matches and, given
/// [contentOf] (the app's wording of it), so does what it says (QS34).
PlanDiff diffPlan(
  List<PlannedNotification> planned,
  List<ScheduledNotification> scheduled, {
  String Function(PlannedNotification)? contentOf,
}) {
  final have = {for (final s in scheduled) s.key: s};
  final want = {for (final p in planned) p.key};
  final toSchedule = <PlannedNotification>[];
  var unchanged = 0;
  for (final p in planned) {
    final s = have[p.key];
    if (s != null &&
        s.scheduledFor == p.scheduledFor &&
        (contentOf == null || s.content == contentOf(p))) {
      unchanged++;
    } else {
      toSchedule.add(p);
    }
  }
  return PlanDiff(
    toSchedule: toSchedule,
    toCancel: [
      for (final s in scheduled)
        if (!want.contains(s.key)) s,
    ],
    unchanged: unchanged,
  );
}

/// The instant a local wall-clock time "HH:mm" on [date] is, in [zone]
/// (TX38): [instantOfWallClock].
DateTime localToInstant(
  LocalDate date,
  String time,
  String zone,
  ZoneResolver zones,
) => instantOfWallClock(
  date,
  minutesOfClock(time) ~/ 60,
  minutesOfClock(time) % 60,
  zone,
  zones,
);

/// When, relative to the item's time, a reminder comes (the add screen's
/// "When" choice, UX spec 3.3).
enum ReminderLead {
  atTheTime(0),
  quarterBefore(-15),
  hourBefore(-60),
  dayBefore(0, onDayBefore: true);

  const ReminderLead(this.offsetMinutes, {this.onDayBefore = false});

  /// Minutes from the item's time, on its day. Not used by [dayBefore].
  final int offsetMinutes;

  /// Comes the day before, at the item's time (a `DayBefore` rule), rather
  /// than [offsetMinutes] from it (QS54).
  final bool onDayBefore;
}

/// What the person chose for an item's reminders: whether to be reminded,
/// when, and what happens if they do not do it. The rules themselves are
/// made by [remindersFor].
class ReminderChoice {
  const ReminderChoice({
    this.on = true,
    this.lead = ReminderLead.atTheTime,
    this.repeat,
  });

  /// Off: no reminders; the item still shows on Today.
  static const off = ReminderChoice(on: false);

  final bool on;
  final ReminderLead lead;

  /// Again after a while if it is still not done; null for just once.
  final ReminderRepeat? repeat;

  /// The usual choice for a new item: on at its time when it has one, off
  /// when it is anytime (nothing to remind at but the default time).
  static ReminderChoice defaultFor(Schedule schedule) =>
      schedule.slots.isEmpty ? off : const ReminderChoice();

  /// Read back from an item's reminders, the way [remindersFor] made them.
  /// Rules it would not make (v2 kinds) are left out of the reading.
  static ReminderChoice of(Iterable<Reminder> reminders) {
    final made = [
      for (final r in reminders)
        if (isChosenReminder(r.rule)) r,
    ];
    if (made.isEmpty) return off;
    final first = made.first;
    final offset = switch (first.rule) {
      AtSlot(:final offsetMinutes) => offsetMinutes,
      RelativeToDue(:final offsetMinutes) => offsetMinutes,
      _ => 0,
    };
    final lead = first.rule is DayBefore
        ? ReminderLead.dayBefore
        : ReminderLead.values.firstWhere(
            (l) => !l.onDayBefore && l.offsetMinutes == offset,
            orElse: () => ReminderLead.atTheTime,
          );
    return ReminderChoice(lead: lead, repeat: first.repeat);
  }

  ReminderChoice copyWith({
    bool? on,
    ReminderLead? lead,
    ReminderRepeat? Function()? repeat,
  }) => ReminderChoice(
    on: on ?? this.on,
    lead: lead ?? this.lead,
    repeat: repeat == null ? this.repeat : repeat(),
  );

  @override
  bool operator ==(Object other) =>
      other is ReminderChoice &&
      other.on == on &&
      other.lead == lead &&
      other.repeat == repeat;

  @override
  int get hashCode => Object.hash(on, lead, repeat);
}

/// How long a Snooze on [reminder]'s notification hides it (RM3): the
/// reminder's own snooze when it has one, otherwise the setting (QS54).
int snoozeMinutesFor(Reminder? reminder, UserSettings settings) =>
    reminder?.snooze?.minutes ?? settings.snoozeMinutes;

/// Whether [rule] is one [remindersFor] makes, so an edit replaces it.
bool isChosenReminder(ReminderRule rule) =>
    rule is AtSlot || rule is RelativeToDue || rule is DayBefore;

/// The reminders for an item from the person's [choice] (6.4, 10.1). With
/// times of day, one per slot, at the slot or [ReminderLead]'s minutes
/// before it. Anytime, one at the default time in Settings (it follows the
/// setting if that changes). The day before is at the item's first time, or
/// at the default reminder time, both looked up when planning.
List<Reminder> remindersFor(
  Item item,
  ItemVersion version,
  ReminderChoice choice, {
  required IdGenerator newId,
  required DateTime now,
}) {
  if (!choice.on) return const [];
  final slots = version.schedule.slots;
  Reminder make(ReminderRule rule) => Reminder(
    id: newId(),
    itemId: item.id,
    rule: rule,
    repeat: choice.repeat,
    updatedAt: now,
  );
  // No time: planning follows the item's first time or the default (QS92).
  if (choice.lead.onDayBefore) return [make(const DayBefore())];
  final offset = choice.lead.offsetMinutes;
  if (slots.isEmpty) return [make(RelativeToDue(offset))];
  return [for (final s in slots) make(AtSlot(s, offsetMinutes: offset))];
}

/// Plans the notifications to schedule (TX39 to TX43).
///
/// Per item it plans every occurrence within [horizon] (TX41), each with
/// every reminder of the item for that occurrence and their repeats, so
/// reminders keep coming for days even if nothing tops the plan up (a phone
/// that will not run background work). [maxPerItem] keeps only an item's
/// nearest few occurrences. Then it keeps the nearest [maxCount] overall.
/// Re-run it after any change to definitions, entries, pauses, overrides or
/// settings, after a reboot, and after a zone or time change (TX42).
///
/// - A reminder with `onlyIfUnmet` is suppressed when the occurrence is
///   completed or skipped (RM2, TX43). A pause or archive silences it
///   whatever the setting.
/// - A `snooze` entry holds the reminder until its time (RM3).
/// - An ignored or dismissed notification has no effect on results (RM4):
///   nothing here reads delivery state.
/// - `onTrigger` and `whenUntilDue` reminders belong to v2 and plan nothing.
/// - Times are wall-clock in the item's zone, so they follow DST (TX38).
/// - A multi-day period (a weekly quota, a chore) is reminded on its due day.
///   Once overdue and still unmet, the reminder repeats each day at its time.
///   Only an open, unmet period is carried forward like that; a completed or
///   skipped one (kept by `onlyIfUnmet: false`) is reminded only at its own
///   time, and a `dayBefore` reminder whose day has passed is dropped.
List<PlannedNotification> planReminders({
  required Iterable<Item> items,
  required Iterable<Entry> entries,
  required Iterable<Reminder> reminders,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
  required DateTime now,
  Duration horizon = const Duration(days: 7),
  int maxCount = 48,
  int? maxPerItem,
  required ZoneResolver zones,
}) {
  final s = settings ?? UserSettings();
  // Off in Settings: nothing is scheduled, and the next plan cancels what was.
  if (!s.reminders) return const [];
  final byItem = entriesByItem(entries);
  final remindersByItem = <String, List<Reminder>>{};
  for (final r in reminders) {
    remindersByItem.putIfAbsent(r.itemId, () => []).add(r);
  }
  final limit = now.add(horizon);
  final out = <PlannedNotification>[];

  for (final item in items) {
    final mine = remindersByItem[item.id];
    if (mine == null || item.versions.isEmpty || isArchived(item.events)) {
      continue;
    }
    final itemEntries = byItem[item.id] ?? const <Entry>[];
    final firstStart = item.firstStart;
    final log = EntryLog(itemEntries);
    final periods = evaluateItem(
      item: item,
      entries: itemEntries,
      today: occurredOnFor(now, item.timezone, zones, s),
      from: firstStart,
      to: localDateInZone(limit, item.timezone, zones).addDays(1),
      settings: s,
      pauses: pauses.toList(),
      overrides: overrides.toList(),
      log: log,
    );
    final plan = _ItemPlan(
      item,
      log: log,
      settings: s,
      zones: zones,
      now: now,
      limit: limit,
    );

    final byReminder = {for (final r in mine) r: plan.candidates(r, periods)};
    // Someone else may have changed a shared item's times: the person's
    // reminder follows to the new ones (RM5).
    for (final (r, slot) in _movedSlots(item, mine)) {
      byReminder[r] = [
        for (final c in plan.candidates(r, periods))
          if (c.occurrence.slots.contains(slot)) c,
      ];
    }
    final kept = _nearestOccurrences(byReminder.values, maxPerItem);
    if (kept.isEmpty) continue;
    for (final MapEntry(key: r, value: candidates) in byReminder.entries) {
      for (final next in _earliestPerOccurrence(candidates, kept)) {
        out.addAll(plan.notifications(r, next));
      }
    }
  }

  out.sort((a, b) {
    final c = a.scheduledFor.compareTo(b.scheduledFor);
    return c != 0 ? c : a.key.compareTo(b.key);
  });
  return out.length > maxCount ? out.sublist(0, maxCount) : out;
}

/// On a shared item, a stand-in for each time of day its versions have and
/// the person's [mine] do not name, with that time (RM5). Reminders name
/// their times (`atSlot`) and belong to one person, so when another member
/// moves the item, nobody rewrites them; without this they would go quiet.
/// A stand-in keeps its reminder's id, lead and repeat. None when the person
/// has no reminder at a time of day, so off stays off.
List<(Reminder, String)> _movedSlots(Item item, List<Reminder> mine) {
  if (item.mode != ItemMode.shared) return const [];
  final named = <String>{};
  Reminder? from;
  for (final r in mine) {
    if (r.rule case AtSlot(:final slot)) {
      named.add(slot);
      from ??= r;
    }
  }
  if (from == null) return const [];
  final offset = (from.rule as AtSlot).offsetMinutes;
  return [
    for (final slot in {for (final v in item.versions) ...v.schedule.slots})
      if (!named.contains(slot))
        (
          Reminder(
            id: from.id,
            itemId: from.itemId,
            rule: AtSlot(slot, offsetMinutes: offset),
            repeat: from.repeat,
            onlyIfUnmet: from.onlyIfUnmet,
            snooze: from.snooze,
            updatedAt: from.updatedAt,
          ),
          slot,
        ),
  ];
}

/// What planning one item's reminders needs, worked out once per item.
class _ItemPlan {
  _ItemPlan(
    this.item, {
    required this.log,
    required this.settings,
    required this.zones,
    required this.now,
    required this.limit,
  }) : localToday = localDateInZone(now, item.timezone, zones),
       versionsById = {for (final v in item.versions) v.id: v},
       snoozes = [
         for (final e in log.effective)
           if (e.op == EntryOp.snooze && e.occurredAt != null) e,
       ];

  final Item item;
  final EntryLog log;
  final UserSettings settings;
  final ZoneResolver zones;
  final DateTime now;

  /// The end of the planning horizon.
  final DateTime limit;
  final LocalDate localToday;
  final Map<String, ItemVersion> versionsById;

  /// The item's snooze entries with a time, in fold order (RM3).
  final List<Entry> snoozes;

  /// When [r] would fire for each of [periods] still worth reminding of,
  /// within the horizon and after any snooze (RM2, RM3, TX43).
  List<_Candidate> candidates(Reminder r, List<EvaluatedPeriod> periods) {
    final candidates = <_Candidate>[];
    for (final p in periods) {
      final o = p.occurrence;
      final res = p.result;
      if (res.isSilenced) continue;
      if (r.onlyIfUnmet &&
          (res.state == PeriodState.completed ||
              res.state == PeriodState.skipped)) {
        continue;
      }
      // Periods already closed without being met are history, not due.
      if (res.state == PeriodState.failed ||
          res.state == PeriodState.partial ||
          res.state == PeriodState.unconfirmed) {
        continue;
      }
      final v = versionsById[o.versionId]!;
      final when = _timeFor(
        r.rule,
        o,
        v,
        settings,
        item.timezone,
        zones,
        now,
        localToday,
        limit,
        catchUp: res.state == PeriodState.open,
      );
      if (when == null) continue;
      var at = when.instant;
      final snoozed = _snoozedUntil(snoozes, o);
      if (snoozed != null && snoozed.isAfter(at)) at = snoozed;
      if (!at.isAfter(now) || at.isAfter(limit)) continue;
      candidates.add(_Candidate(o, when.slot, at, when.clock));
    }
    return candidates;
  }

  /// The notifications of [r] for [next]: the first, then each repeat that
  /// still falls within the horizon.
  List<PlannedNotification> notifications(Reminder r, _Candidate next) {
    final out = <PlannedNotification>[];
    final repeats = r.repeat;
    final count = repeats == null ? 1 : 1 + repeats.times;
    for (var k = 0; k < count; k++) {
      final at = k == 0
          ? next.at
          : next.at.add(Duration(minutes: repeats!.everyMinutes * k));
      if (at.isAfter(limit)) break;
      final key = notificationKey(
        item.id,
        next.occurrence.key,
        slot: next.slot,
        reminderId: r.id,
        repeat: k,
      );
      out.add(
        PlannedNotification(
          key: key,
          id: notificationIdFor(key),
          itemId: item.id,
          reminderId: r.id,
          occurrenceKey: next.occurrence.key,
          slot: next.slot,
          scheduledFor: at,
          title: item.name,
          schedule: versionsById[next.occurrence.versionId]!.schedule,
          clock: next.clock,
        ),
      );
    }
    return out;
  }
}

/// TX41: the item's occurrences, nearest first (by the earliest reminder
/// for each), each with every reminder the item has for it. Keeps the
/// nearest [maxPerItem], or all of them when it is null.
Set<LocalDate> _nearestOccurrences(
  Iterable<List<_Candidate>> byReminder,
  int? maxPerItem,
) {
  final firstAt = <LocalDate, DateTime>{};
  for (final cs in byReminder) {
    for (final c in cs) {
      final seen = firstAt[c.occurrence.key];
      if (seen == null || c.at.isBefore(seen)) {
        firstAt[c.occurrence.key] = c.at;
      }
    }
  }
  final keys = firstAt.keys.toList()
    ..sort((a, b) => firstAt[a]!.compareTo(firstAt[b]!));
  return (maxPerItem == null ? keys : keys.take(maxPerItem)).toSet();
}

/// One candidate per [kept] occurrence: the earliest, if a reminder has
/// several.
Iterable<_Candidate> _earliestPerOccurrence(
  List<_Candidate> candidates,
  Set<LocalDate> kept,
) {
  final byOccurrence = <LocalDate, _Candidate>{};
  for (final c in candidates) {
    if (!kept.contains(c.occurrence.key)) continue;
    final had = byOccurrence[c.occurrence.key];
    if (had == null || c.at.isBefore(had.at)) {
      byOccurrence[c.occurrence.key] = c;
    }
  }
  return byOccurrence.values;
}

class _Candidate {
  _Candidate(this.occurrence, this.slot, this.at, this.clock);
  final Occurrence occurrence;
  final String? slot;
  final DateTime at;
  final String? clock;
}

class _When {
  _When(this.instant, this.slot, this.clock);
  final DateTime instant;
  final String? slot;

  /// The item's own time ("HH:mm") this is for, shown on the
  /// notification; null for a day-before warning.
  final String? clock;
}

/// When [rule] fires for [o], or null if the rule does not apply (v2 kinds).
_When? _timeFor(
  ReminderRule rule,
  Occurrence o,
  ItemVersion v,
  UserSettings s,
  String zone,
  ZoneResolver zones,
  DateTime now,
  LocalDate localToday,
  DateTime limit, {
  required bool catchUp,
}) {
  // The day a multi-day period is reminded on: its due day.
  final day = o.dueOn ?? o.periodStart;
  final baseTime = o.slots.isNotEmpty
      ? slotClock(o.slots.first, s)
      : s.defaultReminderTime;

  DateTime at(LocalDate d, String time) => localToInstant(d, time, zone, zones);

  // [offset] is the reminder's lead ("an hour before" is -60). It is part
  // of the instant before the day is chosen, so a catch-up never lands in
  // the past, and is kept on the catch-up day (QS35, TX41).
  _When build(LocalDate d, String time, {String? slot, int offset = 0}) {
    DateTime fire(LocalDate on) => at(on, time).add(Duration(minutes: offset));
    var instant = fire(d);
    // Overdue and still unmet: the next time this reminder comes round.
    if (catchUp && !instant.isAfter(now) && d.isBefore(localToday)) {
      instant = fire(localToday);
      if (!instant.isAfter(now)) instant = fire(localToday.addDays(1));
    }
    return _When(instant, slot, time);
  }

  switch (rule) {
    case AtTime():
      return build(day, rule.time);
    case AtSlot():
      if (!o.slots.contains(rule.slot) && o.slots.isNotEmpty) return null;
      return build(
        day,
        slotClock(rule.slot, s),
        slot: rule.slot,
        offset: rule.offsetMinutes,
      );
    case RelativeToDue():
      return build(day, baseTime, offset: rule.offsetMinutes);
    case DayBefore():
      // A warning for the day before; once that day has passed it has
      // nothing left to warn about, so it is never carried forward.
      return _When(at(day.addDays(-1), rule.time ?? baseTime), null, null);
    case OnTrigger():
    case WhenUntilDue():
      return null;
  }
}

/// The instant a snooze holds the reminder for [o] until, if any (RM3). A
/// snooze entry's `occurredAt` is when the reminder comes back. [snoozes]
/// are the item's snooze entries that have one.
DateTime? _snoozedUntil(List<Entry> snoozes, Occurrence o) {
  DateTime? until;
  for (final e in snoozes) {
    final forThis = e.forPeriod != null
        ? e.forPeriod == o.key
        : o.contains(e.occurredOn);
    if (!forThis) continue;
    if (until == null || e.occurredAt!.isAfter(until)) until = e.occurredAt;
  }
  return until;
}
