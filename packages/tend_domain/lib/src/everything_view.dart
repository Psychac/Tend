import 'entry.dart';
import 'item.dart';
import 'item_view.dart';
import 'lifecycle.dart';
import 'limits.dart';
import 'local_date.dart';
import 'names.dart';
import 'occurrences.dart';
import 'schedule.dart';
import 'settings.dart';
import 'today_view.dart';
import 'week_grid.dart';

// Everything (UX 3.2): every active item, in order.

/// All active items by next due. Due-now items come first, then upcoming
/// ones; items with no schedule go last by most recent log. Finished one-offs
/// are left out: ask for them with [done].
List<ItemView> buildEverything(
  Iterable<Item> items, {
  required Iterable<Entry> entries,
  required LocalDate today,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
  bool done = false,
  ItemViewOf? viewOf,
}) {
  final byItem = entriesByItem(entries);
  final views = [
    for (final item in items)
      if (item.versions.isNotEmpty && !isArchived(item.events))
        viewOf?.call(item, byItem[item.id] ?? const <Entry>[]) ??
            buildItemView(
              item,
              entries: byItem[item.id] ?? const [],
              today: today,
              pauses: pauses,
              overrides: overrides,
              settings: settings,
            ),
  ].where((v) => v.done == done).toList();

  // Overdue items sort by their oldest overdue date (F20).
  LocalDate? due(ItemView v) => v.isOverdue
      ? v.overdueSince
      : v.current == null
      ? v.nextDue
      : displayDate(v.current!.occurrence);
  bool none(ItemView v) => v.version.schedule.rule is AsNeeded;

  views.sort((a, b) {
    if (none(a) != none(b)) return none(a) ? 1 : -1;
    if (none(a)) {
      final al = a.lastDone, bl = b.lastDone;
      if (al == null && bl == null) {
        return compareNames(a.item.name, b.item.name);
      }
      if (al == null) return 1;
      if (bl == null) return -1;
      return bl.compareTo(al);
    }
    final ad = due(a), bd = due(b);
    if (ad == null && bd == null) return compareNames(a.item.name, b.item.name);
    if (ad == null) return 1;
    if (bd == null) return -1;
    final c = ad.compareTo(bd);
    return c != 0 ? c : compareNames(a.item.name, b.item.name);
  });
  return views;
}

/// Everything's sections, in the order shown (UX 3.3).
enum EverythingSection { today, thisWeek, later, paused, finished }

/// [active] (in [buildEverything]'s order) put in sections: paused ones,
/// what today needs or only watches, what is due or can still be done before
/// this week ends on [grid], and later ones; then [finished] (done one-offs and archived items). Every
/// section is present, empty or not.
Map<EverythingSection, List<ItemView>> everythingSections(
  Iterable<ItemView> active, {
  required LocalDate today,
  required WeekGrid grid,
  required bool Function(Item) isPaused,
  Iterable<ItemView> finished = const [],
}) {
  final weekEnd = grid.weekOf(today).$2.addDays(1);
  final sections = {for (final s in EverythingSection.values) s: <ItemView>[]};
  for (final v in active) {
    final section = isPaused(v.item)
        ? EverythingSection.paused
        : v.isOverdue || isAvoided(v.item) || (v.isDue && !hasDaysToSpare(v))
        ? EverythingSection.today
        : (v.isDue ? spareUntilOf(v) : v.nextDue)?.isBefore(weekEnd) ?? false
        ? EverythingSection.thisWeek
        : EverythingSection.later;
    sections[section]!.add(v);
  }
  sections[EverythingSection.finished]!.addAll(finished);
  return sections;
}
