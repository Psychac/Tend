import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

/// The one-time move of v0.1 data (tech spec TX87), on a real v0.1.0
/// database: `fixtures/v01/tend.db` was written by v0.1.0's own controller
/// and store over PowerSync (`tool/v01_fixture/make.sh`), and
/// `expected.json` is what v0.1.0 read back from it.
void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('tend_v01_'));
  tearDown(() async => dir.delete(recursive: true));

  final sep = Platform.pathSeparator;
  final fixtures = '${Directory.current.path}${sep}test${sep}fixtures${sep}v01';
  final expected = jsonDecode(
    File('$fixtures${sep}expected.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final expectedIds = (expected['ids']! as Map<String, Object?>).map(
    (k, v) => MapEntry(k, [...(v! as List).cast<String>()]),
  );
  final t0 = DateTime.utc(2026, 12, 21, 9);
  var n = 0;
  String newId() => 'new-${n++}';

  /// v0.1's rows, read from a copy of the fixture with the app's SQLite.
  Future<V01Rows> fixtureRows() async {
    final copy = File('$fixtures${sep}tend.db')
        .copySync('${dir.path}${sep}old.db');
    final old = await SqliteTendDatabase.open(copy.path);
    try {
      return await readV01(old);
    } finally {
      await old.close();
    }
  }

  TendDataStore storeOn(TendDatabase db) =>
      TendDataStore(db, newId: newId, clock: () => t0);

  Future<(SqliteTendDatabase, TendDataStore)> fresh([
    String name = 'tend.sqlite',
  ]) async {
    final db = await SqliteTendDatabase.open('${dir.path}$sep$name');
    addTearDown(db.close);
    return (db, storeOn(db));
  }

  Future<List<String>> idsOf(SqlRunner db, String table) async => [
    for (final r in await db.getAll('SELECT id FROM "$table" ORDER BY id'))
      r['id']! as String,
  ];

  test(
    'PowerSync\'s views read with plain SQLite give every v0.1 row',
    () async {
      final rows = await fixtureRows();
      for (final t in v01Tables) {
        expect(
          [for (final r in rows[t]!) r['id']]..sort(),
          expectedIds[t],
          reason: t,
        );
      }
      expect(rows['entries'], hasLength(greaterThan(40)));
    },
  );

  test(
    'TX87 moves every row, the device id and the scheduled reminders',
    () async {
      final rows = await fixtureRows();
      final (db, store) = await fresh();
      expect(await store.open(v01: () async => rows), V01Move.moved);

      for (final t in v01Tables) {
        expect(await idsOf(db, t), containsAll(expectedIds[t]!), reason: t);
        if (t != 'local_state') {
          expect(
            await idsOf(db, t),
            hasLength(expectedIds[t]!.length),
            reason: t,
          );
        }
      }
      expect(await store.deviceId(), expected['deviceId']);
      final scheduled = await store.scheduledNotifications();
      expect(scheduled.map((s) => s.key).toSet(), {'n-gym-1', 'n-water-1'});

      // What v0.1 read back is what this version reads back, but for the
      // entries' `this-device` placeholder, which data version 2 replaces
      // with the phone's own id.
      final data = await store.load();
      final before = (expected['export']! as Map)['data']! as Map;
      final after = exportData(data, exportedAt: t0)['data']! as Map;
      for (final section in before.keys) {
        final want = section == 'entries'
            ? [
                for (final e in before[section] as List)
                  // `line_id` came with lists (v1.x) and is empty here.
                  SplayTreeMap<String, Object?>.of({
                    ...(e as Map).cast<String, Object?>(),
                    'device_id': expected['deviceId'],
                    'line_id': null,
                  }),
              ]
            : before[section];
        expect(
          jsonEncode(after[section]),
          jsonEncode(want),
          reason: section as String,
        );
      }
      expect(
        (before['entries'] as List).map((e) => (e as Map)['device_id']).toSet(),
        {'this-device'},
        reason: 'the fixture is what v0.1 wrote',
      );

      // Moved before any account: nothing waits to be uploaded (TX70).
      expect(await store.outbox(), isEmpty);
      final mark = jsonDecode(
        (await readLocalState(db, movedFromV01Key))!,
      ) as Map<String, Object?>;
      expect((mark['rows']! as Map)['entries'], expectedIds['entries']!.length);
    },
  );

  test('TX87 runs once: a later open does not read v0.1 again', () async {
    final rows = await fixtureRows();
    final (db, store) = await fresh();
    await store.open(v01: () async => rows);
    var read = false;
    final again = storeOn(db);
    expect(
      await again.open(
        v01: () async {
          read = true;
          return rows;
        },
      ),
      V01Move.alreadyMoved,
    );
    expect(read, isFalse);
    expect(await idsOf(db, 'items'), hasLength(expectedIds['items']!.length));
  });

  test(
    'TX87 without a v0.1 file there is nothing to move and no mark',
    () async {
      final (db, store) = await fresh();
      expect(await store.open(v01: () async => null), V01Move.nothing);
      expect(await readLocalState(db, movedFromV01Key), isNull);
    },
  );

  test('TX87 the v0.1 device id replaces one given to a new file', () async {
    final rows = await fixtureRows();
    final (db, store) = await fresh();
    await store.open();
    expect(await store.deviceId(), isNot(expected['deviceId']));
    final again = storeOn(db);
    expect(await again.open(v01: () async => rows), V01Move.moved);
    expect(await again.deviceId(), expected['deviceId']);
  });

  test('TX87 never mixes v0.1 into a database that has things', () async {
    final rows = await fixtureRows();
    final (db, store) = await fresh();
    await store.open();
    await db.execute(
      'INSERT INTO items (id, structure, name, timezone, mode, created_by, '
      "created_at, colour, icon) VALUES ('mine', 'single', 'Mine', 'UTC', "
      "'solo', 'local', '2026-12-20T00:00:00Z', 'teal', 'dot')",
    );
    final again = storeOn(db);
    expect(await again.open(v01: () async => rows), V01Move.notEmpty);
    expect(await idsOf(db, 'items'), ['mine']);
    expect(await idsOf(db, 'entries'), isEmpty);
    expect(await readLocalState(db, movedFromV01Key), isNull);
  });

  test('TX87 a failed move writes nothing, and runs again next time', () async {
    final rows = await fixtureRows();
    final broken = {
      ...rows,
      'entries': [
        ...rows['entries']!,
        {...rows['entries']!.first, 'id': 'odd', 'no_such_column': 'x'},
      ],
    };
    final (db, store) = await fresh();
    await expectLater(
      store.open(v01: () async => broken),
      throwsA(isA<StorageViolation>().having((v) => v.rule, 'rule', 'TX87')),
    );
    // The tables are there, and nothing of v0.1 is in them.
    for (final t in v01Tables) {
      if (t != 'local_state') expect(await idsOf(db, t), isEmpty, reason: t);
    }
    expect(await readLocalState(db, movedFromV01Key), isNull);

    final again = storeOn(db);
    expect(await again.open(v01: () async => rows), V01Move.moved);
    expect(
      await idsOf(db, 'entries'),
      hasLength(expectedIds['entries']!.length),
    );
  });

  test(
    'TX87 two openers at once: one moves, the other finds it done',
    () async {
      final rows = await fixtureRows();
      final (_, a) = await fresh();
      final b = await SqliteTendDatabase.open('${dir.path}${sep}tend.sqlite');
      addTearDown(b.close);
      final results = await Future.wait([
        a.open(v01: () async => rows),
        storeOn(b).open(v01: () async => rows),
      ]);
      expect(results.toSet(), {V01Move.moved, V01Move.alreadyMoved});
      expect(
        await idsOf(b, 'entries'),
        hasLength(expectedIds['entries']!.length),
      );
    },
  );
}
