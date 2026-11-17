import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import 'store.dart';

/// Holds all of Tend's data and every action on it. Screens only read from
/// here and call these methods; all the rules live in `tend_domain`.
class TendController extends ChangeNotifier {
  TendController({
    required this.store,
    required this.timezone,
    DateTime Function()? clock,
    this.userId = 'local',
  }) : _clock = clock ?? DateTime.now;

  final TendStore store;

  /// IANA zone of this device, stamped on new items and facts.
  final String timezone;
  final String userId;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  TendData _data = const TendData();
  Timer? _ticker;
  LocalDate? _lastToday;

  List<Item> get items => _data.items;
  List<Fact> get facts => _data.facts;
  List<Pause> get pauses => _data.pauses;

  DateTime get now => _clock().toUtc();
  LocalDate get today => localDateOf(now, timezone);

  /// False until the first read from storage finishes.
  bool loaded = false;

  /// True when the last write to storage failed. The change is still on
  /// screen; [retrySave] writes it again.
  bool saveFailed = false;

  Future<void> load() async {
    _data = await store.load();
    _lastToday = today;
    loaded = true;
    notifyListeners();
  }

  Future<void> retrySave() => _write(_data);

  Future<void> _write(TendData data) async {
    try {
      await store.save(data);
      if (saveFailed) {
        saveFailed = false;
        notifyListeners();
      }
    } catch (_) {
      saveFailed = true;
      notifyListeners();
    }
  }

  /// Refreshes the screens when the date changes while the app stays open.
  void startClock() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
  }

  void refresh() {
    final t = today;
    if (t != _lastToday) {
      _lastToday = t;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _commit(TendData next) async {
    _data = next;
    notifyListeners();
    await _write(next);
  }

  // ---- Reading ----------------------------------------------------------

  List<TodayEntry> get todayEntries =>
      buildToday(items, facts: facts, pauses: pauses, today: today);

  List<ItemState> get everything =>
      buildEverything(items, facts: facts, pauses: pauses, today: today);

  ItemState stateFor(Item item) =>
      stateOf(item, facts: facts, pauses: pauses, today: today);

  Item? itemById(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  bool isPaused(Item item) => pauses.any(
    (p) =>
        p.itemId == item.id &&
        !p.from.isAfter(today) &&
        (p.to == null || !p.to!.isBefore(today)),
  );

  /// The local days in the last [days] days on which [item] was done.
  Set<LocalDate> doneDays(Item item, {int days = 28}) {
    final from = today.addDays(-(days - 1));
    return {
      for (final f in effectiveFacts(facts.where((f) => f.itemId == item.id)))
        if (f.kind == FactKind.done)
          if (!localDateOf(f.at, item.timezone).isBefore(from))
            localDateOf(f.at, item.timezone),
    };
  }

  String exportJson() =>
      const JsonEncoder.withIndent('  ')
          .convert(exportData(_data, exportedAt: now));

  // ---- Items ------------------------------------------------------------

  String newId() => _uuid.v4();

  Item newItem({
    required String name,
    required Schedule schedule,
    Measure measure = const CheckMeasure(),
    List<String> slots = const [],
    int? graceDays,
    String? presetId,
  }) => Item(
    id: newId(),
    name: name,
    schedule: schedule,
    measure: measure,
    slots: normalizeSlots(slots),
    graceDays: graceDays,
    timezone: timezone,
    createdBy: userId,
    createdAt: now,
    presetId: presetId,
  );

  Future<Item> addFromPreset(Preset preset) async {
    final item = itemFromPreset(
      preset,
      id: newId(),
      timezone: timezone,
      createdBy: userId,
      now: now,
      today: today,
    );
    await _commit(
      TendData(items: [...items, item], pauses: pauses, facts: facts),
    );
    return item;
  }

  Future<void> addItem(Item item) =>
      _commit(TendData(items: [...items, item], pauses: pauses, facts: facts));

  Future<void> updateItem(Item item) => _commit(
    TendData(
      items: [for (final i in items) i.id == item.id ? item : i],
      pauses: pauses,
      facts: facts,
    ),
  );

  Future<void> archive(Item item) => updateItem(_withArchived(item, now));

  Future<void> unarchive(Item item) => updateItem(_withArchived(item, null));

  Item _withArchived(Item i, DateTime? at) => Item(
    id: i.id,
    name: i.name,
    schedule: i.schedule,
    measure: i.measure,
    slots: i.slots,
    graceDays: i.graceDays,
    timezone: i.timezone,
    mode: i.mode,
    createdBy: i.createdBy,
    createdAt: i.createdAt,
    archivedAt: at,
    presetId: i.presetId,
  );

  // ---- Facts: done, skip, undo ------------------------------------------

  Fact _fact(
    Item item,
    LocalDate key,
    FactKind kind, {
    String? slot,
    num? amount,
    String? undoes,
  }) => Fact(
    id: newId(),
    itemId: item.id,
    windowKey: key,
    slot: slot,
    userId: userId,
    kind: kind,
    amount: amount,
    at: now,
    tz: timezone,
    undoes: undoes,
  );

  Future<void> _addFact(Fact f) =>
      _commit(TendData(items: items, pauses: pauses, facts: [...facts, f]));

  /// Marks the item done for its current window. A count item adds [amount]
  /// (1 by default). Returns the new fact so the caller can offer undo.
  Future<Fact?> markDone(ItemState s, {num? amount}) async {
    final c = s.current;
    if (c == null) return null;
    final isCount = s.item.measure is CountMeasure;
    final f = _fact(
      s.item,
      c.window.key,
      FactKind.done,
      slot: c.window.slot,
      amount: isCount ? (amount ?? 1) : null,
    );
    await _addFact(f);
    return f;
  }

  /// Logs a no-schedule item as happening today.
  Future<Fact> logNow(Item item) async {
    final f = _fact(item, today, FactKind.done);
    await _addFact(f);
    return f;
  }

  Future<Fact?> skip(ItemState s) async {
    final c = s.current;
    if (c == null) return null;
    final f = _fact(
      s.item,
      c.window.key,
      FactKind.skipped,
      slot: c.window.slot,
    );
    await _addFact(f);
    return f;
  }

  Future<void> undo(Fact fact) => _addFact(
    _fact(
      itemById(fact.itemId)!,
      fact.windowKey,
      FactKind.undo,
      slot: fact.slot,
      undoes: fact.id,
    ),
  );

  // ---- Pauses -----------------------------------------------------------

  Future<void> pause(Item item) => _commit(
    TendData(
      items: items,
      pauses: [
        ...pauses,
        Pause(id: newId(), itemId: item.id, from: today),
      ],
      facts: facts,
    ),
  );

  Future<void> resume(Item item) {
    final next = <Pause>[];
    for (final p in pauses) {
      final open = p.itemId == item.id && p.to == null;
      if (!open) {
        next.add(p);
      } else if (p.from.isBefore(today)) {
        next.add(
          Pause(
            id: p.id,
            itemId: p.itemId,
            from: p.from,
            to: today.addDays(-1),
          ),
        );
      }
      // A pause that started today and ends today never covered a day.
    }
    return _commit(TendData(items: items, pauses: next, facts: facts));
  }
}
