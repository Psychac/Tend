import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import 'store.dart';
import 'zones.dart';

class _FnClock implements Clock {
  const _FnClock(this._now);
  final DateTime Function() _now;

  @override
  DateTime now() => _now();
}

/// Holds all of Tend's data and every action on it. Screens only read from
/// here and call these methods; all the rules live in `tend_domain`.
class TendController extends ChangeNotifier {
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
    _lastToday = today;
    _scheduleRollover();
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
  Timer? _ticker;
  LocalDate? _lastToday;

  /// Everything held, as it would be saved. Read only: change it through the
  /// actions below.
  TendBackup get data => _data;

  /// Every item with its versions and events.
  List<Item> get items => _items;

  /// Items that are not archived (L1).
  List<Item> get activeItems => [
    for (final i in _items)
      if (!isArchived(i.events)) i,
  ];
  List<Entry> get entries => _data.entries;
  List<Pause> get pauses => _data.pauses;
  UserSettings get settings => _settings;

  DateTime get now => _clock().toUtc();

  /// Today's tracking date on this device (T1).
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
  bool saveFailed = false;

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

  /// Reads storage. A failed read sets [loadFailed] and blocks writes;
  /// calling it again retries. The read waits for writes already under way,
  /// so it sees them.
  Future<void> load() async {
    TendBackup? filled;
    TendBackup? read;
    try {
      final reading = _writing.then((_) => store.load());
      _writing = reading.then((_) {}, onError: (_) {});
      final data = read = await reading;
      _deviceId = await store.deviceId() ?? _deviceId;
      // What was on screen and not saved is replaced by what is stored.
      _unsavedFrom = null;
      // U6: versions saved before behaviour was stored get it written in,
      // once; saved below so it is not worked out again.
      final next = data.withFrozenBehaviour();
      if (!identical(next, data)) filled = next;
      _setData(next);
      loadFailed = false;
    } catch (_) {
      loadFailed = true;
    }
    _lastToday = today;
    loaded = true;
    notifyListeners();
    if (filled != null) await _write(filled, from: read!);
  }

  void _setData(TendBackup data) {
    _data = data;
    _items = data.assembledItems;
    _settings = SettingRow.toSettings(userId, data.settings);
    _scheduleRollover(); // the day start hour may have changed
  }

  Future<void> retrySave() async {
    if (canWrite) await _write(_data, from: _data);
  }

  /// After a failed save: the state the store last held for sure. The next
  /// save sends the whole change from there, so nothing that failed is
  /// lost. Null while every change is saved.
  TendBackup? _unsavedFrom;

  /// The writes under way, one after another, in the order they were made.
  Future<void> _writing = Future.value();

  /// Writes the change from [from] to [data] (tech spec TX82): the store
  /// applies just that change, so rows it gained meanwhile (a reminder's
  /// Done from a background isolate; sync later) are kept. With
  /// [onlyEntries], just those new entries are added. After a failed save,
  /// the change since the last good one is sent instead.
  Future<void> _write(
    TendBackup data, {
    required TendBackup from,
    List<Entry>? onlyEntries,
  }) {
    final done = _writing.then((_) => _writeNow(data, from, onlyEntries));
    _writing = done;
    return done;
  }

  Future<void> _writeNow(
    TendBackup data,
    TendBackup from,
    List<Entry>? onlyEntries,
  ) async {
    final base = _unsavedFrom ?? from;
    try {
      if (onlyEntries != null && _unsavedFrom == null) {
        if (onlyEntries.isNotEmpty) {
          await store.appendEntries(onlyEntries, data);
        }
      } else {
        await store.save(data, base: base);
      }
      _unsavedFrom = null;
      if (saveFailed) {
        saveFailed = false;
        notifyListeners();
      }
    } catch (_) {
      _unsavedFrom = base;
      saveFailed = true;
      notifyListeners();
    }
  }

  /// Refreshes the screens when the date changes while the app stays open
  /// (TX10): a timer fires at the next day start in the device zone, and
  /// is set again after each turn and whenever the zone or settings change.
  void startClock() {
    _clockStarted = true;
    _scheduleRollover();
  }

  bool _clockStarted = false;

  void _scheduleRollover() {
    if (!_clockStarted) return;
    _ticker?.cancel();
    final now = this.now;
    final turn = nextDayStart(now, timezone, zones, _settings);
    // A second late, so the clock reads the new day when it fires.
    _ticker = Timer(
      turn.difference(now) + const Duration(seconds: 1),
      refresh, // which sets the timer for the turn after
    );
  }

  /// Picks up a new day (the rollover timer, or the app coming back).
  void refresh() {
    final t = today;
    if (t != _lastToday) {
      _lastToday = t;
      notifyListeners();
    }
    // After a sleep the timer may be stale; aim it at the next turn again.
    _scheduleRollover();
  }

  @override
  void dispose() {
    _clockStarted = false;
    _ticker?.cancel();
    super.dispose();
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
    await _write(next, from: from, onlyEntries: onlyEntries);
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
      TendBackup(
        categories: _data.categories,
        tags: _data.tags,
        items: [..._data.items, ...items],
        versions: [..._data.versions, ...versions],
        events: [..._data.events, ...events],
        entries: [..._data.entries, ...added],
        pauses: _data.pauses,
        overrides: _data.overrides,
        reminders: [..._data.reminders, ...reminders],
        settings: _data.settings,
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

  // ---- Reading ----------------------------------------------------------

  /// Everything due now, grouped for Today (DV1).
  List<TodayRow> get todayRows => buildToday(
    items,
    entries: entries,
    today: today,
    pauses: pauses,
    overrides: _data.overrides,
    settings: _settings,
    viewOf: _viewOf,
  );

  /// Today's tiles: everything due now, plus what was done today, shown
  /// done in its part of the day (DV1, DV1a).
  List<TodayRow> get todayTiles => buildToday(
    items,
    entries: entries,
    today: today,
    pauses: pauses,
    overrides: _data.overrides,
    settings: _settings,
    viewOf: _viewOf,
    includeDoneToday: true,
  );

  /// Active items by next due, for Everything.
  List<ItemView> get everything => buildEverything(
    items,
    entries: entries,
    today: today,
    pauses: pauses,
    overrides: _data.overrides,
    settings: _settings,
    viewOf: _viewOf,
  );

  /// Finished one-offs, for Everything's Done filter (UX 3.2).
  List<ItemView> get everythingDone => buildEverything(
    items,
    entries: entries,
    today: today,
    pauses: pauses,
    overrides: _data.overrides,
    settings: _settings,
    viewOf: _viewOf,
    done: true,
  );

  /// Archived items, newest name order, for Everything's Archived filter.
  List<ItemView> get archivedViews =>
      [
        for (final i in items)
          if (isArchived(i.events)) viewFor(i),
      ]..sort(
        (a, b) =>
            a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase()),
      );

  ItemView viewFor(Item item) => _viewOf(item, _entriesOf(item));

  final _views = _ViewCache();

  /// An item's view, reused while nothing it is made from changed (TX9).
  ItemView _viewOf(Item item, List<Entry> itemEntries) => _views.get(
    item,
    itemEntries,
    today: today,
    settingRows: _data.settings,
    settings: _settings,
    pauses: pauses,
    overrides: _data.overrides,
  );

  /// The next dates [view]'s item is due, as evaluation sees them (DV2).
  List<LocalDate> nextDatesOf(ItemView view, {int count = 5}) => nextDates(
    view,
    count: count,
    entries: _entriesOf(view.item),
    pauses: pauses,
    overrides: _data.overrides,
    settings: _settings,
  );

  List<Entry> _entriesOf(Item item) => [
    for (final e in entries)
      if (e.itemId == item.id) e,
  ];

  Item? itemById(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  bool isPaused(Item item) => pauses.any(
    (p) => (p.itemId == null || p.itemId == item.id) && p.covers(today),
  );

  /// The days in the last [days] days on which [item] was done or had
  /// progress.
  Set<LocalDate> doneDays(Item item, {int days = 28}) {
    final from = today.addDays(-(days - 1));
    return {
      for (final e in EntryLog(_entriesOf(item)).effective)
        if ((e.op == EntryOp.complete && e.subItemId == null) ||
            ((e.op == EntryOp.add || e.op == EntryOp.set) &&
                (e.amount ?? 0) > 0))
          if (!e.occurredOn.isBefore(from)) e.occurredOn,
    };
  }

  /// The next dates [schedule] would be due, for the live preview while
  /// adding or editing (UX 3.3). Empty if the definition is not valid yet.
  List<LocalDate> previewDates(
    Schedule schedule, {
    List<Track>? tracks,
    int count = 4,
  }) {
    final r = createItem(
      _ctx,
      name: 'preview',
      schedule: schedule,
      tracks: tracks,
    );
    if (!r.ok) return const [];
    final n = r.require;
    final draft = _withVersions(n.item, [n.version]);
    return nextDates(
      buildItemView(
        draft,
        entries: const [],
        today: today,
        settings: _settings,
      ),
      count: count,
      settings: _settings,
    );
  }

  /// All data as export JSON (XP1).
  String exportJson() =>
      const JsonEncoder.withIndent('  ')
          .convert(exportData(_data, exportedAt: now));

  /// One item's export (UX 3.2): the item with its versions, events,
  /// history, pauses, moved dates, reminders, and its category and tags.
  /// It imports like any export, adding only what is new.
  String exportItemJson(Item item) {
    final id = item.id;
    final d = _data;
    final row = d.items.firstWhere((i) => i.id == id);
    final part = TendBackup(
      categories: [
        for (final k in d.categories)
          if (k.id == row.categoryId) k,
      ],
      tags: [
        for (final t in d.tags)
          if (row.tags.contains(t.id)) t,
      ],
      items: [row],
      versions: [
        for (final v in d.versions)
          if (v.itemId == id) v,
      ],
      events: [
        for (final e in d.events)
          if (e.itemId == id) e,
      ],
      entries: [
        for (final e in d.entries)
          if (e.itemId == id) e,
      ],
      pauses: [
        for (final p in d.pauses)
          if (p.itemId == id) p,
      ],
      overrides: [
        for (final o in d.overrides)
          if (o.itemId == id) o,
      ],
      reminders: [
        for (final r in d.reminders)
          if (r.itemId == id) r,
      ],
    );
    return const JsonEncoder.withIndent('  ')
        .convert(exportData(part, exportedAt: now));
  }

  // ---- Items ------------------------------------------------------------

  static Item _withVersions(Item i, List<ItemVersion> versions) =>
      i.copyWith(versions: versions);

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
  }) async {
    final r = createItem(
      _ctx,
      name: name,
      schedule: schedule,
      tracks: tracks,
      policy: policy,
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
    defaultTime: _settings.defaultReminderTime,
  );

  /// What the item's reminders are, as the add screen shows them.
  ReminderChoice reminderChoiceFor(Item item) =>
      ReminderChoice.of(_data.reminders.where((r) => r.itemId == item.id));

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
  }) async {
    final item = itemById(given.id) ?? given;
    // V3b: one waiting to start is the one the edit screen showed.
    final current = editedVersion(item, today);
    // U6: compare the policy as it would be saved, behaviour written in.
    final wouldSave = policy == null
        ? null
        : frozenVersion(
            item.structure,
            ItemVersion(
              id: 'draft',
              itemId: item.id,
              effectiveFrom: today,
              tracks: tracks ?? current.tracks,
              schedule: schedule,
              policy: policy,
              createdAt: now,
              createdBy: userId,
            ),
          ).policy;
    // V4: compare the tracks as they would be saved, with the current ids.
    final aligned = tracks == null
        ? null
        : alignTracks(current.tracks, tracks, () => 'new');
    final changed =
        jsonEncode(schedule.toJson()) !=
            jsonEncode(current.schedule.toJson()) ||
        (aligned != null &&
            jsonEncode([for (final t in aligned) t.toJson()]) !=
                jsonEncode([for (final t in current.tracks) t.toJson()])) ||
        (wouldSave != null &&
            jsonEncode(wouldSave.toJson()) !=
                jsonEncode(current.policy.toJson()));

    ItemVersion? version;
    if (changed) {
      final r = editVersion(
        _ctx,
        item,
        schedule: schedule,
        tracks: tracks,
        policy: policy,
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
    // over; an anytime item with none that now has times gets the usual
    // one. Reminders turned off on a timed item stay off.
    final was = reminderChoiceFor(item);
    final choice =
        reminder ??
        (!was.on && version != null && current.schedule.slots.isEmpty
            ? ReminderChoice.defaultFor(schedule)
            : was);
    final remake = version != null || choice != was;
    final newReminders = remake
        ? _remindersFor(renamed, version ?? current, choice)
        : const <Reminder>[];

    await _commit(
      TendBackup(
        categories: _data.categories,
        tags: _data.tags,
        items: [for (final i in _data.items) i.id == item.id ? renamed : i],
        versions: [..._data.versions, ?version],
        events: _data.events,
        entries: _data.entries,
        pauses: _data.pauses,
        overrides: _data.overrides,
        reminders: !remake
            ? _data.reminders
            : [
                for (final r in _data.reminders)
                  if (!(r.itemId == item.id && isChosenReminder(r.rule))) r,
                ...newReminders,
              ],
        settings: _data.settings,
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
  Future<Entry?> markDone(ItemView view, {String? slot, num? amount}) async {
    view = _fresh(view);
    // E8: a double tap is one tap. A second tap on the same row within
    // [doubleTapWindow] writes nothing; a deliberate second "+1" a moment
    // later still counts.
    final row =
        '${view.item.id}|${view.current?.occurrence.key.toIso()}|${slot ?? ''}';
    final last = _lastTap[row];
    final at = now;
    if (amount == null &&
        last != null &&
        at.difference(last) < doubleTapWindow) {
      return null;
    }
    _lastTap[row] = at;
    final r = _markDone(view, slot: slot, amount: amount);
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
    final r = markDoneCore(
      _ctx,
      view,
      itemEntries: _entriesOf(view.item),
      occurrence: occurrence,
      amount: amount,
      onDate: date,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// Why [markDoneOn] wrote nothing for [date], in words fit to show.
  String whyNotLoggedOn(ItemView view, LocalDate date) {
    if (date.isAfter(today)) return 'That day hasn’t come yet.';
    final start = view.item.versions
        .map((v) => v.effectiveFrom)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    if (date.isBefore(start)) return 'That day is before this started.';
    if (!view.periods.any((p) => p.occurrence.contains(date))) {
      return 'It wasn’t due that day.';
    }
    return 'Couldn’t log that day.';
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

  WriteResult<Entry> _markDone(ItemView view, {String? slot, num? amount}) =>
      markDoneCore(
        _ctx,
        view,
        itemEntries: _entriesOf(view.item),
        slot: slot,
        amount: amount,
      );

  Future<Entry?> skip(ItemView view) async {
    view = _fresh(view);
    final r = skipOccurrence(_ctx, view, itemEntries: _entriesOf(view.item));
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
      itemEntries: _entriesOf(view.item),
      minutes: minutes,
      occurrence: o,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// The entry that makes [item] done today, the one "tap to undo" takes
  /// back (DV1a); null if it is not done today.
  Entry? doneToday(Item item) => doneTodayEntry(_entriesOf(item), today);

  /// Days in the last [days] on which a pause covered [item].
  Set<LocalDate> pausedDays(Item item, {int days = 35}) => {
    for (var i = 0; i < days; i++)
      if (pauses.any(
        (p) =>
            (p.itemId == null || p.itemId == item.id) &&
            p.covers(today.addDays(-i)),
      ))
        today.addDays(-i),
  };

  /// Undo: retracts [entry] with a `void` entry. Nothing is deleted (E5).
  Future<void> undo(Entry entry) async {
    final item = itemById(entry.itemId);
    if (item == null) return;
    final r = undoEntry(
      _ctx,
      viewFor(item),
      itemEntries: _entriesOf(item),
      entryId: entry.id,
    );
    if (r.ok) await _append(entries: [r.require]);
  }

  /// The pause that covers [item] today, or null. An open-ended one wins,
  /// since it says the most about when the item comes back.
  Pause? coveringPause(Item item) {
    Pause? best;
    for (final p in pauses) {
      if ((p.itemId == null || p.itemId == item.id) && p.covers(today)) {
        if (best == null || (best.to != null && p.to == null)) best = p;
      }
    }
    return best;
  }

  /// Active items that are paused today.
  List<Item> get pausedItems => [
    for (final i in activeItems)
      if (isPaused(i)) i,
  ];

  // ---- Settings ---------------------------------------------------------

  /// Saves user settings. They affect the future only (T2): stored entry
  /// dates are never re-bucketed.
  Future<void> saveSettings(UserSettings next) {
    if (next.weekStart != _settings.weekStart) {
      // Dated, so past weeks keep their start and this one stretches (T2).
      next = _settings
          .withWeekStart(next.weekStart, today)
          .copyWith(
            homeTimezone: next.homeTimezone,
            dayStartHour: next.dayStartHour,
            futureTolerance: next.futureTolerance,
            oneOffLeadDays: next.oneOffLeadDays,
            defaultReminderTime: next.defaultReminderTime,
          );
    }
    final rows = SettingRow.of(userId, next, now);
    return _commit(
      TendBackup(
        categories: _data.categories,
        tags: _data.tags,
        items: _data.items,
        versions: _data.versions,
        events: _data.events,
        entries: _data.entries,
        pauses: _data.pauses,
        overrides: _data.overrides,
        reminders: _data.reminders,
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
    TendBackup(
      categories: _data.categories,
      tags: _data.tags,
      items: _data.items,
      versions: _data.versions,
      events: _data.events,
      entries: _data.entries,
      pauses: [
        ..._data.pauses,
        pauseItem(_ctx, item: item, until: until),
      ],
      overrides: _data.overrides,
      reminders: _data.reminders,
      settings: _data.settings,
    ),
  );

  /// Ends the item's pauses that cover today, open-ended or dated: the item
  /// is paused through yesterday. One that started today then covers no day
  /// (L4: an end only moves earlier).
  Future<void> resume(Item item) => _commit(
    TendBackup(
      categories: _data.categories,
      tags: _data.tags,
      items: _data.items,
      versions: _data.versions,
      events: _data.events,
      entries: _data.entries,
      pauses: [
        for (final p in _data.pauses)
          p.itemId == item.id && p.covers(today)
              ? resumePause(p, today.addDays(-1))
              : p,
      ],
      overrides: _data.overrides,
      reminders: _data.reminders,
      settings: _data.settings,
    ),
  );
}

/// The domain's `markDone` write. The controller has a method of the same
/// name, so it calls the domain function through this.
WriteResult<Entry> markDoneCore(
  WriteContext ctx,
  ItemView view, {
  required Iterable<Entry> itemEntries,
  Occurrence? occurrence,
  LocalDate? onDate,
  String? slot,
  num? amount,
}) => markDone(
  ctx,
  view,
  itemEntries: itemEntries,
  occurrence: occurrence,
  onDate: onDate,
  slot: slot,
  amount: amount,
);

/// Item views kept between recomputes (TX9). A write touches one item, so
/// Today and Everything rebuild only the views whose item or entries changed;
/// the rest are reused. Everything is dropped when the day, settings, pauses
/// or overrides change, since those reach every item.
class _ViewCache {
  final _views = <String, (String, ItemView)>{};
  Object? _context;

  ItemView get(
    Item item,
    List<Entry> itemEntries, {
    required LocalDate today,
    required List<SettingRow> settingRows,
    required UserSettings settings,
    required List<Pause> pauses,
    required List<OccurrenceOverride> overrides,
  }) {
    final context = _Context(today, settingRows, pauses, overrides);
    if (context != _context) {
      _views.clear();
      _context = context;
    }
    final key = _fingerprint(item, itemEntries);
    final kept = _views[item.id];
    if (kept != null && kept.$1 == key) return kept.$2;
    final view = buildItemView(
      item,
      entries: itemEntries,
      today: today,
      pauses: pauses,
      overrides: overrides,
      settings: settings,
    );
    _views[item.id] = (key, view);
    return view;
  }

  /// Changes whenever anything the view is made from changes. Entries are
  /// append-only, so their count and last id are enough.
  static String _fingerprint(Item item, List<Entry> entries) => [
    jsonEncode(item.toRow()),
    item.tags.join(","),
    for (final v in item.versions) v.id,
    for (final e in item.events) e.id,
    entries.length,
    entries.isEmpty ? '' : entries.last.id,
  ].join('|');
}

/// What every view depends on: the same lists (by identity) and day.
class _Context {
  _Context(this.today, this.settingRows, this.pauses, this.overrides);
  final LocalDate today;
  final List<SettingRow> settingRows;
  final List<Pause> pauses;
  final List<OccurrenceOverride> overrides;

  @override
  bool operator ==(Object other) =>
      other is _Context &&
      other.today == today &&
      identical(other.settingRows, settingRows) &&
      identical(other.pauses, pauses) &&
      identical(other.overrides, overrides);

  @override
  int get hashCode => today.hashCode;
}
