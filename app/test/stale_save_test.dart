import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/data/store.dart';
import 'package:tend/state/controller.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart' show preset, t0;

/// Saves from a screen whose data is older than the database (tech spec
/// TX82), on the real store and a real file: what happens when a reminder's
/// Done is written by a background isolate while the app is open, and what
/// will happen when sync writes rows.

/// [TendStore] over [TendDataStore], like the app's `SqliteStore` but on a
/// path of the test's choosing.
class _FileStore extends TendStore {
  _FileStore._(this.database, this.data);

  static Future<_FileStore> open(String path) async {
    final database = await SqliteTendDatabase.open(path);
    var n = 0;
    final data = TendDataStore(database, newId: () => 'dev${n++}');
    await data.open();
    return _FileStore._(database, data);
  }

  final SqliteTendDatabase database;
  final TendDataStore data;

  /// Fails the next save, once.
  bool failNextSave = false;

  @override
  Future<TendBackup> load() => data.load();

  @override
  Future<void> save(TendBackup next, {TendBackup? base}) {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('disk full');
    }
    return data.save(next, base: base);
  }

  @override
  Future<void> appendEntries(List<Entry> entries, TendBackup next) =>
      data.appendEntries(entries);
}

void main() {
  late Directory dir;
  late String path;
  final opened = <_FileStore>[];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tend_stale_');
    path = '${dir.path}${Platform.pathSeparator}tend.sqlite';
  });
  tearDown(() async {
    for (final s in opened) {
      await s.database.close();
    }
    opened.clear();
    await dir.delete(recursive: true);
  });

  Future<(TendController, _FileStore)> app() async {
    final store = await _FileStore.open(path);
    opened.add(store);
    final c = TendController(store: store, timezone: 'UTC', clock: () => t0);
    await c.load();
    return (c, store);
  }

  test(
    'TX82 a Done written in the background survives the app\'s next save',
    () async {
      final (ui, store) = await app();
      final item = await ui.addFromPreset(preset('walk'));

      // A reminder's Done, in a "background isolate": its own controller over
      // its own connection to the same file.
      final (bg, _) = await app();
      await bg.markDone(bg.reads.viewFor(bg.reads.itemById(item.id)!));

      // The app, which has not reloaded, renames the item: a full save.
      final changed = await ui.updateItem(
        ui.reads.itemById(item.id)!,
        name: 'Ferns',
        schedule: currentVersion(
          ui.reads.itemById(item.id)!,
          ui.today,
        ).schedule,
      );

      expect(changed, isTrue);
      expect(ui.saveFailed, isFalse);
      final stored = await store.load();
      expect(stored.items.single.name, 'Ferns');
      expect(stored.entries, hasLength(1));
    },
  );

  test('a failed save is carried by the next one', () async {
    final (ui, store) = await app();
    final item = await ui.addFromPreset(preset('walk'));
    final schedule = currentVersion(item, ui.today).schedule;

    store.failNextSave = true;
    await ui.updateItem(item, name: 'First', schedule: schedule);
    expect(ui.saveFailed, isTrue);

    await ui.archive(ui.reads.itemById(item.id)!);
    expect(ui.saveFailed, isFalse);
    final stored = await store.load();
    expect(stored.items.single.name, 'First');
    expect(stored.events, hasLength(1));
  });

  test('changes made in quick succession are saved in order', () async {
    final (ui, store) = await app();
    final item = await ui.addFromPreset(preset('walk'));
    final schedule = currentVersion(item, ui.today).schedule;

    final first = ui.updateItem(item, name: 'One', schedule: schedule);
    final second = ui.updateItem(
      ui.reads.itemById(item.id)!,
      name: 'Two',
      schedule: schedule,
    );
    await Future.wait([first, second]);

    expect((await store.load()).items.single.name, 'Two');
    expect(ui.saveFailed, isFalse);
  });

  test('a reload waits for the saves already under way', () async {
    final (ui, _) = await app();
    final adding = ui.addFromPreset(preset('walk'));
    final reloading = ui.load();
    await Future.wait([adding, reloading]);
    expect(ui.items, hasLength(1));
  });
}
