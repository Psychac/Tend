import 'dart:convert';

import 'package:tend_domain/tend_domain.dart' as domain show turnsOf;
import 'package:tend_domain/tend_domain.dart' hide turnsOf;

import 'view_cache.dart';

/// What the reads look at: the controller's current data and clock.
abstract interface class ReadSource {
  TendBackup get data;
  List<Item> get items;
  UserSettings get settings;
  LocalDate get today;
  DateTime get now;

  /// The person's entries plus other members' on shared items (SC1): what
  /// results are worked out from.
  List<Entry> get judgedEntries;

  /// Who is and was on the Shared items (12.2), for whose turn it is (SO3).
  List<ItemMember> get itemMembers;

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
  List<Entry> get _entries => _source.judgedEntries;
  List<Pause> get _pauses => _data.pauses;

  /// The derived lists built for the current data, settings and day, reused
  /// while none of them changed (QS57). The controller replaces each of
  /// these on any change, so comparing identity is enough and costs nothing.
  final _memo = <String, (List<Object>, Object)>{};

  T _memoised<T extends Object>(String key, T Function() build) {
    final inputs = <Object>[_data, _items, _settings, _today, _entries];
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

  /// The limits with a day, week or month to ask about (AV5): just ended,
  /// with nothing logged. By name.
  List<ItemView> get limitQuestions => _memoised(
    'limitQuestions',
    () => [
      for (final i in activeItems)
        if (!isPaused(i))
          if (viewFor(i) case final v when limitQuestionOf(v) != null) v,
    ]..sort((a, b) => compareNames(a.item.name, b.item.name)),
  );

  /// The person's last use or slip today on [view]'s item, which "Take back
  /// the last one" undoes; null if there is none.
  Entry? lastUseToday(ItemView view) => lastUseOn(view, _today);

  /// The same for [day].
  Entry? lastUseOn(ItemView view, LocalDate day) {
    final me = _source.writeContext.userId;
    return view.log.effective
        .where((e) => isUse(e) && e.userId == me && e.occurredOn == day)
        .lastOrNull;
  }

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

  /// Archived items by name, for Everything's Done and archived section.
  List<ItemView> get archivedViews => _memoised(
    'archivedViews',
    () => [
      for (final i in _items)
        if (isArchived(i.events)) viewFor(i),
    ]..sort((a, b) => compareNames(a.item.name, b.item.name)),
  );

  /// Whose turn [view]'s item is (SO3); null when nobody takes turns on it.
  /// Kept until what it is worked out from changes.
  Turns? turnsOf(ItemView view) {
    if (!takesTurns(view.item)) return null;
    final members = _source.itemMembers;
    final hit = _turns[view.item.id];
    if (hit != null &&
        identical(hit.$1, view.item) &&
        identical(hit.$2, view.periods) &&
        identical(hit.$3, members)) {
      return hit.$4;
    }
    final turns = domain.turnsOf(view, members);
    _turns[view.item.id] = (view.item, view.periods, members, turns);
    return turns;
  }

  final _turns =
      <String, (Item, List<EvaluatedPeriod>, List<ItemMember>, Turns?)>{};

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
  List<ComingUpDate> nextDatesOf(ItemView view, {int count = 5}) => comingUp(
    view,
    count: count,
    pauses: _pauses,
    overrides: _data.overrides,
    settings: _settings,
  );

  /// [item]'s entries, oldest first: on a shared item, every member's.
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
    if (isAvoided(item)) return const {}; // AV5: a use is not a completion
    final list = entriesOf(item);
    // Folded once per item's entries list, which is replaced on change, not
    // on every call: Log a day asks on each tap of a day (QS100).
    final all = _doneDays[list] ??= Set.unmodifiable({
      for (final e in EntryLog(list).effective)
        if (countsAsDone(e)) e.occurredOn,
    });
    if (days == null) return all;
    final from = _today.addDays(-(days - 1));
    return {
      for (final d in all)
        if (!d.isBefore(from)) d,
    };
  }

  static final _doneDays = Expando<Set<LocalDate>>('done days');

  /// The entry that makes [item] done today, the one "tap to undo" takes
  /// back (DV1a); null if it is not done today.
  /// Only the person's own: another member's entry cannot be undone (SY3).
  Entry? doneToday(Item item) {
    if (isAvoided(item)) return null; // AV5
    final me = _source.writeContext.userId;
    return doneTodayEntry([
      for (final e in entriesOf(item))
        if (e.userId == me) e,
    ], _today);
  }

  /// Whether there is anything left to do of [o], one of [view]'s: of its
  /// time of day [slot] when it has one. A limit always takes one more.
  bool isToDo(ItemView view, Occurrence? o, {String? slot}) {
    if (o == null || isAvoided(view.item)) return true;
    final p = view.periods.where((p) => p.occurrence.key == o.key).lastOrNull;
    if (p == null) return true;
    if (p.result.state == PeriodState.completed) return false;
    if (slot == null || !p.occurrence.slots.contains(slot)) return true;
    final open = openSlotsOf(
      view.item,
      profileOf(view.item, view.version),
      p,
      EntryLog(entriesOf(view.item)),
    );
    return open.isEmpty || open.contains(slot);
  }

  /// The entry that makes [item] done today, whoever wrote it.
  Entry? doneTodayByAnyone(Item item) =>
      isAvoided(item) ? null : doneTodayEntry(entriesOf(item), _today);

  /// The next dates [schedule] would be due, for the live preview while
  /// adding or editing (UX 3.3). Empty if the definition is not valid yet.
  /// [ctx] is only used to build a draft item; nothing is written.
  /// The next dates [schedule] would be due, for the live preview while
  /// adding or editing (UX 3.3). Empty if the definition is not valid yet.
  List<ComingUpDate> previewDates(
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

  (String, List<ComingUpDate>)? _preview;

  List<ComingUpDate> _previewDates(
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
    return comingUp(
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

  /// What [day] is for [item] on a calendar, given the days [done] and those
  /// only [partly] done (QS74).
  DayState dayState(
    Item item,
    LocalDate day,
    Set<LocalDate> done, {
    Map<LocalDate, num> partly = const {},
  }) => dayStateOf(
    day,
    itemId: item.id,
    today: _today,
    firstStart: item.firstStart,
    done: done,
    partly: partly.keys,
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

  /// All data as export JSON (XP1). Of the settings held only the person's
  /// own: another's week start (SC1a) is not theirs to keep.
  String exportJson() {
    final me = _source.writeContext.userId;
    return _encode(
      _data.copyWith(
        settings: [
          for (final r in _data.settings)
            if (r.userId == me) r,
        ],
      ),
    );
  }

  /// One item's export (UX 3.2): the item with its versions, events,
  /// history, pauses, moved dates, reminders, and its category and tags.
  /// It imports like any export, adding only what is new.
  String exportItemJson(Item item) => _encode(_data.forItem(item.id));

  String _encode(TendBackup data) =>
      const JsonEncoder.withIndent('  ')
          .convert(exportData(data, exportedAt: _source.now));
}
