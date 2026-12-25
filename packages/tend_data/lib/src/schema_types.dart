/// Tend's own declarative table types (tech spec TX21). They are shaped like
/// the PowerSync types v0.1 used, so the table declarations in `schema.dart`
/// read the same, but they describe real SQLite tables that Tend creates and
/// extends itself (see `applySchema`).
library;

/// The only column types the client uses (TX16): ids, dates, instants, enums
/// and JSON are text; booleans and counts are integer; amounts are real.
enum ColumnType {
  text('TEXT'),
  integer('INTEGER'),
  real('REAL');

  const ColumnType(this.sqlite);

  /// The SQLite type name.
  final String sqlite;
}

/// A column. Columns are NOT NULL unless declared [nullable].
///
/// A column added to an existing table later (TX21) must be [nullable] or
/// have a [defaultValue], because the rows already there need a value.
class Column {
  const Column(
    this.name,
    this.type, {
    this.nullable = false,
    this.defaultValue,
  });
  const Column.text(this.name, {this.nullable = false, this.defaultValue})
    : type = ColumnType.text;
  const Column.integer(this.name, {this.nullable = false, this.defaultValue})
    : type = ColumnType.integer;
  const Column.real(this.name, {this.nullable = false, this.defaultValue})
    : type = ColumnType.real;

  final String name;
  final ColumnType type;
  final bool nullable;

  /// A string or number, used for rows that predate the column.
  final Object? defaultValue;

  /// The column's definition inside `CREATE TABLE` or `ADD COLUMN`.
  String get sql {
    final parts = [name, type.sqlite];
    if (!nullable) parts.add('NOT NULL');
    if (defaultValue case final value?) parts.add('DEFAULT ${_literal(value)}');
    return parts.join(' ');
  }

  static String _literal(Object value) => switch (value) {
    final num n => '$n',
    final String s => "'${s.replaceAll("'", "''")}'",
    _ => throw ArgumentError('A default is a string or a number: $value'),
  };
}

/// An index. A [unique] one is a real constraint in SQLite, a safety net
/// behind the store's own check, which gives the clear error (TX32).
class Index {
  const Index(this.name, this.columns, {this.unique = false});

  /// An index on [columns], in ascending order.
  const Index.ascending(this.name, this.columns) : unique = false;

  /// A unique index on [columns].
  const Index.unique(this.name, this.columns) : unique = true;

  final String name;
  final List<String> columns;
  final bool unique;
}

/// Where a table's rows come from and go (tech spec 9.2).
enum TableKind {
  /// The person's own rows: written here, uploaded through the outbox, and
  /// pulled from the server.
  synced,

  /// Never leaves the phone: caches, device state, the outbox (TX13).
  localOnly,

  /// Other people's rows and server-made rows: written only by the pull,
  /// never uploaded.
  received,
}

/// A table, with the rules every layer reads from it: the store's writes,
/// the account move, the sync engine and the fake server. Declare a rule
/// here once rather than in a list of table names somewhere else.
class Table {
  /// A table of the person's own rows, synced once sync is on.
  const Table(
    this.name,
    this.columns, {
    this.indexes = const [],
    this.appendOnly = false,
    this.personColumn,
  }) : kind = TableKind.synced,
       readThroughAccess = false,
       grantsAccess = false;

  /// A table that never leaves the phone: caches and device state (TX13).
  const Table.localOnly(this.name, this.columns, {this.indexes = const []})
    : kind = TableKind.localOnly,
      appendOnly = false,
      personColumn = null,
      readThroughAccess = false,
      grantsAccess = false;

  /// A table written only by the pull (tech spec 9.2).
  const Table.received(
    this.name,
    this.columns, {
    this.indexes = const [],
    this.readThroughAccess = false,
    this.grantsAccess = false,
  }) : kind = TableKind.received,
       appendOnly = false,
       personColumn = null;

  final String name;

  /// The declared columns. Every table also has a text `id` primary key,
  /// which is not declared.
  final List<Column> columns;
  final List<Index> indexes;
  final TableKind kind;

  /// Rows are only ever inserted: never changed or removed by normal
  /// operation (TX12). Otherwise rows are last-write-wins per column (9.8).
  /// Synced tables only.
  final bool appendOnly;

  /// The column naming the person who owns a row, which signing in rewrites
  /// to the account's id (9.9, TX49). Null for tables with no owner column.
  final String? personColumn;

  /// Rows of an item the person reads through their access to it: they go
  /// when that access changes kind (TX80). Received tables only.
  final bool readThroughAccess;

  /// Says who may read which item (`item_access`): a pulled removal forgets
  /// the item, and a changed kind of access drops the [readThroughAccess]
  /// rows (TX80). Received tables only.
  final bool grantsAccess;

  /// The column naming the item a row belongs to: `item_id`, or the id
  /// itself for an item's own row.
  String get itemColumn =>
      columns.any((c) => c.name == 'item_id') ? 'item_id' : 'id';

  bool get localOnly => kind == TableKind.localOnly;
  bool get synced => kind == TableKind.synced;

  /// The column called [column].
  Column operator [](String column) => columns.firstWhere(
    (c) => c.name == column,
    orElse: () => throw ArgumentError('$name has no column $column'),
  );

  /// The SQLite name of [index], unique across the database.
  String indexName(Index index) => '${name}__${index.name}';
}

class Schema {
  const Schema(this.tables);

  final List<Table> tables;

  /// The table called [name].
  Table operator [](String name) => tables.firstWhere(
    (t) => t.name == name,
    orElse: () => throw ArgumentError('no table $name'),
  );

  /// The synced or received table called [name]: what a pulled change may
  /// write. Null for a table this app does not know yet.
  Table? pulled(String name) {
    for (final t in tables) {
      if (t.name == name && !t.localOnly) return t;
    }
    return null;
  }
}
