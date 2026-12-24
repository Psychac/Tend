import 'package:sqlite3/sqlite3.dart';
import 'package:tend_data/src/backup_tables.dart';
import 'package:tend_data/tend_data.dart';
import 'package:test/test.dart';

/// Tables tech spec 4.2 marks as stage v0.1.
const v01Tables = {
  'items',
  'item_versions',
  'entries',
  'item_events',
  'pauses',
  'occurrence_overrides',
  'settings',
  'categories',
  'tags',
  'item_tags',
  'reminders',
  'period_cache',
  'local_state',
  'scheduled_notifications',
};

/// Tables tech spec 9.2 adds for sync in v0.2.
const v02SyncTables = {
  'sync_outbox',
  'partner_items',
  'partner_item_versions',
  'shared_entries',
  'people',
  'item_access',
  'item_members',
  'pairings',
  'pairing_members',
  'cheers', // SO11, the person's own and received
};

/// Of those, the ones only the pull writes.
const receivedTables = {
  'partner_items',
  'partner_item_versions',
  'shared_entries',
  'people',
  'item_access',
  'item_members',
  'pairings',
  'pairing_members',
};

/// Tables spec 4.2 reserves for later stages. Must not exist yet (TX18).
const laterTables = {
  'sub_items',
  'meters',
  'timer_sessions',
  'calendar_blocks',
  'metric_cache',
  'profiles',
  'invites',
  'ledger',
  'rewards',
  'achievements',
};

/// Columns spec 4.3 lists for the core tables (the `id` primary key is added
/// to every table and is not declared).
const specColumns = {
  'items': [
    'structure', 'name', 'notes', 'category_id', 'timezone', 'mode',
    'created_by', 'created_at', 'preset_id', 'colour', 'icon', //
  ],
  'item_versions': [
    'item_id', 'effective_from', 'schedule', 'tracks', 'policy', 'extra',
    'created_at', 'created_by', //
  ],
  'entries': [
    'item_id',
    'user_id',
    'device_id',
    'track_id',
    'sub_item_id',
    'meter_id',
    'op',
    'amount',
    'occurred_on',
    'occurred_at',
    'recorded_at',
    'tz',
    'source',
    'for_period',
    'level',
    'slot',
    'visibility',
    'voids',
    'supersedes',
    'timer_session_id',
    'block_id',
    'idempotency_key',
    'note',
    'performed_by',
    'duration_seconds',
    'cost',
  ],
  'item_events': ['item_id', 'kind', 'on_date', 'recorded_at', 'user_id'],
  'pauses': ['item_id', 'from_date', 'to_date', 'created_at', 'created_by'],
  'occurrence_overrides': [
    'item_id', 'original_period_start', 'action', 'new_date', 'created_at',
    'created_by', //
  ],
  'settings': ['user_id', 'key', 'value', 'updated_at'],
};

/// Indexes spec 4.5 lists, as (table, columns). The unique idempotency index
/// is checked as a plain index here; see the repository for uniqueness.
const specIndexes = [
  ('entries', ['item_id', 'occurred_on']),
  ('entries', ['item_id', 'recorded_at']),
  ('entries', ['user_id', 'recorded_at']),
  ('entries', ['idempotency_key']),
  ('entries', ['voids']),
  ('item_versions', ['item_id', 'effective_from']),
  ('item_events', ['item_id', 'recorded_at']),
  ('pauses', ['item_id']),
  ('items', ['created_by']),
];

Table table(String name) => tendSchema.tables.firstWhere((t) => t.name == name);

Database openDb() {
  final db = sqlite3.openInMemory();
  for (final sql in createStatements(tendSchema)) {
    db.execute(sql);
  }
  return db;
}

Object? sampleValue(Column c, int n) => switch (c.type) {
  ColumnType.text => 'v${c.name}$n',
  ColumnType.integer => n,
  ColumnType.real => n + 0.5,
};

/// Inserts a row into [t] with a sample value in every column, then the
/// values in [set] on top (a null in [set] stores null).
void insertRow(
  Database db,
  Table t,
  String id, [
  Map<String, Object?> set = const {},
]) {
  final row = <String, Object?>{
    'id': id,
    for (final c in t.columns) c.name: sampleValue(c, 1),
    ...set,
  };
  db.execute(
    'INSERT INTO ${t.name} (${row.keys.join(', ')}) '
    'VALUES (${List.filled(row.length, '?').join(', ')})',
    row.values.toList(),
  );
}

/// The table names in [db].
Set<String> tableNames(Database db) => {
  for (final r in db.select(
    "SELECT name FROM sqlite_master WHERE type = 'table'",
  ))
    r['name'] as String,
};

/// [SqlRunner] over [db], for the schema step.
class _Runner implements SqlRunner {
  _Runner(this.db);
  final Database db;

  @override
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async => [
    for (final r in db.select(sql, parameters)) {...r},
  ];

  @override
  Future<void> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) async => db.execute(sql, parameters);
}

void main() {
  group('table inventory (spec 4.2)', () {
    test('has exactly the v0.1 tables and the v0.2 sync tables', () {
      expect(tendSchema.tables.map((t) => t.name).toSet(), {
        ...v01Tables,
        ...v02SyncTables,
      });
    });

    test('only the pull writes the received-only tables (9.2)', () {
      final received = tendSchema.tables
          .where((t) => t.kind == TableKind.received)
          .map((t) => t.name);
      expect(received.toSet(), receivedTables);
    });

    test('does not create tables reserved for later stages (TX18)', () {
      final names = tendSchema.tables.map((t) => t.name).toSet();
      expect(names.intersection(laterTables), isEmpty);
    });

    test('only caches, device state and the outbox are local-only', () {
      final local = tendSchema.tables
          .where((t) => t.localOnly)
          .map((t) => t.name);
      expect(local.toSet(), {
        'period_cache',
        'local_state',
        'scheduled_notifications',
        'sync_outbox',
      });
    });

    test('TX12 the append-only tables are the ones the spec names', () {
      final appendOnly = tendSchema.tables
          .where((t) => t.appendOnly)
          .map((t) => t.name);
      expect(appendOnly.toSet(), {
        'item_versions',
        'entries',
        'item_events',
        'occurrence_overrides',
        'cheers',
      });
      for (final t in tendSchema.tables.where((t) => t.appendOnly)) {
        expect(t.synced, isTrue, reason: t.name);
      }
    });

    test('each person column is a declared text column of its table', () {
      for (final t in tendSchema.tables) {
        if (t.personColumn case final c?) {
          expect(t[c].type, ColumnType.text, reason: t.name);
        }
      }
    });

    test('every synced table but item_tags and cheers is in a backup, once, '
        'with no other table there', () {
      final backup = [for (final t in backupTables) t.name];
      expect(backup.toSet().length, backup.length);
      expect(
        backup.toSet(),
        {
          for (final t in tendSchema.tables)
            if (t.synced) t.name,
        }..removeAll({'item_tags', 'cheers'}),
      );
    });

    test('table and column names are unique', () {
      final tables = tendSchema.tables.map((t) => t.name).toList();
      expect(tables.toSet().length, tables.length);
      for (final t in tendSchema.tables) {
        final cols = t.columns.map((c) => c.name).toList();
        expect(cols.toSet().length, cols.length, reason: t.name);
      }
    });
  });

  group('columns (spec 4.3)', () {
    specColumns.forEach((name, expected) {
      test('$name has the spec columns', () {
        expect(table(name).columns.map((c) => c.name).toList(), expected);
      });
    });

    test('items has no archived_at: archive state comes from events', () {
      expect(
        table('items').columns.map((c) => c.name),
        isNot(contains('archived_at')),
      );
    });

    test('no table declares id; every table gets it', () {
      for (final t in tendSchema.tables) {
        expect(
          t.columns.map((c) => c.name),
          isNot(contains('id')),
          reason: t.name,
        );
      }
    });

    test(
      'amount is real; booleans are integer; ids, dates are text (TX14-16)',
      () {
        expect(table('entries')['amount'].type, ColumnType.real);
        expect(table('reminders')['only_if_unmet'].type, ColumnType.integer);
        for (final c in ['item_id', 'occurred_on', 'recorded_at', 'op']) {
          expect(table('entries')[c].type, ColumnType.text, reason: c);
        }
      },
    );
  });

  group('indexes (spec 4.5)', () {
    for (final (name, cols) in specIndexes) {
      test('$name(${cols.join(', ')})', () {
        final found = table(name).indexes
            .any((i) => i.columns.toString() == cols.toString());
        expect(found, isTrue);
      });
    }

    test('every declared index is created in SQLite', () {
      final db = openDb();
      final created = db
          .select(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name NOT LIKE 'sqlite_%'",
          )
          .map((r) => r['name'] as String)
          .toSet();
      final declared = {
        for (final t in tendSchema.tables)
          for (final i in t.indexes) '${t.name}__${i.name}',
      };
      expect(created, declared);
    });
  });

  group('SQLite round trip', () {
    for (final t in tendSchema.tables) {
      test('${t.name} stores and returns every column', () {
        final db = openDb();
        final names = ['id', ...t.columns.map((c) => c.name)];
        final values = ['row-1', for (final c in t.columns) sampleValue(c, 1)];
        db.execute(
          'INSERT INTO ${t.name} (${names.join(', ')}) '
          'VALUES (${List.filled(names.length, '?').join(', ')})',
          values,
        );
        final row = db.select('SELECT * FROM ${t.name}').single;
        for (var i = 0; i < names.length; i++) {
          expect(row[names[i]], values[i], reason: '${t.name}.${names[i]}');
        }
      });
    }

    test('an instant and a date sort in time order as text (TX14)', () {
      final db = openDb();
      for (final (i, at) in [
        '2026-11-19T08:30:00.123Z',
        '2026-11-19T08:30:00.099Z',
        '2026-11-18T23:59:59.999Z',
      ].indexed) {
        insertRow(db, table('entries'), 'e$i', {
          'idempotency_key': 'k$i',
          'recorded_at': at,
        });
      }
      final ordered = db
          .select('SELECT recorded_at FROM entries ORDER BY recorded_at')
          .map((r) => r['recorded_at']);
      expect(ordered, [
        '2026-11-18T23:59:59.999Z',
        '2026-11-19T08:30:00.099Z',
        '2026-11-19T08:30:00.123Z',
      ]);
    });

    test('nullable columns accept null', () {
      final db = openDb();
      insertRow(db, table('pauses'), 'p1', {'item_id': null, 'to_date': null});
      final row = db.select('SELECT * FROM pauses').single;
      expect(row['item_id'], isNull);
      expect(row['to_date'], isNull);
    });
  });

  group('constraints', () {
    test('a required column refuses null', () {
      final db = openDb();
      expect(
        () => insertRow(db, table('entries'), 'e1', {'op': null}),
        throwsA(isA<SqliteException>()),
      );
    });

    test('the columns the domain leaves empty accept null', () {
      final db = openDb();
      for (final t in tendSchema.tables) {
        insertRow(db, t, 'r1', {
          for (final c in t.columns)
            if (c.nullable) c.name: null,
        });
      }
    });

    test('tables are STRICT: a value of the wrong type is refused (TX16)', () {
      final db = openDb();
      expect(
        () => insertRow(db, table('entries'), 'e1', {'amount': 'lots'}),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => insertRow(db, table('reminders'), 'r1', {'only_if_unmet': 'yes'}),
        throwsA(isA<SqliteException>()),
      );
    });

    test('E8 an idempotency key is unique in the database too', () {
      final db = openDb();
      insertRow(db, table('entries'), 'e1', {'idempotency_key': 'k'});
      expect(
        () => insertRow(db, table('entries'), 'e2', {'idempotency_key': 'k'}),
        throwsA(isA<SqliteException>()),
      );
    });

    test('there are no foreign keys: synced rows may arrive first (TX17)', () {
      final db = openDb();
      insertRow(db, table('entries'), 'e1', {'item_id': 'not-yet-here'});
      for (final t in tendSchema.tables) {
        expect(db.select('PRAGMA foreign_key_list(${t.name})'), isEmpty);
      }
    });
  });

  group('schema step (TX21)', () {
    test('creates every table and index in an empty database', () async {
      final db = sqlite3.openInMemory();
      final ran = await applySchema(_Runner(db), tendSchema);
      expect(ran.toSet(), createStatements(tendSchema).toSet());
      expect(tableNames(db), {...v01Tables, ...v02SyncTables});
    });

    test('does nothing on a current database', () async {
      final db = openDb();
      expect(await applySchema(_Runner(db), tendSchema), isEmpty);
    });

    test('adds a missing table, column and index, keeping the rows', () async {
      final db = sqlite3.openInMemory();
      db.execute('CREATE TABLE tags (id TEXT PRIMARY KEY NOT NULL) STRICT');
      db.execute("INSERT INTO tags (id) VALUES ('t1')");
      const schema = Schema([
        Table(
          'tags',
          [
            Column.text('name', nullable: true),
            Column.integer('rank', defaultValue: 0),
          ],
          indexes: [
            Index.ascending('by_name', ['name']),
          ],
        ),
        Table('item_tags', [Column.text('tag_id')]),
      ]);
      final ran = await applySchema(_Runner(db), schema);
      expect(ran, [
        'ALTER TABLE tags ADD COLUMN name TEXT',
        'ALTER TABLE tags ADD COLUMN rank INTEGER NOT NULL DEFAULT 0',
        'CREATE TABLE item_tags (id TEXT PRIMARY KEY NOT NULL, '
            'tag_id TEXT NOT NULL) STRICT',
        'CREATE INDEX IF NOT EXISTS tags__by_name ON tags (name)',
      ]);
      expect(db.select('SELECT * FROM tags').single, {
        'id': 't1',
        'name': null,
        'rank': 0,
      });
    });

    test('refuses to add a required column with no default', () async {
      final db = sqlite3.openInMemory();
      db.execute('CREATE TABLE tags (id TEXT PRIMARY KEY NOT NULL) STRICT');
      const schema = Schema([
        Table('tags', [Column.text('name')]),
      ]);
      await expectLater(
        applySchema(_Runner(db), schema),
        throwsA(isA<StateError>()),
      );
    });

    test('never drops a column the schema no longer declares', () async {
      final db = openDb();
      db.execute('ALTER TABLE tags ADD COLUMN old_column TEXT');
      await applySchema(_Runner(db), tendSchema);
      final cols = db
          .select('PRAGMA table_info(tags)')
          .map((r) => r['name'])
          .toList();
      expect(cols, contains('old_column'));
    });
  });

  group('data migrations (TX21)', () {
    final runner = _NoSql();
    Future<void> inTx(Future<void> Function(SqlRunner tx) body) => body(runner);

    test('the last migration reaches the data version', () {
      expect(dataVersion, 2);
      expect(dataMigrations.map((m) => m.toVersion), [2]);
    });

    test(
      'runs only the migrations above the current version, in order',
      () async {
        final ran = <int>[];
        final saved = <int>[];
        final reached = await migrate(
          current: 1,
          migrations: [
            DataMigration(3, (_) async => ran.add(3)),
            DataMigration(2, (_) async => ran.add(2)),
            DataMigration(1, (_) async => ran.add(1)),
          ],
          transaction: inTx,
          saveVersion: (_, v) async => saved.add(v),
        );
        expect(ran, [2, 3]);
        expect(saved, [2, 3]);
        expect(reached, 3);
      },
    );

    test('does nothing when already current', () async {
      final reached = await migrate(
        current: 2,
        migrations: [DataMigration(2, (_) async => fail('should not run'))],
        transaction: inTx,
        saveVersion: (_, _) async => fail('should not save'),
      );
      expect(reached, 2);
    });

    test(
      'a failing migration stops there and keeps the last good version',
      () async {
        final saved = <int>[];
        await expectLater(
          migrate(
            current: 1,
            migrations: [
              DataMigration(2, (_) async {}),
              DataMigration(3, (_) async => throw StateError('boom')),
              DataMigration(
                4,
                (_) async => fail('must not run after a failure'),
              ),
            ],
            transaction: inTx,
            saveVersion: (_, v) async => saved.add(v),
          ),
          throwsStateError,
        );
        expect(saved, [2]);
      },
    );

    test(
      'runs each migration and its version write inside the transaction',
      () async {
        final log = <String>[];
        await migrate(
          current: 1,
          migrations: [DataMigration(2, (_) async => log.add('run'))],
          transaction: (body) async {
            log.add('begin');
            await body(runner);
            log.add('commit');
          },
          saveVersion: (_, _) async => log.add('save'),
        );
        expect(log, ['begin', 'run', 'save', 'commit']);
      },
    );

    test(
      'N8 the migration and its version write get the transaction',
      () async {
        final tx = _NoSql();
        final seen = <SqlRunner>[];
        await migrate(
          current: 1,
          migrations: [DataMigration(2, (r) async => seen.add(r))],
          transaction: (body) => body(tx),
          saveVersion: (r, _) async => seen.add(r),
        );
        expect(seen, [same(tx), same(tx)]);
      },
    );
  });
}

/// A runner that is only passed around, never queried.
class _NoSql implements SqlRunner {
  @override
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async => const [];

  @override
  Future<void> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {}
}
