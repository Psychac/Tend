import 'core.dart';
import 'crc32.dart';
import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'lifecycle.dart';
import 'limits.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'period.dart';
import 'profile.dart';
import 'reminder.dart';
import 'schedule.dart';
import 'settings.dart';
import 'slots.dart';
import 'social.dart';
import 'status.dart';
import 'time.dart';
import 'track.dart';
import 'turns.dart';
import 'upcoming.dart';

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
    this.name,
    this.lineId,
    this.amount,
    this.status,
    this.myTurn = false,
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

  /// What this occurrence is called, when it has a name of its own (VR2).
  final String? name;

  /// The line of the item's list it is for (VR5), so Done records the one
  /// the person saw.
  final String? lineId;

  /// How much it asks for and in what, when that differs by weekday (G3).
  final (num, Measurement)? amount;

  /// How a limit or something to stop stands when it fires, which is all its
  /// reminder says (RM7); null for something to do. With one there is
  /// nothing to be done, so no Done and no snooze.
  final ItemStatus? status;

  /// The item is taken in turns, and this one is the person's (SO3): the
  /// others get none.
  final bool myTurn;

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

/// The plan (TX39 to TX43): what to schedule, and which reminders that have
/// already gone off should be left on the phone.
class ReminderPlan {
  const ReminderPlan({
    this.notifications = const [],
    this.standing = const {},
    required this.now,
  });

  /// What should be scheduled, earliest first, all after [now].
  final List<PlannedNotification> notifications;

  /// Keys of reminders whose time has come for something still open (RM6).
  final Set<String> standing;
  final DateTime now;

  /// Whether [s] has appeared and what it is for is still open, so it stays
  /// until that is done, skipped, paused or over (RM6).
  bool keeps(ScheduledNotification s) =>
      !s.scheduledFor.isAfter(now) && standing.contains(s.key);
}

/// Compares the plan with what the OS has, so only what changed is touched.
/// A notification is unchanged when its time matches and, given
/// [contentOf] (the app's wording of it), so does what it says (QS34). One
/// that has appeared and still stands is left alone (RM6).
PlanDiff diffPlan(
  ReminderPlan plan,
  List<ScheduledNotification> scheduled, {
  String Function(PlannedNotification)? contentOf,
}) {
  final planned = plan.notifications;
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
        if (!want.contains(s.key) && !plan.keeps(s)) s,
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
    this.minutesBefore,
    this.repeat,
    this.time,
  });

  /// Off: no reminders; the item still shows on Today.
  static const off = ReminderChoice(on: false);

  final bool on;
  final ReminderLead lead;

  /// A lead of the person's own, "45 min before" or "2 days before", in
  /// place of [lead]; null when it is one of those.
  final int? minutesBefore;

  /// Again after a while if it is still not done; null for just once.
  final ReminderRepeat? repeat;

  /// Once a day at this time ("21:00"), for a limit or something to stop
  /// (RM7), which has no times of its own; null for the default time.
  final String? time;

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
    return ReminderChoice(
      lead: lead,
      minutesBefore:
          offset < 0 &&
              !ReminderLead.values.any((l) => l.offsetMinutes == offset)
          ? -offset
          : null,
      repeat: first.repeat,
      time: switch (first.rule) {
        AtTime(:final time) => time,
        _ => null,
      },
    );
  }

  ReminderChoice copyWith({
    bool? on,
    ReminderLead? lead,
    int? Function()? minutesBefore,
    ReminderRepeat? Function()? repeat,
    String? time,
  }) => ReminderChoice(
    on: on ?? this.on,
    lead: lead ?? this.lead,
    // Picking one of the leads lets go of an own one.
    minutesBefore: minutesBefore != null
        ? minutesBefore()
        : lead == null
        ? this.minutesBefore
        : null,
    repeat: repeat == null ? this.repeat : repeat(),
    time: time ?? this.time,
  );

  @override
  bool operator ==(Object other) =>
      other is ReminderChoice &&
      other.on == on &&
      other.lead == lead &&
      other.minutesBefore == minutesBefore &&
      other.repeat == repeat &&
      other.time == time;

  @override
  int get hashCode => Object.hash(on, lead, minutesBefore, repeat, time);
}

/// How long a Snooze on [reminder]'s notification hides it (RM3): the
/// reminder's own snooze when it has one, otherwise the setting (QS54).
int snoozeMinutesFor(Reminder? reminder, UserSettings settings) =>
    reminder?.snooze?.minutes ?? settings.snoozeMinutes;

/// Whether [rule] is one [remindersFor] makes, so an edit replaces it.
bool isChosenReminder(ReminderRule rule) =>
    rule is AtSlot ||
    rule is RelativeToDue ||
    rule is DayBefore ||
    rule is AtTime;

/// The reminders for an item from the person's [choice] (6.4, 10.1). With
/// times of day, one per slot, at the slot or [ReminderLead]'s minutes
/// before it. Anytime, one at the default time in Settings (it follows the
/// setting if that changes). The day before is at the item's first time, or
/// at the default reminder time, both looked up when planning. A
/// [ReminderChoice.time] is that time and nothing else.
///
/// One of [had], the item's reminders before an edit, that says the same is
/// kept as it is: a new one would take what is showing off the phone, and
/// today's repeats with it (RM6).
List<Reminder> remindersFor(
  Item item,
  ItemVersion version,
  ReminderChoice choice, {
  required IdGenerator newId,
  required DateTime now,
  Iterable<Reminder> had = const [],
}) {
  if (!choice.on) return const [];
  final slots = version.schedule.slots;
  Reminder make(ReminderRule rule) =>
      had
          .where((r) => r.rule == rule && r.repeat == choice.repeat)
          .firstOrNull ??
      Reminder(
        id: newId(),
        itemId: item.id,
        rule: rule,
        repeat: choice.repeat,
        updatedAt: now,
      );
  if (choice.time case final time?) return [make(AtTime(time))];
  // No time: planning follows the item's first time or the default (QS92).
  final own = choice.minutesBefore;
  if (own == null && choice.lead.onDayBefore) return [make(const DayBefore())];
  final offset = own == null ? choice.lead.offsetMinutes : -own;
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
/// - Once a reminder has gone off, its repeats still to come stay planned and
///   it is among the plan's [ReminderPlan.standing] while what it is for is
///   open (RM6).
/// - An ignored or dismissed notification has no effect on results (RM4):
///   nothing here reads delivery state.
/// - `onTrigger` and `whenUntilDue` reminders belong to v2 and plan nothing.
/// - Times are wall-clock in the item's zone, so they follow DST (TX38).
/// - A multi-day period (a weekly quota, a chore) is reminded on its due day.
///   Once overdue and still unmet, the reminder repeats each day at its time.
///   Only an open, unmet period is carried forward like that; a completed or
///   skipped one (kept by `onlyIfUnmet: false`) is reminded only at its own
///   time, and a `dayBefore` reminder whose day has passed is dropped.
/// - A limit or something to stop is never due: it has a reminder a day that
///   says how it stands (RM7, [_WatchedPlan]).
/// - Of an item taken in turns, only what is [me]'s turn is reminded of
///   (SO3), by [members]. Days ahead take for granted that each turn is done;
///   a done, wherever it is made, plans again.
ReminderPlan planReminders({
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
  Iterable<ItemMember> members = const [],
  String? me,
}) {
  final s = settings ?? UserSettings();
  // Off in Settings: nothing is scheduled, and the next plan cancels what was.
  if (!s.reminders) return ReminderPlan(now: now);
  final byItem = entriesByItem(entries);
  final remindersByItem = <String, List<Reminder>>{};
  for (final r in reminders) {
    remindersByItem.putIfAbsent(r.itemId, () => []).add(r);
  }
  final limit = now.add(horizon);
  final out = <PlannedNotification>[];
  final standing = <String>{};

  for (final item in items) {
    final mine = remindersByItem[item.id];
    if (mine == null || item.versions.isEmpty || isArchived(item.events)) {
      continue;
    }
    final itemEntries = byItem[item.id] ?? const <Entry>[];
    final firstStart = item.firstStart;
    final log = EntryLog(itemEntries);
    final today = occurredOnFor(now, item.timezone, zones, s);
    final periods = evaluateItem(
      item: item,
      entries: itemEntries,
      today: today,
      from: firstStart,
      to: localDateInZone(limit, item.timezone, zones).addDays(1),
      settings: s,
      pauses: pauses.toList(),
      overrides: overrides.toList(),
      log: log,
    );
    if (isAvoided(item)) {
      final watched = _WatchedPlan(
        item,
        log: log,
        periods: periods,
        paused: [
          for (final p in pauses)
            if (p.appliesTo(item.id)) p,
        ],
        settings: s,
        zones: zones,
        now: now,
        limit: limit,
      );
      for (final r in mine) {
        final (next, stands) = watched.plan(r);
        out.addAll(maxPerItem == null ? next : next.take(maxPerItem));
        standing.addAll(stands);
      }
      continue;
    }
    final turns = turnsIn(
      item,
      log: log,
      periods: periods,
      today: today,
      members: members,
    )?.ahead(periods, today);
    final mineToDo = turns == null
        ? periods
        : [
            for (final p in periods)
              if (turns[p.occurrence.key] == me) p,
          ];
    final plan = _ItemPlan(
      item,
      turns: turns != null,
      log: log,
      settings: s,
      zones: zones,
      now: now,
      limit: limit,
    );

    final byReminder = {for (final r in mine) r: plan.candidates(r, mineToDo)};
    // A time none of the reminders names is reminded at too: a shared item's
    // that someone else changed (RM5), a day's or a line's own (VR10).
    for (final (r, covers) in _standIns(item, mine)) {
      byReminder[r] = [
        for (final c in plan.candidates(r, mineToDo))
          if (covers(c.occurrence)) c,
      ];
    }
    for (final MapEntry(key: r, value: candidates) in byReminder.entries) {
      for (final c in candidates) {
        if (c.stands) standing.addAll(plan.keysOf(r, c));
      }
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
  return ReminderPlan(
    notifications: out.length > maxCount ? out.sublist(0, maxCount) : out,
    standing: standing,
    now: now,
  );
}

/// Stand-ins for the times of day the person's [mine] do not name, each with
/// the occurrences it is for. Reminders name their times (`atSlot`), so
/// without these they would go quiet:
///
/// - on a shared item, when another member moves it or gives it times, since
///   reminders belong to one person and nobody rewrites them (RM5);
/// - on a day or a line with times of its own (VR10).
///
/// Where either is anytime, there is one at the default time instead.
///
/// A stand-in keeps its reminder's id, lead and repeat. None when the person
/// has no reminder at the item's times, so off stays off.
List<(Reminder, bool Function(Occurrence))> _standIns(
  Item item,
  List<Reminder> mine,
) {
  final shared = item.mode == ItemMode.shared;
  final varying = {
    for (final v in item.versions)
      if (v.schedule.variesTimes) v.id,
  };
  if (!shared && varying.isEmpty) return const [];
  final named = <String>{};
  Reminder? atSlot;
  Reminder? relative;
  for (final r in mine) {
    if (r.rule case AtSlot(:final slot)) {
      named.add(slot);
      atSlot ??= r;
    } else if (r.rule is RelativeToDue) {
      relative ??= r;
    }
  }
  final from = atSlot ?? relative;
  if (from == null) return const [];
  final offset = switch (from.rule) {
    AtSlot(:final offsetMinutes) => offsetMinutes,
    RelativeToDue(:final offsetMinutes) => offsetMinutes,
    _ => 0,
  };
  Reminder at(ReminderRule rule) => Reminder(
    id: from.id,
    itemId: from.itemId,
    rule: rule,
    repeat: from.repeat,
    onlyIfUnmet: from.onlyIfUnmet,
    snooze: from.snooze,
    updatedAt: from.updatedAt,
  );
  bool varies(Occurrence o) => shared || varying.contains(o.versionId);
  final slots = {
    for (final v in item.versions) ...[
      ...v.schedule.slots,
      for (final own
          in v.schedule.variations?.times.values ?? const <List<String>>[])
        ...own,
      for (final l in v.schedule.variations?.lines ?? const <VariationLine>[])
        ...?l.slots,
    ],
  };
  return [
    for (final slot in slots)
      if (!named.contains(slot))
        (
          at(AtSlot(slot, offsetMinutes: offset)),
          (o) => o.slots.contains(slot) && varies(o),
        ),
    // Anytime, for a person whose reminders name times.
    if (atSlot != null)
      (at(RelativeToDue(offset)), (o) => o.slots.isEmpty && varies(o)),
  ];
}

/// The reminders of a limit or something to stop (RM7): one a day, saying how
/// it will stand then if nothing more is logged. Logging something plans
/// again, so what is on the phone stays true.
class _WatchedPlan {
  _WatchedPlan(
    this.item, {
    required this.log,
    required this.periods,
    required this.paused,
    required this.settings,
    required this.zones,
    required this.now,
    required this.limit,
  }) : uses = useDaysIn(log);

  final Item item;
  final EntryLog log;
  final List<EvaluatedPeriod> periods;

  /// The pauses that apply to the item.
  final List<Pause> paused;
  final UserSettings settings;
  final ZoneResolver zones;
  final DateTime now;
  final DateTime limit;
  final List<LocalDate> uses;

  LocalDate _dayOf(DateTime at) =>
      occurredOnFor(at, item.timezone, zones, settings);

  /// What [r] still has to say within the horizon, and the keys of the one
  /// that has appeared and is still true (RM6).
  (List<PlannedNotification>, List<String>) plan(Reminder r) {
    final time = switch (r.rule) {
      AtTime(:final time) => time,
      RelativeToDue() => settings.defaultReminderTime,
      _ => null,
    };
    final next = <PlannedNotification>[];
    final stands = <String>[];
    if (time == null) return (next, stands);
    final today = _dayOf(now);
    // From yesterday: its evening is still today when a day starts late.
    var date = localDateInZone(now, item.timezone, zones).addDays(-1);
    for (; ; date = date.addDays(1)) {
      final at = localToInstant(date, time, item.timezone, zones);
      if (at.isAfter(limit)) return (next, stands);
      final day = _dayOf(at);
      final gone = !at.isAfter(now);
      if (gone && (day != today || at.isBefore(r.updatedAt))) continue;
      final said = _standing(day);
      if (said == null) continue;
      final (version, status) = said;
      final key = notificationKey(item.id, day, reminderId: r.id);
      if (gone) {
        // One more since it appeared, and it is no longer true.
        final changed = log.effective.any(
          (e) => isUse(e) && e.recordedAt.isAfter(at),
        );
        if (!changed) stands.add(key);
        continue;
      }
      next.add(
        PlannedNotification(
          key: key,
          id: notificationIdFor(key),
          itemId: item.id,
          reminderId: r.id,
          occurrenceKey: day,
          scheduledFor: at,
          title: item.name,
          schedule: version.schedule,
          clock: time,
          status: status,
        ),
      );
    }
  }

  /// How it stands on [day]. Null when there is nothing to say: no limit
  /// that day, a pause, "none" said already, over the limit, or the day of a
  /// slip. Those last two would only rub it in.
  (ItemVersion, ItemStatus)? _standing(LocalDate day) {
    if (paused.any((p) => p.covers(day))) return null;
    final p = periods.where((p) => p.occurrence.contains(day)).lastOrNull;
    if (p == null || p.result.isSilenced) return null;
    final v = item.versions.firstWhere((v) => v.id == p.occurrence.versionId);
    if (kindOf(v) == HabitKind.stop) {
      final last = uses.where((d) => !d.isAfter(day)).lastOrNull;
      final days = (last ?? item.firstStart).daysUntil(day);
      return days < 1 ? null : (v, StatusSinceSlip(days));
    }
    if (p.result.state == PeriodState.completed) return null;
    final left = leftOf(v, p);
    if (left < 0) return null;
    return (
      v,
      StatusLimit(
        left,
        period: switch (v.schedule.rule) {
          PeriodQuota(:final period) => period,
          _ => null,
        },
        unit: mainTrack(v)!.measurement.unit,
      ),
    );
  }
}

/// What planning one item's reminders needs, worked out once per item.
class _ItemPlan {
  _ItemPlan(
    this.item, {
    required this.turns,
    required this.log,
    required this.settings,
    required this.zones,
    required this.now,
    required this.limit,
  }) : today = occurredOnFor(now, item.timezone, zones, settings),
       versionsById = {for (final v in item.versions) v.id: v},
       snoozes = [
         for (final e in log.effective)
           if (e.op == EntryOp.snooze && e.occurredAt != null) e,
       ];

  final Item item;

  /// Whether it is taken in turns; what is planned is then the person's.
  final bool turns;
  final EntryLog log;
  final UserSettings settings;
  final ZoneResolver zones;
  final DateTime now;

  /// The end of the planning horizon.
  final DateTime limit;

  /// The tracking date of [now] (T1).
  final LocalDate today;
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
      if (r.onlyIfUnmet && _slotDone(r.rule, p, v)) continue;
      final when = _timeFor(
        r.rule,
        o,
        v,
        settings,
        item.timezone,
        zones,
        today,
        catchUp: res.state == PeriodState.open,
        // Its times may not be those the reminders were made for (RM5, VR10).
        timesDiffer: item.mode == ItemMode.shared || v.schedule.variesTimes,
      );
      if (when == null) continue;
      final starts = _held(when.instants, _snoozedUntil(snoozes, o));
      final times = _timesFrom(starts, r);
      final stands =
          res.state == PeriodState.open && !when.instants.first.isAfter(now);
      if (times.isEmpty && !stands) continue;
      candidates.add(
        _Candidate(o, when.slot, times, when.clock, stands: stands),
      );
    }
    return candidates;
  }

  /// Whether [rule] is for a time of day of [p] that is already done, while
  /// others of the same day are still open.
  bool _slotDone(ReminderRule rule, EvaluatedPeriod p, ItemVersion v) {
    if (rule is! AtSlot || p.occurrence.slots.length < 2) return false;
    if (p.result.state != PeriodState.open) return false;
    final open = openSlotsOf(item, profileOf(item, v), p, log);
    return open.isNotEmpty && !open.contains(rule.slot);
  }

  /// [starts] with a snooze [until] (RM3): what would have come by then
  /// comes then instead.
  List<DateTime> _held(List<DateTime> starts, DateTime? until) {
    if (until == null || starts.first.isAfter(until)) return starts;
    return [
      until,
      for (final s in starts)
        if (s.isAfter(until)) s,
    ];
  }

  /// When [r] and each of its repeats next comes, counting from [starts].
  /// Repeats run on from a start already past (RM6), unless the reminder was
  /// only set after it.
  Map<int, DateTime> _timesFrom(List<DateTime> starts, Reminder r) {
    final out = <int, DateTime>{};
    final repeat = r.repeat;
    for (var k = 0; k <= (repeat?.times ?? 0); k++) {
      for (final start in starts) {
        if (!start.isAfter(now) && start.isBefore(r.updatedAt)) continue;
        final at = k == 0
            ? start
            : start.add(Duration(minutes: repeat!.everyMinutes * k));
        if (!at.isAfter(now)) continue;
        if (!at.isAfter(limit)) out[k] = at;
        break;
      }
    }
    return out;
  }

  String _key(Reminder r, _Candidate c, int repeat) => notificationKey(
    item.id,
    c.occurrence.key,
    slot: c.slot,
    reminderId: r.id,
    repeat: repeat,
  );

  /// The keys of [r] for [c] and all its repeats.
  Iterable<String> keysOf(Reminder r, _Candidate c) => [
    for (var k = 0; k <= (r.repeat?.times ?? 0); k++) _key(r, c, k),
  ];

  /// The notifications of [r] for [next]: the first and each repeat that is
  /// still to come within the horizon.
  List<PlannedNotification> notifications(Reminder r, _Candidate next) => [
    for (final MapEntry(key: k, value: at) in next.times.entries)
      if (_key(r, next, k) case final key)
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
          name: next.occurrence.name,
          lineId: next.occurrence.lineId,
          amount: varyingAmountOn(
            next.occurrence,
            versionsById[next.occurrence.versionId]!,
          ),
          myTurn: turns,
        ),
  ];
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
      final at = c.at;
      if (at == null) continue;
      final seen = firstAt[c.occurrence.key];
      if (seen == null || at.isBefore(seen)) {
        firstAt[c.occurrence.key] = at;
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
    final at = c.at;
    if (at == null || !kept.contains(c.occurrence.key)) continue;
    final had = byOccurrence[c.occurrence.key];
    if (had == null || at.isBefore(had.at!)) {
      byOccurrence[c.occurrence.key] = c;
    }
  }
  return byOccurrence.values;
}

class _Candidate {
  _Candidate(
    this.occurrence,
    this.slot,
    this.times,
    this.clock, {
    required this.stands,
  });
  final Occurrence occurrence;
  final String? slot;

  /// When each still comes, by which repeat it is (0 is the first itself).
  final Map<int, DateTime> times;
  final String? clock;

  /// Its time has come and the occurrence is still open (RM6).
  final bool stands;

  /// The next of [times]; null when none is still to come.
  late final DateTime? at = times.isEmpty
      ? null
      : times.values.reduce((a, b) => a.isBefore(b) ? a : b);
}

class _When {
  _When(this.instants, this.slot, this.clock);

  /// When it goes off, earliest first: once, or for something overdue also
  /// yesterday, today and tomorrow, as it comes round each day.
  final List<DateTime> instants;
  final String? slot;

  /// The item's own time ("HH:mm") this is for, shown on the
  /// notification; null for a day-before warning.
  final String? clock;
}

/// When [rule] fires for [o], or null if the rule does not apply (v2 kinds),
/// or if with [timesDiffer] another one is for [o]'s times (see [_standIns]).
_When? _timeFor(
  ReminderRule rule,
  Occurrence o,
  ItemVersion v,
  UserSettings s,
  String zone,
  ZoneResolver zones,
  LocalDate today, {
  required bool catchUp,
  required bool timesDiffer,
}) {
  // The day a multi-day period is reminded on: its due day.
  final day = o.dueOn ?? o.periodStart;
  final baseTime = o.slots.isNotEmpty
      ? slotClock(o.slots.first, s)
      : s.defaultReminderTime;

  // A time before the day starts comes after midnight, at the end of the day
  // [d], so on the next date (T1a).
  DateTime at(LocalDate d, String time) => localToInstant(
    minutesOfClock(time) < s.dayStartHour * 60 ? d.addDays(1) : d,
    time,
    zone,
    zones,
  );

  // [offset] is the reminder's lead ("an hour before" is -60). It is part
  // of the instant before the day is chosen, so a catch-up never lands in
  // the past, and is kept on the catch-up day (QS35, TX41).
  _When build(LocalDate d, String time, {String? slot, int offset = 0}) {
    DateTime fire(LocalDate on) => at(on, time).add(Duration(minutes: offset));
    // A lead of days looks that much further ahead.
    final days = offset < 0 ? -offset ~/ (24 * 60) : 0;
    return _When(
      [
        fire(d),
        // Overdue and still unmet: it comes round again each day. The days
        // before still matter for repeats and snoozes that run on.
        if (catchUp && d.isBefore(today))
          for (var n = -1; n <= 1 + days; n++)
            if (today.addDays(n).isAfter(d)) fire(today.addDays(n)),
      ],
      slot,
      time,
    );
  }

  switch (rule) {
    case AtTime():
      return build(day, rule.time);
    case AtSlot():
      if (!o.slots.contains(rule.slot) && (o.slots.isNotEmpty || timesDiffer)) {
        return null;
      }
      return build(
        day,
        slotClock(rule.slot, s),
        slot: rule.slot,
        offset: rule.offsetMinutes,
      );
    case RelativeToDue():
      // Each of its times has a reminder that names it.
      if (timesDiffer && o.slots.isNotEmpty) return null;
      return build(day, baseTime, offset: rule.offsetMinutes);
    case DayBefore():
      // A warning for the day before; once that day has passed it has
      // nothing left to warn about, so it is never carried forward.
      return _When([at(day.addDays(-1), rule.time ?? baseTime)], null, null);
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
