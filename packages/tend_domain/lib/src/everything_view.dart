import 'entry.dart';
import 'item.dart';
import 'item_view.dart';
import 'lifecycle.dart';
import 'local_date.dart';
import 'names.dart';
import 'occurrences.dart';
import 'schedule.dart';
import 'settings.dart';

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
