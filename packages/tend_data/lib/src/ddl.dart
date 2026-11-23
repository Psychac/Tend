import 'package:powersync_core/powersync_core.dart';

/// Plain SQLite statements for [schema]: one `CREATE TABLE` per table plus its
/// indexes.
///
/// PowerSync builds its own tables on a phone; this exists so the same
/// definition can be exercised against real SQLite with `dart test`. It adds
/// the implicit text `id` primary key that PowerSync adds. Indexes here are
/// non-unique, like PowerSync's: uniqueness is enforced by the repositories.
List<String> createStatements(Schema schema) {
  final out = <String>[];
  for (final table in schema.tables) {
    final cols = [
      'id TEXT PRIMARY KEY',
      for (final c in table.columns) '${c.name} ${c.type.sqlite}',
    ];
    out.add('CREATE TABLE ${table.name} (${cols.join(', ')})');
    for (final index in table.indexes) {
      final indexed = index.columns.map((c) => c.column).join(', ');
      out.add(
        'CREATE INDEX ${table.name}__${index.name} '
        'ON ${table.name} ($indexed)',
      );
    }
  }
  return out;
}
