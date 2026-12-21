import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tend/state/controller.dart';
import 'package:tend/state/sqlite_store.dart';
import 'package:tend_data/tend_data.dart';

/// Upgrading a phone from 0.1.0 (tech spec TX87): the app opens its
/// database where v0.1's `tend.db` lies, a real v0.1.0 file written by
/// v0.1.0's own code (`tool/v01_fixture/make.sh`).
void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('tend_up_'));
  tearDown(() async => dir.delete(recursive: true));

  final fixture = p.join(
    Directory.current.path,
    '..',
    'packages',
    'tend_data',
    'test',
    'fixtures',
    'v01',
    'tend.db',
  );
  final t0 = DateTime.utc(2026, 12, 21, 9);
  String old() => p.join(dir.path, v01FileName);
  String retired() => p.join(dir.path, v01RetiredName);

  Future<SqliteStore> open() async {
    final s = await SqliteStore.open(folder: dir.path, clock: () => t0);
    addTearDown(s.close);
    return s;
  }

  Future<TendController> controllerOver(SqliteStore s) async {
    final c = TendController(store: s, timezone: 'UTC', clock: () => t0);
    await c.load();
    return c;
  }

  test('TX87 an upgraded phone keeps its things and retires tend.db', () async {
    File(fixture).copySync(old());
    final s = await open();
    expect(s.v01Move, V01Move.moved);
    expect(File(old()).existsSync(), isFalse);
    expect(File(retired()).existsSync(), isTrue);

    final c = await controllerOver(s);
    expect(c.loadFailed, isFalse);
    expect(c.items, hasLength(6));
    expect(c.items.map((i) => i.name), contains('Water, 8 glasses'));
    expect(c.data.entries, hasLength(greaterThan(40)));
    expect(await s.scheduled(), hasLength(2));
  });

  test('TX87 the next start finds the move done', () async {
    File(fixture).copySync(old());
    final first = await open();
    final device = await first.database.getAll(
      "SELECT value FROM local_state WHERE id = 'device_id'",
    );
    await first.close();

    final s = await open();
    expect(s.v01Move, V01Move.alreadyMoved);
    expect(File(retired()).existsSync(), isTrue);
    expect(
      await s.database.getAll(
        "SELECT value FROM local_state WHERE id = 'device_id'",
      ),
      device,
    );
    expect((await controllerOver(s)).items, hasLength(6));
  });

  test('TX87 a new phone has nothing to move', () async {
    final s = await open();
    expect(s.v01Move, V01Move.nothing);
    expect((await controllerOver(s)).loadFailed, isFalse);
  });

  test('TX87 an unreadable tend.db: nothing is lost, the app says so, and '
      'Try again moves it', () async {
    File(old()).writeAsStringSync('not a database');
    final s = await open();
    final c = await controllerOver(s);
    expect(c.loadFailed, isTrue);
    expect(c.canWrite, isFalse);
    expect(File(old()).readAsStringSync(), 'not a database');
    expect(File(retired()).existsSync(), isFalse);

    // The file is put right (say, the move code is fixed); Try again.
    File(fixture).copySync(old());
    await c.load();
    expect(c.loadFailed, isFalse);
    expect(c.items, hasLength(6));
    expect(File(retired()).existsSync(), isTrue);
  });
}
