import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tend_domain/tend_domain.dart' as domain show markDone;
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import '../data/store.dart';
import '../platform/zones.dart';
import 'day_clock.dart';
import 'reads.dart';
import 'write_queue.dart';

class _FnClock implements Clock {
  const _FnClock(this._now);
  final DateTime Function() _now;

  @override
  DateTime now() => _now();
}

/// Holds all of Tend's data and every action on it. Screens only read from
/// here and call these methods; all the rules live in `tend_domain`.
///
/// It coordinates three helpers: [TendReads] answers every question about
/// the data, [WriteQueue] saves it, and [DayClock] notices a new day. The
/// actions (writes) live here.
class TendController extends ChangeNotifier implements ReadSource {
  TendController({
    required this.store,
    required this._timezone,
    DateTime Function()? clock,
    this._userId = localUser,
    this.zones = const DeviceZones(),
  }) : _clock = clock ?? DateTime.now;

  final TendStore store;

  /// IANA zone of this device, stamped on new items and entries.
  String get timezone => _timezone;
  String _timezone;

  /// The device moved to [zone] (travel, or a changed setting): Today and new
  /// items and entries follow it from now on (T2; stored dates never move).
  void setTimezone(String zone) {
    if (zone == _timezone) return;
    _timezone = zone;
    _day.markSeen();
    _day.reschedule();
    notifyListeners();
  }

  /// Who writes: the account once this phone has signed in, [localUser]
  /// before (tech spec 9.9).
  String get userId => _userId;
  String _userId;

  /// Writes as [accountId] from now on, after the phone's data moved to it
  /// on signing in (TX49), and reads everything again.
  Future<void> useAccount(String accountId) async {
    _userId = accountId;
    await load();
  }

  /// The person on a phone that has not signed in (TX49 rewrites it).
  static const localUser = 'local';
  final ZoneResolver zones;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  TendBackup _data = const TendBackup();
  List<Item> _items = const [];
  UserSettings _settings = UserSettings();

  late final _reads = TendReads(this);
  late final _writes = WriteQueue(store, onFailedChanged: notifyListeners);
  late final _day = DayClock(
    now: () => now,
    today: () => today,
    nextTurn: (now) => nextDayStart(now, timezone, zones, _settings),
    onNewDay: notifyListeners,
  );

  /// Everything held, as it would be saved. Read only: change it through the
  /// actions below.
  @override
  TendBackup get data => _data;

  /// Every item with its versions and events.
  @override
  List<Item> get items => _items;

  List<Entry> get entries => _data.entries;
  List<Pause> get pauses => _data.pauses;
  @override
  UserSettings get settings => _settings;

  @override
  DateTime get now => _clock().toUtc();

  /// Today's tracking date on this device (T1).
  @override
  LocalDate get today => occurredOnFor(now, timezone, zones, _settings);

  /// The tracking date of [instant] on this device (T1).
  LocalDate dayOf(DateTime instant) =>
      occurredOnFor(instant.toUtc(), timezone, zones, _settings);

  /// False until the first read from storage finishes.
  bool loaded = false;

  /// True when the last read from storage failed (for example a damaged
  /// save). What is stored is left untouched, and nothing can be written
  /// until [load] succeeds.
  bool loadFailed = false;

  /// Writes are allowed only after storage was read successfully. A save
  /// replaces everything stored, so writing earlier would lose it.
  bool get canWrite => loaded && !loadFailed;

  /// True when the last write to storage failed. The change is still on
  /// screen; [retrySave] writes it again.
  bool get saveFailed => _writes.failed;

  /// This phone's id from the store, read with the data. Until then, and
  /// for a store that keeps none, one made for this run: never a fixed
  /// placeholder, which the server refuses (data version 2).
  late String _deviceId = _uuid.v4();

  WriteContext get _ctx => WriteContext(
    userId: userId,
    deviceId: _deviceId,
    deviceZone: timezone,
    clock: _FnClock(_clock),
    zones: zones,
    newId: () => _uuid.v4(),
    settings: _settings,
  );

  // ---- Loading and saving -----------------------------------------------

  /// Reads storage. A failed read sets [loadFailed] and blocks writes;
  /// calling it again retries. The read waits for writes already under way,
  /// so it sees them.
  Future<void> load() async {
    TendBackup? filled;
    TendBackup? read;
    try {
      // A change made while the read was under way is not in it: read again,
      // after that change's write (QS67). Changes on every try: keep the
      // screen as it is; the next load catches up.
      TendBackup? data;
      for (var tries = 0; tries < 3 && data == null; tries++) {
        final before = _data;
        final got = await _writes.read();
        if (identical(_data, before)) data = got;
      }
      if (data == null) {
        _day.markSeen();
        return;
      }
      read = data;
      _deviceId = await store.deviceId() ?? _deviceId;
      // What was on screen and not saved is replaced by what is stored.
      _writes.dropUnsaved();
      // U6: versions saved before behaviour was stored get it written in,
      // once; saved below so it is not worked out again.
      final next = data.withFrozenBehaviour();
      if (!identical(next, data)) filled = next;
      _setData(next);
      loadFailed = false;
    } catch (_) {
      loadFailed = true;
    }
    _day.markSeen();
    loaded = true;
    notifyListeners();
    if (filled != null) await _writes.write(filled, from: read!);
  }

  void _setData(TendBackup data) {
    _data = data;
    _items = data.assembledItems;
    _settings = SettingRow.toSettings(userId, data.settings);
    _day.reschedule(); // the day start hour may have changed
  }

  /// Coming back to the app (QS28). Storage is read again for what a
  /// background isolate wrote meanwhile (a reminder's Done, TX44); views of
  /// items that did not change are kept. A failed save is tried again
  /// first: if it fails still, nothing is read, so the change stays on
  /// screen with its notice and Try again still has it to send.
  Future<void> resumed() async {
    if (!loaded) return;
    if (saveFailed) await retrySave();
    if (saveFailed) return;
    await load();
  }

  Future<void> retrySave() async {
    if (canWrite) await _writes.write(_data, from: _data);
  }

  Future<void> _commit(TendBackup next, {List<Entry>? onlyEntries}) async {
    if (!canWrite) {
      throw StateError(
        'Storage was not read yet, or reading it failed; nothing was written.',
      );
    }
    final from = _data;
    _setData(next);
    notifyListeners();
    await _writes.write(next, from: from, onlyEntries: onlyEntries);
  }

  /// Appends rows to the data and saves. When only entries are added (a tap
  /// on done, skip, undo or a reminder's button), only they are written.
  Future<void> _append({
    List<Item> items = const [],
    List<ItemVersion> versions = const [],
    List<ItemEvent> events = const [],
    List<Entry> entries = const [],
    List<Reminder> reminders = const [],
  }) {
    final added = _newEntries(entries);
    final onlyEntries =
        items.isEmpty &&
        versions.isEmpty &&
        events.isEmpty &&
        reminders.isEmpty;
    return _commit(
      _data.copyWith(
        items: [..._data.items, ...items],
        versions: [..._data.versions, ...versions],
        events: [..._data.events, ...events],
        entries: [..._data.entries, ...added],
        reminders: [..._data.reminders, ...reminders],
      ),
      onlyEntries: onlyEntries ? added : null,
    );
  }

  /// [entries] without any whose idempotency key is already stored (E8,
  /// TX32): writing the same thing twice, such as a retried notification
  /// Done, adds it once.
  List<Entry> _newEntries(List<Entry> entries) {
    final seen = {for (final e in _data.entries) e.idempotencyKey};
    return [
      for (final e in entries)
        if (seen.add(e.idempotencyKey)) e,
    ];
  }

  // ---- The day ----------------------------------------------------------

  /// Refreshes the screens when the date changes while the app stays open
  /// (TX10). See [DayClock].
  void startClock() => _day.start();

  /// Picks up a new day (the rollover timer, or the app coming back).
  void refresh() => _day.check();

  @override
  void dispose() {
    _day.dispose();
    super.dispose();
  }

  // ---- Reading (see TendReads) ------------------------------------------

  /// Items that are not archived (L1).
  List<Item> get activeItems => _reads.activeItems;

  /// Everything due now, grouped for Today (DV1).
  List<TodayRow> get todayRows => _reads.todayRows;

  /// Today's tiles: everything due now, plus what was done today (DV1a).
  List<TodayRow> get todayTiles => _reads.todayTiles;

  /// Active items by next due, for Everything.
  List<ItemView> get everything => _reads.everything;

  /// Finished one-offs, for Everything's Done filter (UX 3.2).
  List<ItemView> get everythingDone => _reads.everythingDone;

  /// Archived items, in name order, for Everything's Archived filter.
  List<ItemView> get archivedViews => _reads.archivedViews;

  ItemView viewFor(Item item) => _reads.viewFor(item);

  /// The next dates [view]'s item is due, as evaluation sees them (DV2).
  List<LocalDate> nextDatesOf(ItemView view, {int count = 5}) =>
      _reads.nextDatesOf(view, count: count);

  Item? itemById(String id) => _reads.itemById(id);

  bool isPaused(Item item) => _reads.isPaused(item);

  /// The days in the last [days] days on which [item] was done or had
  /// progress.
  Set<LocalDate> doneDays(Item item, {int? days = 28}) =>
      _reads.doneDays(item, days: days);

  /// Days in the last [days] on which a pause covered [item].
  Set<LocalDate> pausedDays(Item item, {int days = 35}) =>
      _reads.pausedDays(item, days: days);

  /// The pause that covers [item] today, or null (open-ended wins).
  Pause? coveringPause(Item item) => _reads.coveringPause(item);

  /// The day a dated pause covering today gives [item] back: the day after
  /// its last paused day (`Pause.covers` is inclusive). Null when it is not
  /// paused or paused until resumed. Screens show this, never the end
  /// itself (QS29).
  LocalDate? backOn(Item item) => coveringPause(item)?.to?.addDays(1);

  /// Active items that are paused today.
  List<Item> get pausedItems => _reads.pausedItems;

  /// The entry that makes [item] done today, the one "tap to undo" takes
  /// back (DV1a); null if it is not done today.
  Entry? doneToday(Item item) => _reads.doneToday(item);

  /// Why [markDoneOn] wrote nothing for [date]; the screen words it.
  NotLoggable whyNotLoggable(ItemView view, LocalDate date) =>
      notLoggableReason(view, date, today);

  /// The next dates [schedule] would be due, for the live preview while
  /// adding or editing (UX 3.3). Empty if the definition is not valid yet.
  List<LocalDate> previewDates(
    Schedule schedule, {
    List<Track>? tracks,
    int count = 4,
  }) => _reads.previewDates(_ctx, schedule, tracks: tracks, count: count);

  /// How long a Snooze on reminder [reminderId] lasts: its own snooze, or
  /// the setting (RM3, QS54).
  int snoozeMinutesOf(String? reminderId) => snoozeMinutesFor(
    _data.reminders.where((r) => r.id == reminderId).firstOrNull,
    _settings,
  );

  /// What the item's reminders are, as the add screen shows them.
  ReminderChoice reminderChoiceFor(Item item) => _reads.reminderChoiceFor(item);

  /// All data as export JSON (XP1).
  String exportJson() => _reads.exportJson();

  /// One item's export (UX 3.2), which imports like any export.
  String exportItemJson(Item item) => _reads.exportItemJson(item);

  /// [item]'s entries, oldest first, from an index rebuilt once per change.
  List<Entry> entriesOf(Item item) => _reads.entriesOf(item);

  // ---- Items ------------------------------------------------------------

  /// The colours of the active items, so a new item without a preset takes
  /// the least-used one (AP2).
  Iterable<String> get _coloursInUse => activeItems.map((i) => i.colour);

  /// Adds a ready-made item (11.2) in one tap.
  Future<Item> addFromPreset(Preset preset) async {
    final n = createFromPreset(_ctx, preset).require;
    await _saveNew(n);
    return itemById(n.item.id)!;
  }

  /// Creates an item from the add screen. Returns null if the definition was
  /// refused (the screen already prevents the usual causes).
  Future<Item?> addItem({
    required String name,
    required Schedule schedule,
    List<Track>? tracks,
    Policy policy = const Policy(),
    String? presetId,
    String? colour,
    String? icon,
    ReminderChoice? reminder,
    Map<String, Object?>? extra,
  }) async {
    final r = createItem(
      _ctx,
      name: name,
      schedule: schedule,
      tracks: tracks,
      policy: policy,
      extra: extra,
      presetId: presetId,
      colour: colour,
      icon: icon,
      coloursInUse: _coloursInUse,
    );
    if (!r.ok) return null;
    await _saveNew(r.require, reminder: reminder);
    return itemById(r.require.item.id);
  }

  /// Saves a new item with its reminders: [reminder] if the person chose,
  /// otherwise the usual one for its schedule.
  Future<void> _saveNew(NewItem n, {ReminderChoice? reminder}) => _append(
    items: [n.item],
    versions: [n.version],
    reminders: _remindersFor(
      n.item,
      n.version,
      reminder ?? ReminderChoice.defaultFor(n.version.schedule),
    ),
  );

  List<Reminder> _remindersFor(
    Item item,
    ItemVersion version,
    ReminderChoice choice,
  ) => remindersFor(
    item,
    version,
    choice,
    newId: () => _uuid.v4(),
    now: now,
    settings: _settings,
  );

  /// Applies an edit from the edit screen. Presentational changes (the name)
  /// replace the item's row; a change to what it expects appends a new
  /// version, starting next period (V1, V3), so closed periods are never
  /// re-judged. Returns false if the new definition was refused.
  Future<bool> updateItem(
    Item given, {
    required String name,
    required Schedule schedule,
    List<Track>? tracks,
    Policy? policy,
    String? colour,
    String? icon,
    ReminderChoice? reminder,
    Map<String, Object?>? extra,
  }) async {
    final item = itemById(given.id) ?? given;
    final current = currentVersion(item, today);
    final changed = definitionChanged(
      current,
      item.structure,
      schedule: schedule,
      tracks: tracks,
      policy: policy,
      extra: extra,
      today: today,
    );

    ItemVersion? version;
    if (changed) {
      final r = editVersion(
        _ctx,
        item,
        schedule: schedule,
        tracks: tracks,
        policy: policy,
        extra: extra,
      );
      if (!r.ok) return false;
      version = r.require;
    }

    // The row without its versions and events, as the store keeps it;
    // colour and icon are presentational, so they replace the row (AP1).
    final renamed = item.copyWith(
      name: name.trim().isEmpty ? item.name : name.trim(),
      colour: colour,
      icon: icon,
      versions: const [],
      events: const [],
    );
    // Reminders are made again when the person changed them, or when the
    // times they hang on changed. With no new choice, the old one carries
    // over (10.1).
    final was = reminderChoiceFor(item);
    final choice =
        reminder ??
        carriedReminder(
          was,
          hadTimes: current.schedule.slots.isNotEmpty,
          schedule: schedule,
        );
    final remake = version != null || choice != was;
    final newReminders = remake
        ? _remindersFor(renamed, version ?? current, choice)
        : const <Reminder>[];

    await _commit(
      _data.copyWith(
        items: [for (final i in _data.items) i.id == item.id ? renamed : i],
        versions: [..._data.versions, ?version],
        reminders: !remake
            ? _data.reminders
            : [
                for (final r in _data.reminders)
                  if (!(r.itemId == item.id && isChosenReminder(r.rule))) r,
                ...newReminders,
              ],
      ),
    );
    return true;
  }

  Future<void> archive(Item item) => _append(events: [archiveItem(_ctx, item)]);

  Future<void> unarchive(Item item) =>
      _append(events: [restoreItem(_ctx, item)]);

  // ---- Entries: done, skip, undo ----------------------------------------

  /// Marks the item done for its current occurrence: one tap. A count item
  /// adds [amount], or 1. For an item with no schedule it logs it as
  /// happening today. Returns the new entry so the caller can offer undo, or
  /// null if nothing could be written.
  ///
  /// With [occurrence] (a reminder's Done, TX44), it is that occurrence
  /// that is marked, if the item still has it; otherwise the current one
  /// (QS32). Monday's evening reminder pressed on Tuesday morning does
  /// Monday.
  Future<Entry?> markDone(
    ItemView view, {
    String? slot,
    num? amount,
    LocalDate? occurrence,
  }) async {
    view = _fresh(view);
    Occurrence? named;
    for (final p in view.periods) {
      if (p.occurrence.key == occurrence) named = p.occurrence;
    }
    final o = named ?? view.current?.occurrence;
    // E8: a double tap is one tap. A second tap on the same row within
    // [doubleTapWindow] writes nothing; a deliberate second "+1" a moment
    // later still counts.
    final row = '${view.item.id}|${o?.key.toIso()}|${slot ?? ''}';
    final last = _lastTap[row];
    final at = now;
    if (amount == null &&
        last != null &&
        at.difference(last) < doubleTapWindow) {
      return null;
    }
    _lastTap[row] = at;
    final r = domain.markDone(
      _ctx,
      view,
      itemEntries: entriesOf(view.item),
      occurrence: named,
      slot: slot,
      amount: amount,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// Taps on one row closer together than this are one tap (E8).
  static const doubleTapWindow = Duration(milliseconds: 400);
  final _lastTap = <String, DateTime>{};

  /// Logs that the item was done on an earlier [date] ("I did it yesterday").
  /// It counts for the period that date falls in, not for today's, so a daily
  /// item's missed yesterday becomes done and today is untouched. Returns the
  /// entry so the caller can offer undo, or null if nothing could be written
  /// (a future date, or a date before the item started).
  Future<Entry?> markDoneOn(
    ItemView view,
    LocalDate date, {
    num? amount,
  }) async {
    final isAsNeeded = view.version.schedule.rule is AsNeeded;
    Occurrence? occurrence;
    for (final p in view.periods) {
      if (p.occurrence.contains(date)) occurrence = p.occurrence;
    }
    if (occurrence == null && !isAsNeeded) return null;
    final r = domain.markDone(
      _ctx,
      view,
      itemEntries: entriesOf(view.item),
      occurrence: occurrence,
      amount: amount,
      onDate: date,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// [view] as of now (N3). A row keeps the view from its last build; if the
  /// day has turned since (a tap just after the day starts, before the
  /// once-a-minute check), the write goes to the period open now: the row's
  /// own period when it is still open, otherwise the item's current one.
  ItemView _fresh(ItemView view) {
    if (view.today == today) return view;
    final item = itemById(view.item.id);
    if (item == null) return view;
    final now = viewFor(item);
    final key = view.current?.occurrence.key;
    for (final p in now.periods) {
      if (p.occurrence.key == key && p.result.state == PeriodState.open) {
        return now.withCurrent(p);
      }
    }
    return now;
  }

  Future<Entry?> skip(ItemView view) async {
    view = _fresh(view);
    final r = skipOccurrence(_ctx, view, itemEntries: entriesOf(view.item));
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// Holds the reminders for an occurrence for [minutes] (RM3): a `snooze`
  /// entry, which changes no result. [occurrence] is the one a reminder was
  /// for; without it, the current one.
  Future<Entry?> snooze(
    ItemView view, {
    required int minutes,
    LocalDate? occurrence,
  }) async {
    view = _fresh(view);
    Occurrence? o;
    for (final p in view.periods) {
      if (p.occurrence.key == occurrence) o = p.occurrence;
    }
    final r = snoozeOccurrence(
      _ctx,
      view,
      itemEntries: entriesOf(view.item),
      minutes: minutes,
      occurrence: o,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// Undo: retracts [entry] with a `void` entry. Nothing is deleted (E5).
  Future<void> undo(Entry entry) async {
    final item = itemById(entry.itemId);
    if (item == null) return;
    final r = undoEntry(
      _ctx,
      viewFor(item),
      itemEntries: entriesOf(item),
      entryId: entry.id,
    );
    if (r.ok) await _append(entries: [r.require]);
  }

  // ---- Settings ---------------------------------------------------------

  /// Saves user settings. They affect the future only (T2): stored entry
  /// dates are never re-bucketed.
  Future<void> saveSettings(UserSettings next) {
    if (next.weekStart != _settings.weekStart) {
      // Dated, so past weeks keep their start and this one stretches (T2).
      // Every other field comes from [next] as it is, so none is dropped.
      next = next
          .copyWith(
            weekStart: _settings.weekStart,
            weekStartChanges: _settings.weekStartChanges,
          )
          .withWeekStart(next.weekStart, today);
    }
    final rows = SettingRow.of(userId, next, now);
    return _commit(
      _data.copyWith(
        settings: [
          for (final r in _data.settings)
            if (r.userId != userId) r,
          ...rows,
        ],
      ),
    );
  }

  // ---- Import (XP3) -----------------------------------------------------

  /// Adds the rows of an export that are not here yet, and takes the file's
  /// end for a pause here when it is earlier (L4). Importing the same file
  /// twice adds nothing the second time. Throws a [FormatException] with a
  /// message fit to show if the file cannot be used; nothing is changed then.
  Future<ImportReport> importText(String text) async {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const FormatException('That is not a Tend export file.');
    }
    final result = importData(json, existing: _data);
    final add = result.toAdd;
    final ended = {for (final p in result.endedPauses) p.id: p};
    if (!add.isEmpty || ended.isNotEmpty) {
      await _commit(
        TendBackup(
          categories: [..._data.categories, ...add.categories],
          tags: [..._data.tags, ...add.tags],
          items: [..._data.items, ...add.items],
          versions: [..._data.versions, ...add.versions],
          events: [..._data.events, ...add.events],
          entries: [..._data.entries, ...add.entries],
          pauses: [
            for (final p in _data.pauses) ended[p.id] ?? p,
            ...add.pauses,
          ],
          overrides: [..._data.overrides, ...add.overrides],
          reminders: [..._data.reminders, ...add.reminders],
          // Settings stay as they are: the person's own win over a file's.
          settings: _data.settings,
        ),
      );
    }
    return result.report;
  }

  // ---- Pauses -----------------------------------------------------------

  /// Pauses an item from today, through [until] if given and open-ended
  /// otherwise (L2).
  Future<void> pause(Item item, {LocalDate? until}) => _commit(
    _data.copyWith(
      pauses: [
        ..._data.pauses,
        pauseItem(_ctx, item: item, until: until),
      ],
    ),
  );

  /// Pauses each item from today through its end, null for "until
  /// resumed", in one save: Undo after [resumeAll].
  Future<void> pauseAll(Map<Item, LocalDate?> ends) => _commit(
    _data.copyWith(
      pauses: [
        ..._data.pauses,
        for (final MapEntry(key: item, value: until) in ends.entries)
          pauseItem(_ctx, item: item, until: until),
      ],
    ),
  );

  /// Ends the item's pauses that cover today, open-ended or dated: the item
  /// is paused through yesterday. One that started today then covers no day
  /// (L4: an end only moves earlier).
  Future<void> resume(Item item) => resumeAll([item]);

  /// [resume] for several items in one save. Returns how each was paused,
  /// its latest end or null for "until resumed", so Undo can pause it again
  /// as it was with [pauseAll] (QS30). The old rows keep their new end (L4
  /// never moves an end later); Undo adds a pause from today.
  Future<Map<Item, LocalDate?>> resumeAll(List<Item> items) async {
    final ids = {for (final i in items) i.id};
    final ends = <Item, LocalDate?>{};
    for (final item in items) {
      final covering = [
        for (final p in _data.pauses)
          if (p.itemId == item.id && p.covers(today)) p,
      ];
      if (covering.isEmpty) continue;
      ends[item] = covering.any((p) => p.to == null)
          ? null
          : covering.map((p) => p.to!).reduce((a, b) => a.isAfter(b) ? a : b);
    }
    await _commit(
      _data.copyWith(
        pauses: [
          for (final p in _data.pauses)
            ids.contains(p.itemId) && p.covers(today)
                ? resumePause(p, today.addDays(-1))
                : p,
        ],
      ),
    );
    return ends;
  }
}
