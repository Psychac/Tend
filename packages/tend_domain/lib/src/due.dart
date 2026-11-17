import 'derive.dart';
import 'local_date.dart';
import 'model.dart';
import 'slots.dart';

enum TodayGroup { overdue, morning, afternoon, evening, anytime }

/// What the app shows for one active item right now.
class ItemState {
  const ItemState({
    required this.item,
    required this.results,
    required this.current,
    this.slotCurrents = const [],
    required this.nextDue,
    required this.lastDone,
    required this.today,
  });

  final Item item;
  final List<WindowResult> results;

  /// The open window the person can act on, or null if nothing is due.
  final WindowResult? current;

  /// Every open window of the current day, in day order. More than one only
  /// for items due several times a day.
  final List<WindowResult> slotCurrents;

  /// This item as seen from one of its open slots: [current] is that slot.
  ItemState focusedOn(WindowResult slot) => ItemState(
    item: item,
    results: results,
    current: slot,
    slotCurrents: slotCurrents,
    nextDue: nextDue,
    lastDone: lastDone,
    today: today,
  );

  /// Start of the next window after today, when nothing is due now.
  final LocalDate? nextDue;

  /// The local day of the latest completion, if any.
  final LocalDate? lastDone;
  final LocalDate today;

  bool get isDue => current != null;

  /// A single-shot window whose due date has passed but is still within grace.
  /// perPeriod windows span their period and are never overdue.
  bool get isOverdue {
    final c = current;
    if (c == null || item.schedule is PerPeriodSchedule) return false;
    return c.window.key.isBefore(today);
  }

  Streak get streak => streakOf(dayResults(results));
}

/// The day a completion counts for, in the item's zone.
LocalDate? lastDoneOn(Item item, List<Fact> facts) {
  final done = effectiveFacts(facts.where((f) => f.itemId == item.id))
      .where((f) => f.kind == FactKind.done);
  if (done.isEmpty) return null;
  return localDateOf(done.last.at, item.timezone);
}

/// The next window start strictly after [today].
LocalDate? nextWindowAfter(Item item, List<Fact> facts, LocalDate today) {
  for (final horizon in const [60, 400, 4000]) {
    final windows = windowsFor(
      item,
      until: today.addDays(horizon),
      facts: facts,
    );
    for (final w in windows) {
      if (w.key.isAfter(today)) return w.key;
    }
  }
  return null;
}

ItemState stateOf(
  Item item, {
  required List<Fact> facts,
  Iterable<Pause> pauses = const [],
  required LocalDate today,
}) {
  final itemFacts = facts.where((f) => f.itemId == item.id).toList();
  final results = resultsFor(
    item,
    facts: itemFacts,
    pauses: pauses,
    today: today,
  );
  // Only the latest window can be due: this never stacks copies of one item.
  final latest = results.isEmpty ? null : results.last;
  final open = latest == null
      ? const <WindowResult>[]
      : [
          for (final r in results.reversed.takeWhile(
            (r) => r.window.key == latest.window.key,
          ))
            if (r.outcome == Outcome.open) r,
        ].reversed.toList();
  final current = open.isEmpty ? null : open.first;
  return ItemState(
    item: item,
    results: results,
    current: current,
    slotCurrents: open,
    nextDue: current != null ? null : nextWindowAfter(item, itemFacts, today),
    lastDone: lastDoneOn(item, itemFacts),
    today: today,
  );
}

/// The Today group for a slot: morning before 12:00, afternoon 12:00-16:59,
/// evening from 17:00. No slot means anytime.
TodayGroup groupOfSlot(String? slot) {
  if (slot == null) return TodayGroup.anytime;
  final hour = int.tryParse(slotClock(slot).split(':').first);
  if (hour == null) return TodayGroup.anytime;
  if (hour < 12) return TodayGroup.morning;
  if (hour < 17) return TodayGroup.afternoon;
  return TodayGroup.evening;
}

String? _firstSlot(Item item) =>
    item.activeSlots.isEmpty ? null : item.activeSlots.first;

/// The group of an item's first slot.
TodayGroup groupOf(Item item) => groupOfSlot(_firstSlot(item));

/// One row on Today: an item, or one slot of an item due several times a day.
/// [state] is already focused on this row's window, so marking it done acts on
/// the right slot.
class TodayEntry {
  const TodayEntry({required this.state, required this.group, this.slot});
  final ItemState state;
  final TodayGroup group;

  /// The slot this row is for; null for items with one window a day.
  final String? slot;
}

/// Everything due now: overdue first, then Morning, Afternoon, Evening and
/// Anytime. An empty list means "All done for today".
List<TodayEntry> buildToday(
  Iterable<Item> items, {
  required List<Fact> facts,
  Iterable<Pause> pauses = const [],
  required LocalDate today,
}) {
  final entries = <TodayEntry>[];
  for (final item in items) {
    if (item.archivedAt != null) continue;
    final s = stateOf(item, facts: facts, pauses: pauses, today: today);
    if (!s.isDue) continue;
    for (final r in s.slotCurrents) {
      final slot = r.window.slot ?? _firstSlot(item);
      entries.add(
        TodayEntry(
          state: s.focusedOn(r),
          group: s.isOverdue ? TodayGroup.overdue : groupOfSlot(slot),
          slot: r.window.slot,
        ),
      );
    }
  }
  entries.sort((a, b) {
    final g = a.group.index.compareTo(b.group.index);
    if (g != 0) return g;
    if (a.group == TodayGroup.overdue) {
      final k = a.state.current!.window.key.compareTo(
        b.state.current!.window.key,
      );
      if (k != 0) return k;
    }
    String clock(TodayEntry e) {
      final slot = e.slot ?? _firstSlot(e.state.item);
      return slot == null ? '' : slotClock(slot);
    }

    final t = clock(a).compareTo(clock(b));
    if (t != 0) return t;
    return a.state.item.name.toLowerCase().compareTo(
      b.state.item.name.toLowerCase(),
    );
  });
  return entries;
}

/// All active items by next due date. Due-now items come first (by due date),
/// then upcoming ones. Items with no schedule sort last, by most recent log.
List<ItemState> buildEverything(
  Iterable<Item> items, {
  required List<Fact> facts,
  Iterable<Pause> pauses = const [],
  required LocalDate today,
}) {
  final states = [
    for (final item in items)
      if (item.archivedAt == null)
        stateOf(item, facts: facts, pauses: pauses, today: today),
  ];
  LocalDate? due(ItemState s) => s.current?.window.key ?? s.nextDue;
  states.sort((a, b) {
    final aNone = a.item.schedule is NoSchedule;
    final bNone = b.item.schedule is NoSchedule;
    if (aNone != bNone) return aNone ? 1 : -1;
    if (aNone) {
      final al = a.lastDone, bl = b.lastDone;
      if (al == null && bl == null) return a.item.name.compareTo(b.item.name);
      if (al == null) return 1;
      if (bl == null) return -1;
      return bl.compareTo(al);
    }
    final ad = due(a), bd = due(b);
    if (ad == null && bd == null) return a.item.name.compareTo(b.item.name);
    if (ad == null) return 1;
    if (bd == null) return -1;
    final c = ad.compareTo(bd);
    return c != 0 ? c : a.item.name.compareTo(b.item.name);
  });
  return states;
}
