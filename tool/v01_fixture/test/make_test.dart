// Run by tool/v01_fixture/make.sh in a scratch project, not by the
// app or the checks.
// Writes a v0.1.0 database the way the v0.1.0 app did: v0.1's own
// controller and store over a real PowerSync database. The result is the
// fixture for the v0.1 move (TX87).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:v01gen/controller.dart';
import 'package:v01gen/powersync_store.dart';

void main() {
  test('make the v0.1 fixture', () async {
    final out = Platform.environment['V01_OUT']!;
    Directory(out).createSync(recursive: true);
    for (final f in ['tend.db', 'tend.db-wal', 'tend.db-shm']) {
      final file = File('$out/$f');
      if (file.existsSync()) file.deleteSync();
    }
    var now = DateTime.utc(2026, 11, 20, 8);
    final store = await PowerSyncStore.open(dirPath: out);
    final c = TendController(
      store: store,
      timezone: 'Asia/Kolkata',
      clock: () => now,
    );
    await c.load();

    Preset preset(String id) => presets.firstWhere((p) => p.id == id);
    final gym = await c.addFromPreset(preset('gym'));
    final water = await c.addFromPreset(preset('water'));
    final plants = await c.addFromPreset(preset('plants'));
    final backup = await c.addFromPreset(preset('backup'));
    final birthday = await c.addFromPreset(preset('birthday'));
    // An item with two times of day and its reminders.
    final vitamins = (await c.addItem(
      name: 'Vitamins',
      schedule: const Schedule(
        Weekdays({1, 2, 3, 4, 5, 6, 7}),
        slots: ['08:00', '20:00'],
      ),
      reminder: const ReminderChoice(),
    ))!;

    // Three weeks of use.
    for (var d = 0; d < 21; d++) {
      now = DateTime.utc(2026, 11, 20 + d, 8);
      c.refresh();
      if (d % 2 == 0) await c.markDone(c.viewFor(c.itemById(gym.id)!));
      final w = c.viewFor(c.itemById(water.id)!);
      await c.markDone(w, amount: 1 + d % 3);
      if (d % 5 == 4) await c.markDone(c.viewFor(c.itemById(plants.id)!));
      if (d % 3 != 2) {
        await c.markDone(c.viewFor(c.itemById(vitamins.id)!), slot: '08:00');
      }
      if (d == 7) await c.skip(c.viewFor(c.itemById(gym.id)!));
      if (d == 9) {
        final e = await c.markDone(c.viewFor(c.itemById(gym.id)!));
        if (e != null) await c.undo(e);
      }
      if (d == 12) {
        await c.markDoneOn(
          c.viewFor(c.itemById(gym.id)!),
          LocalDate(2026, 12, 1),
        );
      }
    }
    final w = c.itemById(water.id)!;
    await c.updateItem(
      w,
      name: 'Water, 8 glasses',
      schedule: c.viewFor(w).version.schedule,
    );
    await c.pause(c.itemById(backup.id)!, until: LocalDate(2026, 12, 20));
    await c.archive(c.itemById(birthday.id)!);
    await c.saveSettings(c.settings.copyWith(weekStart: DateTime.sunday));
    await store.recordScheduled(
      add: [
        ScheduledNotification(
          key: 'n-gym-1',
          id: 101,
          reminderId: 'reminder-gym',
          itemId: gym.id,
          occurrenceKey: LocalDate(2026, 12, 11),
          scheduledFor: DateTime.utc(2026, 12, 11, 3, 30),
        ),
        ScheduledNotification(
          key: 'n-water-1',
          id: 102,
          reminderId: 'reminder-water',
          itemId: water.id,
          occurrenceKey: LocalDate(2026, 12, 11),
          scheduledFor: DateTime.utc(2026, 12, 11, 4),
        ),
      ],
    );

    // What the move must keep, read through PowerSync's views.
    final db = store.database;
    final tables = [
      'items', 'item_versions', 'entries', 'item_events', 'pauses',
      'occurrence_overrides', 'settings', 'categories', 'tags', 'item_tags',
      'reminders', 'local_state', 'scheduled_notifications', 'period_cache',
    ];
    final ids = <String, List<String>>{};
    for (final t in tables) {
      final rows = await db.getAll('SELECT id FROM "$t" ORDER BY id');
      ids[t] = [for (final r in rows) r['id'] as String];
    }
    final device = await db.getAll(
      "SELECT value FROM local_state WHERE id = 'device_id'",
    );
    File('$out/expected.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'deviceId': device.single['value'],
        'ids': ids,
        'export': exportData(c.data, exportedAt: now),
      }),
    );
    await store.close();
  });
}
