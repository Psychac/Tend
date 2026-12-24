import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';

import 'schema.dart';
import 'schema_types.dart';

/// One table of a [TendBackup]: where its rows sit in the backup, and how a
/// row becomes a table row and back.
///
/// [backupTables] is the one place that says which tables a backup holds and
/// in what order they are written. The store's save, rebase and account move
/// all loop over it, and the write rule of each comes from its [table] in the
/// schema, so adding a table is one entry here and one in the schema.
///
/// The row functions are kept private behind methods: a method checks its
/// argument when called through a `BackupTable<dynamic>`, where reading a
/// function field typed on [T] would fail.
class BackupTable<T> {
  const BackupTable(
    this.name, {
    required this._of,
    required this._put,
    required this._idOf,
    required this._toRow,
    required this._fromRow,
    this._mergeRow,
    this._fromMergeRow,
    this.removable = true,
  });

  final String name;

  /// Whether a save without a row removes it. Items are never removed by a
  /// save; only a purge removes them (L3).
  final bool removable;

  final List<T> Function(TendBackup) _of;
  final TendBackup Function(TendBackup, List<T>) _put;
  final String Function(T) _idOf;
  final Map<String, Object?> Function(T) _toRow;
  final T Function(Map<String, Object?>) _fromRow;
  final Map<String, Object?> Function(T)? _mergeRow;
  final T Function(Map<String, Object?>)? _fromMergeRow;

  /// The schema's declaration of this table: its write rule and owner.
  Table get table => tendSchema[name];

  /// This table's rows in [backup].
  List<T> of(TendBackup backup) => _of(backup);

  /// [backup] with this table's rows replaced by [rows].
  TendBackup put(TendBackup backup, Iterable<Object?> rows) =>
      _put(backup, rows.cast<T>().toList());

  String idOf(T row) => _idOf(row);

  /// The row as the table stores it.
  Map<String, Object?> toRow(T row) => _toRow(row);
  T fromRow(Map<String, Object?> row) => _fromRow(row);

  /// The row as a save's rebase compares it, column by column (TX82). The
  /// stored row unless the table carries more, as items carry their tags.
  Map<String, Object?> mergeRow(T row) => (_mergeRow ?? _toRow)(row);
  T fromMergeRow(Map<String, Object?> row) => (_fromMergeRow ?? _fromRow)(row);
}

/// Every table a [TendBackup] holds, parents first, so a row is written and
/// uploaded after what it points at. Entries come last: they are the bulk,
/// and the account move orders them among themselves (9.9).
///
/// `item_tags` is not here: it is each item's tag list, written with items.
final List<BackupTable<dynamic>> backupTables = [
  BackupTable<Category>(
    'categories',
    of: (b) => b.categories,
    put: (b, rows) => b.copyWith(categories: rows),
    idOf: (c) => c.id,
    toRow: (c) => c.toRow(),
    fromRow: Category.fromRow,
  ),
  BackupTable<Tag>(
    'tags',
    of: (b) => b.tags,
    put: (b, rows) => b.copyWith(tags: rows),
    idOf: (t) => t.id,
    toRow: (t) => t.toRow(),
    fromRow: Tag.fromRow,
  ),
  BackupTable<Item>(
    'items',
    of: (b) => b.items,
    put: (b, rows) => b.copyWith(items: rows),
    idOf: (i) => i.id,
    toRow: (i) => i.toRow(),
    fromRow: Item.fromRow,
    // An item's tag ids ride along as one more column, so a changed tag set
    // is merged like any other changed value.
    mergeRow: (i) => {...i.toRow(), '_tags': jsonEncode(i.tags)},
    fromMergeRow: (row) => Item.fromRow(
      row,
      tags: [
        for (final t in jsonDecode(row['_tags']! as String) as List<Object?>)
          '$t',
      ],
    ),
    removable: false,
  ),
  BackupTable<ItemVersion>(
    'item_versions',
    of: (b) => b.versions,
    put: (b, rows) => b.copyWith(versions: rows),
    idOf: (v) => v.id,
    toRow: (v) => v.toRow(),
    fromRow: ItemVersion.fromRow,
  ),
  BackupTable<ItemEvent>(
    'item_events',
    of: (b) => b.events,
    put: (b, rows) => b.copyWith(events: rows),
    idOf: (e) => e.id,
    toRow: (e) => e.toRow(),
    fromRow: ItemEvent.fromRow,
  ),
  BackupTable<OccurrenceOverride>(
    'occurrence_overrides',
    of: (b) => b.overrides,
    put: (b, rows) => b.copyWith(overrides: rows),
    idOf: (o) => o.id,
    toRow: (o) => o.toRow(),
    fromRow: OccurrenceOverride.fromRow,
  ),
  BackupTable<Pause>(
    'pauses',
    of: (b) => b.pauses,
    put: (b, rows) => b.copyWith(pauses: rows),
    idOf: (p) => p.id,
    toRow: (p) => p.toRow(),
    fromRow: Pause.fromRow,
  ),
  BackupTable<Reminder>(
    'reminders',
    of: (b) => b.reminders,
    put: (b, rows) => b.copyWith(reminders: rows),
    idOf: (r) => r.id,
    toRow: (r) => r.toRow(),
    fromRow: Reminder.fromRow,
  ),
  BackupTable<SettingRow>(
    'settings',
    of: (b) => b.settings,
    put: (b, rows) => b.copyWith(settings: rows),
    idOf: (s) => s.id,
    toRow: (s) => s.toRow(),
    fromRow: SettingRow.fromRow,
  ),
  BackupTable<Entry>(
    'entries',
    of: (b) => b.entries,
    put: (b, rows) => b.copyWith(entries: rows),
    idOf: (e) => e.id,
    toRow: (e) => e.toRow(),
    fromRow: Entry.fromRow,
  ),
];
