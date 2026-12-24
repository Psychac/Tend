import 'package:tend_domain/tend_domain.dart';

import 'database.dart';

/// Reading the person's own data back as a [TendBackup].

/// Every row of [table], in id order.
Future<List<Map<String, Object?>>> tableRows(SqlRunner r, String table) =>
    r.getAll('SELECT * FROM $table ORDER BY id');

/// Everything the person's own tables hold, as one [TendBackup]. Entries
/// come in recording order; every other table in id order.
Future<TendBackup> readBackup(SqlRunner r) async {
  final itemTags = <String, List<String>>{};
  for (final row in await tableRows(r, 'item_tags')) {
    itemTags
        .putIfAbsent(row['item_id'] as String, () => [])
        .add(row['tag_id'] as String);
  }
  final items = [
    for (final row in await tableRows(r, 'items'))
      Item.fromRow(row, tags: [...?itemTags[row['id'] as String]]..sort()),
  ];
  return TendBackup(
    categories: [
      for (final row in await tableRows(r, 'categories')) Category.fromRow(row),
    ],
    tags: [for (final row in await tableRows(r, 'tags')) Tag.fromRow(row)],
    items: items,
    versions: [
      for (final row in await tableRows(r, 'item_versions'))
        ItemVersion.fromRow(row),
    ],
    events: [
      for (final row in await tableRows(r, 'item_events'))
        ItemEvent.fromRow(row),
    ],
    entries: [
      for (final row in await r.getAll(
        'SELECT * FROM entries ORDER BY recorded_at, device_id, id',
      ))
        Entry.fromRow(row),
    ],
    pauses: [
      for (final row in await tableRows(r, 'pauses')) Pause.fromRow(row),
    ],
    overrides: [
      for (final row in await tableRows(r, 'occurrence_overrides'))
        OccurrenceOverride.fromRow(row),
    ],
    reminders: [
      for (final row in await tableRows(r, 'reminders')) Reminder.fromRow(row),
    ],
    settings: [
      for (final row in await tableRows(r, 'settings')) SettingRow.fromRow(row),
    ],
  );
}
