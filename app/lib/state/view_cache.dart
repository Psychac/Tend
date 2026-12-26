import 'dart:convert';

import 'package:flutter/foundation.dart';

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
    if (context != _context) _views.clear();
    // Adopted even when equal: after a reload the lists are new but their
    // rows the same, and holding the new ones makes the next check a cheap
    // `identical` instead of encoding every row again (QS97).
    _context = context;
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

  /// How many times lists were compared row by row, for tests (QS97).
  @visibleForTesting
  static int rowComparisons = 0;
}

/// What every view depends on: the day and these lists. Lists are the same
/// when identical, or, after a reload made new ones, when their rows are
/// (QS28), so reading storage again keeps views that did not change.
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
      _same(other.settingRows, settingRows, (r) => r.toRow()) &&
      _same(other.pauses, pauses, (p) => p.toRow()) &&
      _same(other.overrides, overrides, (o) => o.toRow());

  static bool _same<T>(
    List<T> a,
    List<T> b,
    Map<String, Object?> Function(T) row,
  ) =>
      identical(a, b) ||
      (a.length == b.length &&
          ++ViewCache.rowComparisons > 0 &&
          jsonEncode([for (final r in a) row(r)]) ==
              jsonEncode([for (final r in b) row(r)]));

  @override
  int get hashCode => today.hashCode;
}
