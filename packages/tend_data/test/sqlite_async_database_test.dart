import 'dart:io';

import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

/// The phone's database (TX30) on a real file: the store opens it, creates
/// its tables (TX21), writes in transactions (TX31) and reopens it.
void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('tend_db_'));
  tearDown(() async => dir.delete(recursive: true));

  String path() => '${dir.path}${Platform.pathSeparator}tend.sqlite';
  var n = 0;
  String newId() => 'id${n++}';

  test(
    'the store creates its tables in a new file and keeps its device id',
    () async {
      final db = await SqliteTendDatabase.open(path());
      final store = TendDataStore(db, newId: newId);
      await store.open();
      final device = await store.deviceId();
      final tables = await db.getAll(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((r) => r['name']).toSet(),
        containsAll(tendSchema.tables.map((t) => t.name)),
      );
      await db.close();

      final again = await SqliteTendDatabase.open(path());
      final reopened = TendDataStore(again, newId: newId);
      await reopened.open();
      expect(await reopened.deviceId(), device);
      await again.close();
    },
  );

  test('TX31 a transaction that throws writes nothing', () async {
    final db = await SqliteTendDatabase.open(path());
    await TendDataStore(db, newId: newId).open();
    await expectLater(
      db.transaction((tx) async {
        await tx.execute(
          "INSERT INTO tags (id, name, created_by) VALUES ('t1', 'a', 'u')",
        );
        throw StateError('boom');
      }),
      throwsStateError,
    );
    expect(await db.getAll('SELECT * FROM tags'), isEmpty);
    await db.close();
  });

  test('a saved backup reads back the same after reopening', () async {
    final db = await SqliteTendDatabase.open(path());
    final store = TendDataStore(db, newId: newId);
    await store.open();
    final data = TendBackup(
      tags: [const Tag(id: 't1', name: 'home', createdBy: 'u1')],
    );
    await store.save(data);
    await db.close();

    final again = await SqliteTendDatabase.open(path());
    final reopened = TendDataStore(again, newId: newId);
    await reopened.open();
    expect((await reopened.load()).tags.single.name, 'home');
    await again.close();
  });
}
