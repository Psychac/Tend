import 'database.dart';
import 'schema_types.dart';

/// `CREATE TABLE` for [table]: its text `id` primary key, then its columns.
///
/// Tables are STRICT: SQLite refuses a value that is not the column's type
/// (TX16) instead of storing it anyway, so a wrong row fails at the write,
/// not later at a read.
String createTableStatement(Table table) {
  final cols = [
    'id TEXT PRIMARY KEY NOT NULL',
    for (final c in table.columns) c.sql,
  ];
  return 'CREATE TABLE ${table.name} (${cols.join(', ')}) STRICT';
}

/// `CREATE [UNIQUE] INDEX IF NOT EXISTS` for [index] of [table].
String createIndexStatement(Table table, Index index) =>
    'CREATE ${index.unique ? 'UNIQUE ' : ''}INDEX IF NOT EXISTS '
    '${table.indexName(index)} ON ${table.name} (${index.columns.join(', ')})';

/// Plain SQLite statements that create [schema] in an empty database: one
/// `CREATE TABLE` per table plus its indexes. For a database that may already
/// hold data, use [applySchema].
List<String> createStatements(Schema schema) => [
  for (final table in schema.tables) ...[
    createTableStatement(table),
    for (final index in table.indexes) createIndexStatement(table, index),
  ],
];

/// The schema step (tech spec TX21): makes the database hold every table,
/// column and index in [schema]. Missing tables are created, missing columns
/// are added with `ALTER TABLE ... ADD COLUMN`, and missing indexes are
/// created. Nothing is ever dropped or renamed, so data written by this or an
/// older app is kept; renames and semantic changes are data migrations.
///
/// Runs through [tx], so the caller decides the transaction. Returns the
/// statements it ran (empty when the database was already current).
Future<List<String>> applySchema(SqlRunner tx, Schema schema) async {
  final ran = <String>[];
  Future<void> run(String sql) async {
    await tx.execute(sql);
    ran.add(sql);
  }

  final existing = {
    for (final row in await tx.getAll(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
      row['name'] as String,
  };
  for (final table in schema.tables) {
    if (!existing.contains(table.name)) {
      await run(createTableStatement(table));
    } else {
      final have = {
        for (final row in await tx.getAll('PRAGMA table_info(${table.name})'))
          row['name'] as String,
      };
      for (final c in table.columns) {
        if (have.contains(c.name)) continue;
        if (!c.nullable && c.defaultValue == null) {
          throw StateError(
            'Column ${table.name}.${c.name} was added to an existing table, '
            'so it must be nullable or have a default (TX21).',
          );
        }
        await run('ALTER TABLE ${table.name} ADD COLUMN ${c.sql}');
      }
    }
  }

  final indexes = {
    for (final row in await tx.getAll(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    ))
      row['name'] as String,
  };
  for (final table in schema.tables) {
    for (final index in table.indexes) {
      if (!indexes.contains(table.indexName(index))) {
        await run(createIndexStatement(table, index));
      }
    }
  }
  return ran;
}
