import 'appearance.dart';
import 'core.dart';
import 'entry.dart';
import 'evaluate.dart';
import 'icons.dart';
import 'item.dart';
import 'limits.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'policy.dart';
import 'presets.dart';
import 'schedule.dart';
import 'settings.dart';
import 'time.dart';
import 'track.dart';
import 'validate.dart';
import 'week_grid.dart';
import 'write_target.dart';

// Writes are pure (tech spec 3.2): `intent + context -> rows to append`.
// Repositories only persist what these return, and refuse anything that comes
// back with issues (TX17).

/// Who is writing, on which device and when.
class WriteContext {
  WriteContext({
    required this.userId,
    required this.deviceId,
    required this.deviceZone,
    required this.clock,
    required this.zones,
    required this.newId,
    UserSettings? settings,
  }) : settings = settings ?? UserSettings();

  final String userId;
  final String deviceId;

  /// The zone of this device, recorded on each entry for display (T5).
  final String deviceZone;
  final Clock clock;
  final ZoneResolver zones;
  final IdGenerator newId;
  final UserSettings settings;

  /// Now, to the millisecond: storage keeps instants to the millisecond
  /// (TX14), so rows built in memory must order the same as rows read back.
  DateTime get now => DateTime.fromMillisecondsSinceEpoch(
    clock.now().millisecondsSinceEpoch,
    isUtc: true,
  );

  /// The tracking date of now for an item in [zone] (T1).
  LocalDate todayFor(String zone) => occurredOnFor(now, zone, zones, settings);
}

/// The outcome of a write: the value to persist, or the reasons it was
/// refused.
class WriteResult<T> {
  const WriteResult.ok(T this.value) : issues = const [];
  const WriteResult.refused(this.issues) : value = null;

  final T? value;
  final List<ValidationIssue> issues;
  bool get ok => issues.isEmpty;

  /// The value, or throws [StateError] naming the issues. For callers that
  /// have already checked [ok].
  T get require {
    if (!ok) throw StateError(issues.join('; '));
    return value as T;
  }
}

/// A key for a Done pressed on a notification (TX32): derived from what the
/// notification is for, so a double tap or a retry writes one entry (E8).
String notificationDoneKey(
  String itemId,
  LocalDate occurrenceKey, {
  String? slot,
}) => 'notif:$itemId:${occurrenceKey.toIso()}:${slot ?? '-'}';

/// A key for a Done pressed in the app, which is fresh per tap unless the
/// caller supplies one to make a retry safe.
String _keyOrNew(WriteContext ctx, String? key) => key ?? ctx.newId();

EntryVisibility _visibilityFor(Item item, Track? track) {
  if (item.mode == ItemMode.justMe) return EntryVisibility.private;
  // PV1: rating amounts are private unless explicitly shared.
  if (track?.measurement.type == MeasureType.rating) {
    return EntryVisibility.private;
  }
  return EntryVisibility.shared;
}

Entry _buildEntry(
  WriteContext ctx,
  WriteTarget view,
  Occurrence occurrence,
  EntryOp op, {
  num? amount,
  String? slot,
  LocalDate? onDate,
  String? trackId,
  EntrySource source = EntrySource.manual,
  String? idempotencyKey,
  String? note,
  String? performedBy,
  int? durationSeconds,
  num? cost,
  EntryLevel? level,
  String? voids,
  String? supersedes,
  DateTime? at,
  bool nameOccurrence = false,
  String? lineId,
}) {
  final item = view.item;
  final occurredOn = onDate ?? ctx.todayFor(item.timezone);
  // FP2: logging against a period the date is outside of (early or late)
  // names that period.
  final forPeriod = !nameOccurrence && occurrence.contains(occurredOn)
      ? null
      : occurrence.key;
  final track = trackId == null
      ? mainTrack(view.version)
      : view.version.tracks.where((t) => t.id == trackId).firstOrNull;
  return Entry(
    id: ctx.newId(),
    userId: ctx.userId,
    deviceId: ctx.deviceId,
    itemId: item.id,
    trackId: trackId,
    op: op,
    amount: amount,
    slot: slot,
    // VR7: what was done is recorded, so later changes never re-label it.
    lineId: op == EntryOp.void_ || op == EntryOp.snooze
        ? null
        : lineId ?? occurrence.lineId,
    forPeriod: forPeriod,
    level: level,
    visibility: _visibilityFor(item, track),
    occurredOn: occurredOn,
    occurredAt: at ?? (onDate == null ? ctx.now : null),
    recordedAt: ctx.now,
    tz: ctx.deviceZone,
    source: source,
    voids: voids,
    supersedes: supersedes,
    idempotencyKey: _keyOrNew(ctx, idempotencyKey),
    note: note,
    performedBy: performedBy,
    durationSeconds: durationSeconds,
    cost: cost,
  );
}

WriteResult<Entry> _validated(
  WriteContext ctx,
  WriteTarget view,
  Entry entry,
  Iterable<Entry> itemEntries,
) {
  final issues = validateEntry(
    entry,
    version: view.version,
    log: EntryLog(itemEntries),
    now: ctx.now,
    today: ctx.todayFor(view.item.timezone),
    settings: ctx.settings,
    archived: view.archived,
  );
  return issues.isEmpty ? WriteResult.ok(entry) : WriteResult.refused(issues);
}

/// An as-needed item is never due, so logging it has no occurrence to act on:
/// the entry is for today (HB3).
Occurrence? _logOccurrence(WriteContext ctx, WriteTarget view) {
  if (view.version.schedule.rule is! AsNeeded) return null;
  final today = ctx.todayFor(view.item.timezone);
  return Occurrence(
    itemId: view.item.id,
    versionId: view.version.id,
    periodStart: today,
    periodEnd: today,
  );
}

const _noOccurrence = [
  ValidationIssue('DV1', 'Nothing is due for this item right now'),
];

/// The occurrence a write is for: [given], else the current one. Only a
/// done passes [orLog]: an item with nothing due (as needed, or nothing
/// today) is logged as happening today. Skipping, failing or snoozing what
/// is not due means nothing, so those are refused (QS78).
Occurrence? _occurrenceFor(
  WriteContext ctx,
  WriteTarget view,
  Occurrence? given, {
  bool orLog = false,
}) =>
    given ??
    view.current?.occurrence ??
    (orLog ? _logOccurrence(ctx, view) : null);

/// Every occurrence write: refused with nothing to write for, else [build]'s
/// entry, validated against the item's entries.
WriteResult<Entry> _write(
  WriteContext ctx,
  WriteTarget view,
  Iterable<Entry> itemEntries,
  Occurrence? occurrence,
  Entry Function(Occurrence o) build,
) => occurrence == null
    ? const WriteResult.refused(_noOccurrence)
    : _validated(ctx, view, build(occurrence), itemEntries);

/// Marks an item done: one tap on Today (UX 3.1). For an item with no
/// schedule it logs that it happened today.
///
/// A check item records `complete`. A count, amount or duration item records
/// `add` of [amount], or of the track's step (1 by default), so each tap adds
/// one. A rating records `set` and needs [amount]. When the occurrence's
/// period does not contain the date, the entry names it with `forPeriod`, so
/// completing an overdue task counts (FP2).
///
/// [slot] is the slot of the row tapped. [onDate] logs for another day ("I did
/// it yesterday"); the date must not be in the future (E7). [performedBy],
/// [durationSeconds] and [cost] make it a maintenance record (CH3). [lineId]
/// says a different line of the item's list was done than the one that was up
/// (VR7).
WriteResult<Entry> markDone(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  Occurrence? occurrence,
  String? slot,
  num? amount,
  LocalDate? onDate,
  String? idempotencyKey,
  String? note,
  String? performedBy,
  int? durationSeconds,
  num? cost,
  String? lineId,
}) {
  final track = mainTrack(view.version) ?? view.version.tracks.first;
  final type = track.measurement.type;

  final EntryOp op;
  num? value = amount;
  var source = EntrySource.manual;
  switch (type) {
    case MeasureType.boolean:
      op = EntryOp.complete;
    case MeasureType.rating:
      op = EntryOp.set;
    case MeasureType.count || MeasureType.quantity || MeasureType.duration:
      if (track.inputMethod == InputMethod.completeAll && amount == null) {
        op = EntryOp.complete;
      } else {
        op = EntryOp.add;
        if (value == null) {
          value = track.measurement.step ?? 1;
          source = EntrySource.increment;
        }
      }
  }

  return _write(
    ctx,
    view,
    itemEntries,
    _occurrenceFor(ctx, view, occurrence, orLog: true),
    (o) => _buildEntry(
      ctx,
      view,
      o,
      op,
      amount: value,
      slot: slot,
      onDate: onDate,
      trackId: track.id,
      source: source,
      idempotencyKey: idempotencyKey,
      note: note,
      performedBy: performedBy,
      durationSeconds: durationSeconds,
      cost: cost,
      lineId: lineId,
    ),
  );
}

/// Replaces the day's progress with [amount] (a typed amount, `set`). `set 0`
/// clears the day (E1).
WriteResult<Entry> setProgress(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  required num amount,
  Occurrence? occurrence,
  String? slot,
  LocalDate? onDate,
  String? idempotencyKey,
}) {
  final track = mainTrack(view.version) ?? view.version.tracks.first;
  return _write(
    ctx,
    view,
    itemEntries,
    _occurrenceFor(ctx, view, occurrence),
    (o) => _buildEntry(
      ctx,
      view,
      o,
      EntryOp.set,
      amount: amount,
      slot: slot,
      onDate: onDate,
      trackId: track.id,
      idempotencyKey: idempotencyKey,
    ),
  );
}

/// "None" for [occurrence] of a limit (AV5): nothing was used in it. On its
/// last day when it is over, else today.
WriteResult<Entry> sayNone(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  required Occurrence occurrence,
}) {
  final end = occurrence.periodEnd;
  final over = end != null && end.isBefore(ctx.todayFor(view.item.timezone));
  return _write(
    ctx,
    view,
    itemEntries,
    occurrence,
    (o) => _buildEntry(
      ctx,
      view,
      o,
      EntryOp.complete,
      trackId: mainTrack(view.version)?.id,
      onDate: over ? end : null,
    ),
  );
}

/// "Not this time" (UX 3.1): skips the occurrence. Neutral for streaks.
WriteResult<Entry> skipOccurrence(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  Occurrence? occurrence,
  String? idempotencyKey,
}) {
  return _write(
    ctx,
    view,
    itemEntries,
    _occurrenceFor(ctx, view, occurrence),
    (o) =>
        _buildEntry(ctx, view, o, EntryOp.skip, idempotencyKey: idempotencyKey),
  );
}

/// Snooze (RM3): holds the reminder for [minutes]. The entry's `occurredAt`
/// is when it comes back, and it names the occurrence so the planner can find
/// it. It has no effect on evaluation.
WriteResult<Entry> snoozeOccurrence(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  required int minutes,
  Occurrence? occurrence,
  String? idempotencyKey,
}) {
  return _write(
    ctx,
    view,
    itemEntries,
    _occurrenceFor(ctx, view, occurrence),
    (o) => _buildEntry(
      ctx,
      view,
      o,
      EntryOp.snooze,
      idempotencyKey: idempotencyKey,
      at: ctx.now.add(Duration(minutes: minutes)),
      nameOccurrence: true,
    ),
  );
}

/// The person states they did not do it (E9). A deliberate resolution.
WriteResult<Entry> failOccurrence(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  Occurrence? occurrence,
  String? idempotencyKey,
}) {
  return _write(
    ctx,
    view,
    itemEntries,
    _occurrenceFor(ctx, view, occurrence),
    (o) =>
        _buildEntry(ctx, view, o, EntryOp.fail, idempotencyKey: idempotencyKey),
  );
}

/// Undo (the toast): retracts [entryId] with a `void` entry (E5). Nothing is
/// deleted.
WriteResult<Entry> undoEntry(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  required String entryId,
}) {
  final target = itemEntries.where((e) => e.id == entryId).firstOrNull;
  final o =
      view.current?.occurrence ??
      Occurrence(
        itemId: view.item.id,
        versionId: view.version.id,
        periodStart: target?.occurredOn ?? view.today,
      );
  final entry = _buildEntry(
    ctx,
    view,
    o,
    EntryOp.void_,
    onDate: target?.occurredOn,
    voids: entryId,
  );
  return _validated(ctx, view, entry, itemEntries);
}

/// Corrects an entry's amount (E6): a `void` of the old one plus a new entry
/// that names it in `supersedes`. Both are appended together.
WriteResult<List<Entry>> correctEntry(
  WriteContext ctx,
  WriteTarget view, {
  required Iterable<Entry> itemEntries,
  required String entryId,
  required num amount,
}) {
  final old = itemEntries.where((e) => e.id == entryId).firstOrNull;
  if (old == null) {
    return const WriteResult.refused([
      ValidationIssue('E6', 'The entry to correct does not exist'),
    ]);
  }
  // E5, E6: only an entry still in effect can be corrected; correcting an
  // undone one would bring it back.
  if (!EntryLog(itemEntries).effective.any((e) => e.id == old.id)) {
    return const WriteResult.refused([
      ValidationIssue('E6', 'The entry to correct was undone'),
    ]);
  }
  final o = Occurrence(
    itemId: view.item.id,
    versionId: view.version.id,
    periodStart: old.forPeriod ?? old.occurredOn,
  );
  final voided = _buildEntry(
    ctx,
    view,
    o,
    EntryOp.void_,
    onDate: old.occurredOn,
    voids: old.id,
  );
  final replacement = old.copyWith(
    id: ctx.newId(),
    userId: ctx.userId,
    deviceId: ctx.deviceId,
    amount: amount,
    recordedAt: ctx.now,
    tz: ctx.deviceZone,
    source: EntrySource.manual,
    supersedes: old.id,
    idempotencyKey: ctx.newId(),
  );
  final v = _validated(ctx, view, voided, itemEntries);
  if (!v.ok) return WriteResult.refused(v.issues);
  final r = _validated(ctx, view, replacement, [...itemEntries, voided]);
  if (!r.ok) return WriteResult.refused(r.issues);
  return WriteResult.ok([voided, replacement]);
}

// ---------------------------------------------------------------------------
// Lifecycle (4.4)

/// Archives an item (L1): hides it, stops reminders and new entries. All
/// history stays.
ItemEvent archiveItem(WriteContext ctx, Item item) =>
    _event(ctx, item, ItemEventKind.archive);

/// Restores an archived item.
ItemEvent restoreItem(WriteContext ctx, Item item) =>
    _event(ctx, item, ItemEventKind.restore);

ItemEvent _event(WriteContext ctx, Item item, ItemEventKind kind) => ItemEvent(
  id: ctx.newId(),
  itemId: item.id,
  kind: kind,
  onDate: ctx.todayFor(item.timezone),
  recordedAt: ctx.now,
  userId: ctx.userId,
);

/// Starts a pause (L2) from [from] (today by default) to [until], open-ended
/// when [until] is null. A null [item] pauses every item.
Pause pauseItem(
  WriteContext ctx, {
  Item? item,
  LocalDate? from,
  LocalDate? until,
}) => Pause(
  id: ctx.newId(),
  itemId: item?.id,
  from: from ?? ctx.todayFor(item?.timezone ?? ctx.deviceZone),
  to: until,
  createdAt: ctx.now,
  createdBy: ctx.userId,
);

/// Ends a pause on [on], open-ended or dated. The end only moves earlier (L4).
Pause resumePause(Pause pause, LocalDate on) => pause.close(on);

/// The pauses that cover the item [itemId] on [day]: its own and those for
/// every item (L2).
List<Pause> pausesCovering(
  Iterable<Pause> pauses,
  String itemId,
  LocalDate day,
) => [
  for (final p in pauses)
    if (p.appliesTo(itemId) && p.covers(day)) p,
];

/// When [covering] pauses end: null when one is open-ended ("until
/// resumed"), else the latest end.
LocalDate? pausedUntil(List<Pause> covering) =>
    covering.any((p) => p.to == null)
    ? null
    : covering.map((p) => p.to!).reduce((a, b) => a.isAfter(b) ? a : b);

/// Resumes [items] on [today]: every pause covering one of them today ends
/// yesterday (L4). A pause for every item ends too, so the items in
/// [othersPaused] get a pause of their own from today to its old end and
/// stay paused (QS68). [ends] says how each resumed item was paused, so an
/// Undo can pause it again as it was.
({List<Pause> pauses, Map<String, LocalDate?> ends}) resumeItems(
  WriteContext ctx,
  List<Pause> pauses, {
  required List<Item> items,
  required Iterable<Item> othersPaused,
  required LocalDate today,
}) {
  final ids = {for (final i in items) i.id};
  final ends = <String, LocalDate?>{};
  for (final item in items) {
    final covering = pausesCovering(pauses, item.id, today);
    if (covering.isNotEmpty) ends[item.id] = pausedUntil(covering);
  }
  final yesterday = today.addDays(-1);
  final out = <Pause>[];
  for (final p in pauses) {
    final ending =
        p.covers(today) && (p.itemId == null || ids.contains(p.itemId));
    if (!ending) {
      out.add(p);
      continue;
    }
    out.add(resumePause(p, yesterday));
    if (p.itemId == null) {
      for (final other in othersPaused) {
        if (ids.contains(other.id)) continue;
        out.add(pauseItem(ctx, item: other, from: today, until: p.to));
      }
    }
  }
  return (pauses: out, ends: ends);
}

// ---------------------------------------------------------------------------
// Creating and editing items

/// The first day a new item's first version applies from: the start of the
/// current period for a weekly or monthly quota, so the week it is created in
/// already counts, and today otherwise.
LocalDate firstEffectiveFrom(
  Schedule schedule,
  LocalDate today, {
  WeekGrid? weeks,
}) {
  final rule = schedule.rule;
  if (rule is PeriodQuota) {
    return rule.period == QuotaPeriod.week
        ? (weeks ?? WeekGrid.monday).weekOf(today).$1
        : today.firstOfMonth;
  }
  return today;
}

/// A new item and its first version.
class NewItem {
  const NewItem(this.item, this.version);
  final Item item;
  final ItemVersion version;
}

/// Creates an item with its first version. Refused when the name is empty or
/// the version is invalid (6, 4.6). The zone defaults to the home zone, then
/// the device zone, and is fixed for life (T5).
///
/// [colour] and [icon] default to the preset's; with no preset, the icon is
/// matched from the name and the colour is the one used least in
/// [coloursInUse], the colours of the person's active items (AP2).
///
/// [startedOn] is an earlier first day, for something already stopped (AV1).
WriteResult<NewItem> createItem(
  WriteContext ctx, {
  required String name,
  required Schedule schedule,
  List<Track>? tracks,
  Policy policy = const Policy(),
  Structure structure = Structure.simple,
  ItemMode mode = ItemMode.justMe,
  String? notes,
  String? categoryId,
  String? presetId,
  String? colour,
  String? icon,
  Iterable<String> coloursInUse = const [],
  String? timezone,
  Map<String, Object?>? extra,
  LocalDate? startedOn,
}) {
  final preset = presetById(presetId);
  final zone = timezone ?? ctx.settings.homeTimezone ?? ctx.deviceZone;
  final today = ctx.todayFor(zone);
  final itemId = ctx.newId();
  // U6: the behaviour is stored with the version, not worked out later.
  ItemVersion frozen(ItemVersion v) => frozenVersion(structure, v);
  final version = ItemVersion(
    id: ctx.newId(),
    itemId: itemId,
    effectiveFrom:
        startedOn ??
        firstEffectiveFrom(schedule, today, weeks: ctx.settings.weekGrid),
    tracks: tracks ?? [Track.check()],
    schedule: schedule,
    policy: policy,
    extra: extra == null || extra.isEmpty ? null : extra,
    createdAt: ctx.now,
    createdBy: ctx.userId,
  );
  final issues = [
    if (name.trim().isEmpty)
      const ValidationIssue('4.1', 'An item needs a name'),
    if (startedOn != null && startedOn.isAfter(today))
      const ValidationIssue('AV1', 'It cannot have started after today'),
    ...validateVersion(frozen(version)),
  ];
  if (issues.isNotEmpty) return WriteResult.refused(issues);
  return WriteResult.ok(
    NewItem(
      Item(
        id: itemId,
        structure: structure,
        name: name.trim(),
        notes: notes,
        categoryId: categoryId,
        timezone: zone,
        mode: mode,
        createdBy: ctx.userId,
        createdAt: ctx.now,
        presetId: presetId,
        colour: colour ?? preset?.colour ?? leastUsedColour(coloursInUse),
        icon: icon ?? preset?.icon ?? iconForName(name),
      ),
      frozen(version),
    ),
  );
}

/// Creates an item from a preset (11.2).
WriteResult<NewItem> createFromPreset(
  WriteContext ctx,
  Preset preset, {
  String? timezone,
}) {
  final zone = timezone ?? ctx.settings.homeTimezone ?? ctx.deviceZone;
  final def = preset.definition(ctx.todayFor(zone));
  return createItem(
    ctx,
    name: preset.name,
    schedule: def.schedule,
    tracks: def.tracks,
    policy: def.policy,
    presetId: preset.id,
    timezone: zone,
  );
}

/// Edits an item's definition by appending a version (V1). It applies from
/// the start of the next period unless [effectiveFrom] is given (V3). Old
/// versions never change, and closed periods are never re-judged. While an
/// edit is waiting to start, another one changes that and starts with it.
WriteResult<ItemVersion> editVersion(
  WriteContext ctx,
  Item item, {
  required Schedule schedule,
  List<Track>? tracks,
  Policy? policy,
  Map<String, Object?>? extra,
  LocalDate? effectiveFrom,
  List<LocalDate> completions = const [],
}) {
  final today = ctx.todayFor(item.timezone);
  final current = editedVersion(item, today);
  final version = ItemVersion(
    id: ctx.newId(),
    itemId: item.id,
    effectiveFrom:
        effectiveFrom ??
        // V3b: while an edit waits to start, another starts with it.
        (current.effectiveFrom.isAfter(today)
            ? current.effectiveFrom
            : defaultEffectiveFrom(
                current,
                today,
                weeks: ctx.settings.weekGrid,
                completions: completions,
                next: schedule,
              )),
    // V4: a unit or type change is a new track, never a silent conversion.
    tracks: tracks == null
        ? current.tracks
        : alignTracks(current.tracks, tracks, ctx.newId),
    schedule: schedule,
    // U2, U5: kept as it was, unless the schedule changed and no policy was
    // given; then the behaviour is worked out again for the new schedule
    // below, not carried over from the old one (QS37).
    policy:
        policy ??
        (schedule.rule == current.schedule.rule
            ? current.policy
            : current.policy.withDerivedBehaviour()),
    // Null keeps the current extra; an empty map clears it.
    extra: extra == null ? current.extra : (extra.isEmpty ? null : extra),
    createdAt: ctx.now,
    createdBy: ctx.userId,
  );
  // U6: the behaviour is stored with the version, not worked out later.
  final saved = frozenVersion(item.structure, version);
  final issues = [
    if (kindOf(saved) != kindOf(current))
      const ValidationIssue('AV4', 'What it is cannot change once it is made'),
    ...validateVersion(saved),
  ];
  return issues.isEmpty ? WriteResult.ok(saved) : WriteResult.refused(issues);
}
