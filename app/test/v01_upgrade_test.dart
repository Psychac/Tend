import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tend/data/sqlite_store.dart';
import 'package:tend/state/controller.dart';
import 'package:tend_data/tend_data.dart';

import 'support/fixtures.dart' show make;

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

  Future<TendController> controllerOver(SqliteStore s) =>
      make(store: s, clock: () => t0);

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
    expect(
      await s.database.getAll(
        "SELECT value FROM local_state WHERE id = 'device_id'",
      ),
      device,
    );
    expect((await controllerOver(s)).items, hasLength(6));
  });

  test('TX87 the start after the move deletes tend.db.v01, and keeps the '
      'things', () async {
    File(fixture).copySync(old());
    final first = await open();
    expect(File(retired()).existsSync(), isTrue); // kept for one start
    await first.close();
    for (final suffix in ['-wal', '-shm']) {
      File('${retired()}$suffix').writeAsStringSync('');
    }

    final s = await open();
    final left = [for (final f in dir.listSync()) p.basename(f.path)];
    expect(left.where((n) => n.startsWith(v01FileName)), isEmpty);
    expect((await controllerOver(s)).items, hasLength(6));
  });

  test('TX87 a tend.db.v01 this phone did not move is left alone', () async {
    File(fixture).copySync(retired());
    final s = await open();
    expect(s.v01Move, V01Move.nothing);
    expect(File(retired()).existsSync(), isTrue);
  });

  test('TX87 a rename that failed is done at the next start, and the file '
      'kept for that one too', () async {
    File(fixture).copySync(old());
    final first = await open();
    await first.close();
    File(retired()).renameSync(old());

    final second = await open();
    expect(second.v01Move, V01Move.alreadyMoved);
    expect(File(old()).existsSync(), isFalse);
    expect(File(retired()).existsSync(), isTrue);
    await second.close();

    await open();
    expect(File(retired()).existsSync(), isFalse);
  });

  test('TX86 TX87 erasing the phone erases the v0.1 file too, and nothing '
      'comes back', () async {
    for (final name in [v01FileName, v01RetiredName]) {
      File(fixture).copySync(old());
      final s = await open();
      await s.close();
      // Also when the rename had failed.
      File(retired()).renameSync(p.join(dir.path, name));
      final again = await SqliteStore.open(folder: dir.path, clock: () => t0);
      await again.erase();
      expect(File(old()).existsSync(), isFalse);
      expect(File(retired()).existsSync(), isFalse);
      await again.close();

      final after = await open();
      expect(after.v01Move, V01Move.nothing);
      expect((await controllerOver(after)).items, isEmpty);
      await after.close();
    }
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
