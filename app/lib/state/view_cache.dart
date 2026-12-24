import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';

/// Item views kept between recomputes (TX9). A write touches one item, so
/// Today and Everything rebuild only the views whose item or entries changed;
/// the rest are reused. Everything is dropped when the day, settings, pauses
/// or overrides change, since those reach every item.
class ViewCache {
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
  static String _fingerprint(Item item, List<Entry> entries) =>
      '${_itemKey(item)}|${entries.length}|'
      '${entries.isEmpty ? '' : entries.last.id}';

  /// The item's part, worked out once per [Item] object: items are rebuilt
  /// only when the data changes, but read many times in between (QS14).
  static String _itemKey(Item item) => _itemKeys[item] ??= [
    jsonEncode(item.toRow()),
    item.tags.join(','),
    for (final v in item.versions) v.id,
    for (final e in item.events) e.id,
  ].join('|');

  static final _itemKeys = Expando<String>('item fingerprint');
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
