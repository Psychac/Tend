import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';

import 'view_cache.dart';

/// What the reads look at: the controller's current data and clock.
abstract interface class ReadSource {
  TendBackup get data;
  List<Item> get items;
  UserSettings get settings;
  LocalDate get today;
  DateTime get now;

  /// Who is asking and when, for reads that check a draft as a write would.
  WriteContext get writeContext;
}

/// Every question the screens ask of the data. Nothing here writes; the
/// rules themselves live in `tend_domain`.
class TendReads {
  TendReads(this._source);

  final ReadSource _source;
  final _views = ViewCache();

  TendBackup get _data => _source.data;
  List<Item> get _items => _source.items;
  UserSettings get _settings => _source.settings;
  LocalDate get _today => _source.today;
  List<Entry> get _entries => _data.entries;
  List<Pause> get _pauses => _data.pauses;

  /// The derived lists built for the current data, settings and day, reused
  /// while none of them changed (QS57). The controller replaces each of
  /// these on any change, so comparing identity is enough and costs nothing.
  final _memo = <String, (List<Object>, Object)>{};

  T _memoised<T extends Object>(String key, T Function() build) {
    final inputs = <Object>[_data, _items, _settings, _today];
    final hit = _memo[key];
    if (hit != null && _same(hit.$1, inputs)) return hit.$2 as T;
    final value = build();
    _memo[key] = (inputs, value);
    return value;
  }

  static bool _same(List<Object> a, List<Object> b) {
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i]) && a[i] != b[i]) return false;
    }
    return true;
  }

  /// Items that are not archived (L1).
  List<Item> get activeItems => _memoised(
    'activeItems',
    () => [
      for (final i in _items)
        if (!isArchived(i.events)) i,
    ],
  );

  /// Everything due now, grouped for Today (DV1).
  List<TodayRow> get todayRows => _memoised(
    'todayRows',
    () => buildToday(
      _items,
      entries: _entries,
      today: _today,
      pauses: _pauses,
      overrides: _data.overrides,
      settings: _settings,
      viewOf: _viewOf,
    ),
  );

  /// Today's tiles: everything due now, plus what was done today, shown
  /// done in its part of the day (DV1, DV1a).
  List<TodayRow> get todayTiles => _memoised(
    'todayTiles',
    () => buildToday(
      _items,
      entries: _entries,
      today: _today,
      pauses: _pauses,
      overrides: _data.overrides,
      settings: _settings,
      viewOf: _viewOf,
      includeDoneToday: true,
    ),
  );

  /// Active items by next due, for Everything.
  List<ItemView> get everything => _memoised(
    'everything',
    () => buildEverything(
      _items,
      entries: _entries,
      today: _today,
      pauses: _pauses,
      overrides: _data.overrides,
      settings: _settings,
      viewOf: _viewOf,
    ),
  );

  /// Finished one-offs, for Everything's Done filter (UX 3.2).
  List<ItemView> get everythingDone => _memoised(
    'everythingDone',
    () => buildEverything(
      _items,
      entries: _entries,
      today: _today,
      pauses: _pauses,
      overrides: _data.overrides,
      settings: _settings,
      viewOf: _viewOf,
      done: true,
    ),
  );

  /// Archived items, newest name order, for Everything's Archived filter.
  List<ItemView> get archivedViews => _memoised(
    'archivedViews',
    () => [
      for (final i in _items)
        if (isArchived(i.events)) viewFor(i),
    ]..sort((a, b) => compareNames(a.item.name, b.item.name)),
  );

  ItemView viewFor(Item item) => _viewOf(item, entriesOf(item));

  /// An item's view, reused while nothing it is made from changed (TX9).
  ItemView _viewOf(Item item, List<Entry> itemEntries) => _views.get(
    item,
    itemEntries,
    today: _today,
    settingRows: _data.settings,
    settings: _settings,
    pauses: _pauses,
    overrides: _data.overrides,
  );

  /// The next dates [view]'s item is due, as evaluation sees them (DV2).
  List<LocalDate> nextDatesOf(ItemView view, {int count = 5}) => nextDates(
    view,
    count: count,
    pauses: _pauses,
    overrides: _data.overrides,
    settings: _settings,
  );

  /// [item]'s entries, oldest first.
  List<Entry> entriesOf(Item item) {
    final all = _entries;
    if (!identical(all, _indexed)) {
      // The controller replaces the list on every change, so the index is
      // rebuilt once per change rather than scanned once per item (QS14).
      _byItem = {
        for (final MapEntry(:key, :value) in entriesByItem(all).entries)
          key: List.unmodifiable(value),
      };
      _indexed = all;
    }
    return _byItem[item.id] ?? const [];
  }

  List<Entry>? _indexed;
  Map<String, List<Entry>> _byItem = const {};

  Item? itemById(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// The days in the last [days] days on which [item] was done or had
  /// progress; every such day when [days] is null.
  Set<LocalDate> doneDays(Item item, {int? days = 28}) {
    final from = days == null ? null : _today.addDays(-(days - 1));
    return {
      for (final e in EntryLog(entriesOf(item)).effective)
        if (countsAsDone(e) && (from == null || !e.occurredOn.isBefore(from)))
          e.occurredOn,
    };
  }

  /// The entry that makes [item] done today, the one "tap to undo" takes
  /// back (DV1a); null if it is not done today.
  Entry? doneToday(Item item) => doneTodayEntry(entriesOf(item), _today);

  /// The next dates [schedule] would be due, for the live preview while
  /// adding or editing (UX 3.3). Empty if the definition is not valid yet.
  /// [ctx] is only used to build a draft item; nothing is written.
  /// The next dates [schedule] would be due, for the live preview while
  /// adding or editing (UX 3.3). Empty if the definition is not valid yet.
  List<LocalDate> previewDates(
    Schedule schedule, {
    List<Track>? tracks,
    int count = 4,
  }) {
    final ctx = _source.writeContext;
    // Asked on every rebuild of the add screen, a keystroke in the name
    // included: worked out again only when what it depends on changed (QS57).
    final key = jsonEncode([
      schedule.toJson(),
      [for (final t in tracks ?? const <Track>[]) t.toJson()],
      count,
      _today.toIso(),
      _settings.toKeyValues(),
    ]);
    final hit = _preview;
    if (hit != null && hit.$1 == key) return hit.$2;
    final dates = _previewDates(ctx, schedule, tracks: tracks, count: count);
    _preview = (key, dates);
    return dates;
  }

  (String, List<LocalDate>)? _preview;

  List<LocalDate> _previewDates(
    WriteContext ctx,
    Schedule schedule, {
    List<Track>? tracks,
    required int count,
  }) {
    final r = createItem(
      ctx,
      name: 'preview',
      schedule: schedule,
      tracks: tracks,
    );
    if (!r.ok) return const [];
    final n = r.require;
    final draft = n.item.copyWith(versions: [n.version]);
    return nextDates(
      buildItemView(
        draft,
        entries: const [],
        today: _today,
        settings: _settings,
      ),
      count: count,
      settings: _settings,
    );
  }

  /// What the item's reminders are, as the add screen shows them.
  ReminderChoice reminderChoiceFor(Item item) =>
      ReminderChoice.of(_data.reminders.where((r) => r.itemId == item.id));

  // ---- Pauses -----------------------------------------------------------

  bool isPaused(Item item) =>
      pausesCovering(_pauses, item.id, _today).isNotEmpty;

  /// What [day] is for [item] on a calendar, given the days [done] (QS74).
  DayState dayState(Item item, LocalDate day, Set<LocalDate> done) =>
      dayStateOf(
        day,
        itemId: item.id,
        today: _today,
        firstStart: item.firstStart,
        done: done,
        pauses: _pauses,
      );

  /// The day a dated pause covering today gives [item] back: the day after
  /// its last paused day (`Pause.covers` is inclusive). Null when it is not
  /// paused or paused until resumed. Screens show this, never the end
  /// itself (QS29).
  LocalDate? backOn(Item item) => coveringPause(item)?.to?.addDays(1);

  /// Why a log for [date] wrote nothing; the screen words it.
  NotLoggable whyNotLoggable(ItemView view, LocalDate date) =>
      notLoggableReason(view, date, _today);

  /// How long a Snooze on reminder [reminderId] lasts: its own snooze, or
  /// the setting (RM3, QS54).
  int snoozeMinutesOf(String? reminderId) => snoozeMinutesFor(
    _data.reminders.where((r) => r.id == reminderId).firstOrNull,
    _settings,
  );

  /// The pause that covers [item] today, or null. An open-ended one wins,
  /// since it says the most about when the item comes back.
  Pause? coveringPause(Item item) {
    Pause? best;
    for (final p in pausesCovering(_pauses, item.id, _today)) {
      if (best == null || (best.to != null && p.to == null)) best = p;
    }
    return best;
  }

  /// Active items that are paused today.
  List<Item> get pausedItems => [
    for (final i in activeItems)
      if (isPaused(i)) i,
  ];

  // ---- Export (XP1) -----------------------------------------------------

  /// All data as export JSON (XP1).
  String exportJson() => _encode(_data);

  /// One item's export (UX 3.2): the item with its versions, events,
  /// history, pauses, moved dates, reminders, and its category and tags.
  /// It imports like any export, adding only what is new.
  String exportItemJson(Item item) {
    final id = item.id;
    final d = _data;
    final row = d.items.firstWhere((i) => i.id == id);
    return _encode(
      TendBackup(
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
      ),
    );
  }

  String _encode(TendBackup data) =>
      const JsonEncoder.withIndent('  ')
          .convert(exportData(data, exportedAt: _source.now));
}
