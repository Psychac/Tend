import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tend_domain/tend_domain.dart'
    as domain
    show markDone, changeRhythm, changeTarget, sayNone, setNextUp;
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import '../data/store.dart';
import '../platform/zones.dart';
import 'day_clock.dart';
import 'item_draft.dart';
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
  List<Entry> _others = const [];
  List<Entry> _judged = const [];
  List<ItemMember> _members = const [];
  UserSettings _settings = UserSettings();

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

  /// Other people's shared entries, as sync received them (TX71). Never in
  /// [data], so never saved or exported as the person's own.
  List<Entry> get othersEntries => _others;

  /// What results are worked out from (SC1): the person's own entries plus
  /// other members' on shared items. The same list as `data.entries` when
  /// nothing is shared.
  @override
  List<Entry> get judgedEntries => _judged;

  @override
  List<ItemMember> get itemMembers => _members;

  @override
  UserSettings get settings => _settings;

  @override
  DateTime get now => _clock().toUtc();

  /// Today's tracking date on this device (T1).
  @override
  LocalDate get today => occurredOnFor(now, timezone, zones, _settings);

  /// What the clock on the wall reads, in minutes after today's midnight:
  /// past 1440 while the day goes on after the next one (T1).
  int get minutesNow => wallClockAt(
    now,
    timezone,
    zones,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inMinutes;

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
      // Everything is read before that is asked, so no tap falls in between
      // (RV5).
      TendBackup? data;
      var others = _others;
      var members = _members;
      for (var tries = 0; tries < 3 && data == null; tries++) {
        final before = _data;
        final got = await _writes.read();
        _deviceId = await store.deviceId() ?? _deviceId;
        others = await store.othersEntries();
        members = await store.itemMembers();
        if (identical(_data, before)) data = got;
      }
      if (data == null) {
        _day.markSeen();
        return;
      }
      read = data;
      _others = others;
      _members = members;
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

  /// Takes [data] as what is held. Items and settings are worked out again
  /// only from tables that changed, and items that did not change keep
  /// their objects, so a tap does not rebuild every item (QS96).
  void _setData(TendBackup data) {
    final before = _data;
    _data = data;
    if (!identical(data.items, before.items) ||
        !identical(data.versions, before.versions) ||
        !identical(data.events, before.events)) {
      _items = data.assembledItemsKeeping(before, _items);
    }
    if (!identical(data.settings, before.settings) || _settingsUser != userId) {
      _settings = SettingRow.toSettings(userId, data.settings);
      _settingsUser = userId;
      _day.reschedule(); // the day start hour may have changed
    }
    _judged = entriesToJudge(_items, data.entries, _others);
  }

  /// Whose rows [_settings] were read for.
  String? _settingsUser;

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
    // A table nothing is added to keeps its list, so what is worked out
    // from it is kept too (QS96).
    List<T> plus<T>(List<T> held, List<T> more) =>
        more.isEmpty ? held : [...held, ...more];
    final allEntries = plus(_data.entries, added);
    if (added.isNotEmpty && identical(_keysFor, _data.entries)) {
      // The key set follows the append instead of being built again.
      _keys.addAll(added.map((e) => e.idempotencyKey));
      _keysFor = allEntries;
    }
    return _commit(
      _data.copyWith(
        items: plus(_data.items, items),
        versions: plus(_data.versions, versions),
        events: plus(_data.events, events),
        entries: allEntries,
        reminders: plus(_data.reminders, reminders),
      ),
      onlyEntries: onlyEntries ? added : null,
    );
  }

  /// [entries] without any whose idempotency key is already stored (E8,
  /// TX32): writing the same thing twice, such as a retried notification
  /// Done, adds it once.
  List<Entry> _newEntries(List<Entry> entries) {
    final held = _entryKeys;
    final seen = <String>{};
    return [
      for (final e in entries)
        if (!held.contains(e.idempotencyKey) && seen.add(e.idempotencyKey)) e,
    ];
  }

  /// The idempotency keys of the stored entries: built once per entries
  /// list and kept up to date by appends, not built on every tap (QS98).
  Set<String> get _entryKeys {
    if (!identical(_keysFor, _data.entries)) {
      _keys = {for (final e in _data.entries) e.idempotencyKey};
      _keysFor = _data.entries;
    }
    return _keys;
  }

  Set<String> _keys = {};
  List<Entry>? _keysFor;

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

  // ---- Reading ------------------------------------------------------------

  /// Every question the screens ask of the data (QS80): `c.reads.everything`,
  /// `c.reads.viewFor(item)` and so on. Nothing there writes.
  late final TendReads reads = TendReads(this);

  @override
  WriteContext get writeContext => _ctx;

  // ---- Items ------------------------------------------------------------

  /// The colours of the active items, so a new item without a preset takes
  /// the least-used one (AP2).
  Iterable<String> get _coloursInUse => reads.activeItems.map((i) => i.colour);

  /// What was typed on Add and not added yet: closing it by accident loses
  /// nothing, until the app itself is closed.
  ItemDraft? unfinishedAdd;

  /// Whether a phrase of the Add sentence was tapped, so the line that says
  /// they can be is not needed again.
  bool sentenceTapped = false;

  /// Adds a ready-made item (11.2) in one tap.
  Future<Item> addFromPreset(Preset preset) async {
    final n = createFromPreset(_ctx, preset).require;
    await _saveNew(n);
    return reads.itemById(n.item.id)!;
  }

  /// Creates an item from the add screen. Returns null if the definition was
  /// refused (the screen already prevents the usual causes). [startedOn] is
  /// an earlier first day, for something already stopped (AV1). [lastDoneOn]
  /// is when a chore was last done: it starts then, with that done (CH1a).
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
    LocalDate? startedOn,
    LocalDate? lastDoneOn,
    String? notes,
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
      startedOn: startedOn ?? lastDoneOn,
      notes: _noteText(notes),
    );
    if (!r.ok) return null;
    await _saveNew(r.require, reminder: reminder);
    final item = reads.itemById(r.require.item.id);
    if (item != null && lastDoneOn != null) {
      final view = reads.viewFor(item);
      final track = mainTrack(view.version);
      await markDoneOn(
        view,
        lastDoneOn,
        // Done is done: all of it, for something counted.
        amount: track == null || track.measurement.type == MeasureType.boolean
            ? null
            : track.target?.value,
      );
    }
    return item == null ? null : reads.itemById(item.id);
  }

  /// [notes] to save with an item; null when there is nothing in them.
  static String? _noteText(String? notes) =>
      notes == null || notes.trim().isEmpty ? null : notes.trim();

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
    ReminderChoice choice, {
    Iterable<Reminder> had = const [],
  }) => remindersFor(
    item,
    version,
    choice,
    newId: () => _uuid.v4(),
    now: now,
    had: had,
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
    String? notes,
  }) async {
    final item = reads.itemById(given.id) ?? given;
    // V3b: one waiting to start is the one the edit screen showed.
    final current = editedVersion(item, today);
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
        effectiveFrom: current.effectiveFrom.isAfter(today)
            ? null
            : listEditFrom(
                reads.viewFor(item),
                schedule: schedule,
                tracks: tracks,
              ),
      );
      if (!r.ok) return false;
      version = r.require;
    }

    // The row without its versions and events, as the store keeps it;
    // colour and icon are presentational, so they replace the row (AP1).
    final renamed = item.copyWith(
      name: name.trim().isEmpty ? item.name : name.trim(),
      colour: colour,
      notes: notes == null ? null : () => _noteText(notes),
      icon: icon,
      versions: const [],
      events: const [],
    );
    // Reminders are made again when the person changed them, or when the
    // times they hang on changed. With no new choice, the old one carries
    // over (10.1). Those that come out the same are kept (RM6).
    final was = reads.reminderChoiceFor(item);
    final choice =
        reminder ??
        carriedReminder(
          was,
          hadTimes: current.schedule.slots.isNotEmpty,
          schedule: schedule,
        );
    final remake = version != null || choice != was;
    final newReminders = remake
        ? _remindersFor(
            renamed,
            version ?? current,
            choice,
            had: _data.reminders.where((r) => r.itemId == item.id),
          )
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

  /// Accepts an offer for [item]'s target (DV4a, DV4c): it asks for [to] from
  /// [startsOn]. Returns what takes it back, or null if it was refused.
  Future<Future<void> Function()?> changeTarget(
    Item item, {
    required Track to,
    required LocalDate startsOn,
  }) async {
    Future<ItemVersion?> save(Track track) async {
      final fresh = reads.itemById(item.id);
      if (fresh == null) return null;
      final r = domain.changeTarget(_ctx, fresh, to: track, startsOn: startsOn);
      if (!r.ok) return null;
      await _append(versions: [r.require]);
      return r.require;
    }

    final was = mainTrack(currentVersion(item, today));
    if (was == null || await save(to) == null) return null;
    return () => save(was);
  }

  /// "Not now" to more of [item]'s target, or with [easier] to less (DV4a,
  /// DV4c): the count towards the next offer starts again after today.
  /// [never] stops asking for good. Returns what takes it back.
  Future<Future<void> Function()> notNow(
    Item item, {
    required bool easier,
    bool never = false,
  }) async {
    Map<String, LocalDate> days() =>
        easier ? settings.shrinkNotNow : settings.raiseNotNow;
    Future<void> say(LocalDate on) {
      final next = {...days(), item.id: on};
      return saveSettings(
        easier
            ? settings.copyWith(shrinkNotNow: next)
            : settings.copyWith(raiseNotNow: next),
      );
    }

    final was = days()[item.id];
    await say(never ? UserSettings.neverAsk : today);
    // From before it began: the same as nothing said, and it reaches the
    // person's other phones, which taking the row out would not.
    return () => say(was ?? item.firstStart.addDays(-1));
  }

  /// Asks for [item] as often as it is really done (DV4d). Returns what takes
  /// it back, or null if it was refused.
  Future<Future<void> Function()?> changeRhythm(
    Item item,
    AfterCompletion to,
  ) async {
    Future<ItemVersion?> save(AfterCompletion rule) async {
      final fresh = reads.itemById(item.id);
      if (fresh == null) return null;
      final r = domain.changeRhythm(_ctx, fresh, to: rule);
      if (!r.ok) return null;
      await _append(versions: [r.require]);
      return r.require;
    }

    final was = currentVersion(item, today).schedule.rule;
    if (was is! AfterCompletion || await save(to) == null) return null;
    return () => save(was);
  }

  /// "Keep it as it is" to that offer: it looks only at the times after today.
  Future<Future<void> Function()> keepRhythm(Item item) async {
    Future<void> say(LocalDate on) => saveSettings(
      settings.copyWith(rhythmNotNow: {...settings.rhythmNotNow, item.id: on}),
    );
    final was = settings.rhythmNotNow[item.id];
    await say(today);
    return () => say(was ?? item.firstStart.addDays(-1));
  }

  /// Makes [lineId] next up in [item]'s list (VR8). Returns false if it was
  /// refused.
  Future<bool> setNextUp(Item item, String lineId) async {
    final fresh = reads.itemById(item.id);
    if (fresh == null) return false;
    final view = reads.viewFor(fresh);
    if (nextLineOf(view) == lineId) return true;
    final r = domain.setNextUp(_ctx, view, lineId);
    if (!r.ok) return false;
    await _append(versions: [r.require]);
    return true;
  }

  /// Makes it [first]'s turn on [item], or with null lets anyone do it
  /// (SO3a). Returns what takes it back, or null if it was refused.
  Future<Future<void> Function()?> setTurns(
    Item item, {
    required String? first,
  }) async {
    Future<bool> start(String? who) async {
      final fresh = reads.itemById(item.id);
      if (fresh == null) return false;
      final r = startTurns(_ctx, fresh, first: who);
      if (!r.ok) return false;
      await _append(versions: [r.require]);
      return true;
    }

    final fresh = reads.itemById(item.id);
    if (fresh == null) return null;
    final was =
        reads.turnsOf(reads.viewFor(fresh))?.now ?? turnStartOf(fresh)?.first;
    return await start(first) ? () => start(was) : null;
  }

  Future<void> archive(Item item) => _append(events: [archiveItem(_ctx, item)]);

  Future<void> unarchive(Item item) =>
      _append(events: [restoreItem(_ctx, item)]);

  /// Deletes [item] and all its history for good (L3); on a shared item, for
  /// every member, and only its creator may. Ask first: there is no undo.
  /// Throws when it could not be deleted.
  Future<void> purge(Item item) async {
    if (!canWrite || saveFailed) {
      throw StateError('Storage is not ready; nothing was deleted.');
    }
    await _writes.purge(item.id, userId: userId);
    await load();
  }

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
  ///
  /// [lineId] is the line of the item's list that was done, when it may not be
  /// the one that is up (VR7).
  ///
  /// With [once], as for a button on a reminder or the widget, nothing is
  /// written for a time of day, or a day, that is done already (E8, TX32):
  /// those can be pressed again before they are taken away.
  Future<Entry?> markDone(
    ItemView view, {
    String? slot,
    num? amount,
    LocalDate? occurrence,
    String? lineId,
    String? note,
    bool once = false,
  }) async {
    view = _fresh(view);
    Occurrence? named;
    if (kindOf(view.version) != HabitKind.build) {
      // AV7: a use or a slip is always now, whatever row was tapped.
      named = periodNow(view)?.occurrence;
      if (named == null) return null;
    } else {
      for (final p in view.periods) {
        if (p.occurrence.key == occurrence) named = p.occurrence;
      }
    }
    final o = named ?? view.current?.occurrence;
    if (once && !reads.isToDo(view, o, slot: slot)) return null;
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
      itemEntries: reads.entriesOf(view.item),
      occurrence: named,
      slot: slot,
      amount: amount,
      lineId: lineId,
      note: note,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// Taps on one row closer together than this are one tap (E8).
  static const doubleTapWindow = Duration(milliseconds: 400);
  final _lastTap = <String, DateTime>{};

  /// "None" for the period of [view]'s limit that has the key [occurrence]
  /// (AV5). Returns the entry so the caller can offer undo.
  Future<Entry?> sayNone(ItemView view, LocalDate occurrence) async {
    final item = reads.itemById(view.item.id);
    if (item == null) return null;
    final now = reads.viewFor(item);
    final p = now.periods
        .where((p) => p.occurrence.key == occurrence)
        .lastOrNull;
    if (p == null) return null;
    final r = domain.sayNone(
      _ctx,
      now,
      itemEntries: reads.entriesOf(item),
      occurrence: p.occurrence,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// Logs that the item was done on an earlier [date] ("I did it yesterday").
  /// It counts for the period that date falls in, not for today's, so a daily
  /// item's missed yesterday becomes done and today is untouched. Returns the
  /// entry so the caller can offer undo, or null if nothing could be written
  /// (a future date, or a date before the item started). [occurrence] names
  /// another period than the one [date] is in.
  Future<Entry?> markDoneOn(
    ItemView view,
    LocalDate date, {
    num? amount,
    String? slot,
    LocalDate? occurrence,
    String? lineId,
    String? note,
  }) async {
    final isAsNeeded = view.version.schedule.rule is AsNeeded;
    Occurrence? on;
    for (final p in view.periods) {
      if (occurrence == null
          ? p.occurrence.contains(date)
          : p.occurrence.key == occurrence) {
        on = p.occurrence;
      }
    }
    if (on == null && !isAsNeeded) return null;
    final r = domain.markDone(
      _ctx,
      view,
      itemEntries: reads.entriesOf(view.item),
      occurrence: on,
      slot: slot,
      lineId: lineId,
      note: note,
      // A day ticked once per time is done whole, however many it has (VR9).
      amount:
          amount ??
          (ticksPerTime(view.version)
              ? on?.targetFor(mainTrack(view.version)!)?.value
              : null),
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
    final item = reads.itemById(view.item.id);
    if (item == null) return view;
    final now = reads.viewFor(item);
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
    final r = skipOccurrence(
      _ctx,
      view,
      itemEntries: reads.entriesOf(view.item),
    );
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
      itemEntries: reads.entriesOf(view.item),
      minutes: minutes,
      occurrence: o,
    );
    if (!r.ok) return null;
    await _append(entries: [r.require]);
    return r.require;
  }

  /// Undo: retracts [entry] with a `void` entry. Nothing is deleted (E5).
  Future<void> undo(Entry entry) async {
    final item = reads.itemById(entry.itemId);
    if (item == null) return;
    final r = undoEntry(
      _ctx,
      reads.viewFor(item),
      itemEntries: reads.entriesOf(item),
      entryId: entry.id,
    );
    if (r.ok) await _append(entries: [r.require]);
  }

  /// Does again what [undone] was before [undo] took it back: on the day it
  /// was for (RV6), with its time of day, amount, line and note.
  Future<Entry?> redo(Entry undone) async {
    final item = reads.itemById(undone.itemId);
    if (item == null) return null;
    final view = reads.viewFor(item);
    if (undone.occurredOn != today) {
      return markDoneOn(
        view,
        undone.occurredOn,
        slot: undone.slot,
        amount: undone.amount,
        occurrence: undone.forPeriod,
        lineId: undone.lineId,
        note: undone.note,
      );
    }
    return markDone(
      view,
      slot: undone.slot,
      amount: undone.amount,
      lineId: undone.lineId,
      note: undone.note,
    );
  }

  /// Writes the person's note on [day], a day they did [item]; a blank one
  /// removes it (E12). Returns whether it was saved.
  Future<bool> setNote(Item item, LocalDate day, String note) async {
    final view = reads.viewFor(reads.itemById(item.id) ?? item);
    final entry = noteEntryOn(view, day, userId);
    if (entry == null) return false;
    final r = writeNote(
      _ctx,
      view,
      itemEntries: reads.entriesOf(view.item),
      entryId: entry.id,
      note: note,
    );
    if (!r.ok) return false;
    await _append(entries: r.require);
    return true;
  }

  // ---- Settings ---------------------------------------------------------

  /// Saves user settings. They affect the future only (T2): stored entry
  /// dates are never re-bucketed.
  Future<void> saveSettings(UserSettings next) {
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
    final result = importData(json, existing: _data, owner: _userId);
    final add = result.toAdd;
    if (!add.isEmpty || result.endedPauses.isNotEmpty) {
      await _commit(_data.merge(add, endedPauses: result.endedPauses));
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
    final resumed = resumeItems(
      _ctx,
      _data.pauses,
      items: items,
      othersPaused: [
        for (final i in reads.activeItems)
          if (!ids.contains(i.id) && reads.isPaused(i)) i,
      ],
      today: today,
    );
    await _commit(_data.copyWith(pauses: resumed.pauses));
    return {
      for (final item in items)
        if (resumed.ends.containsKey(item.id)) item: resumed.ends[item.id],
    };
  }
}
