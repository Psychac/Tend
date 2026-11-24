import 'dart:convert';

import 'package:powersync_core/powersync_core.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

/// The domain rows and the stored tables are defined in two packages. These
/// tests keep them in step: each entity's row has exactly its table's columns,
/// and a row written to real SQLite reads back as the same entity.
final t0 = DateTime.utc(2026, 11, 19, 8, 30, 0, 123);
final day = LocalDate.parse('2026-11-19');

Table table(String name) => tendSchema.tables.firstWhere((t) => t.name == name);

Set<String> columns(String name) => {
  'id',
  ...table(name).columns.map((c) => c.name),
};

Database openDb() {
  final db = sqlite3.openInMemory();
  for (final sql in createStatements(tendSchema)) {
    db.execute(sql);
  }
  return db;
}

/// Writes [row] to [tableName] and reads it back as a plain map.
Map<String, Object?> viaSqlite(String tableName, Map<String, Object?> row) {
  final db = openDb();
  final names = row.keys.toList();
  db.execute(
    'INSERT INTO $tableName (${names.join(', ')}) '
    'VALUES (${List.filled(names.length, '?').join(', ')})',
    [for (final n in names) row[n]],
  );
  final back = db.select('SELECT * FROM $tableName').single;
  return {for (final n in names) n: back[n]};
}

final item = Item(
  id: 'i1',
  name: 'Water the plants',
  notes: 'Ferns need less',
  categoryId: 'c1',
  timezone: 'Asia/Kolkata',
  createdBy: 'u1',
  createdAt: t0,
  presetId: 'water-plants',
);

final version = ItemVersion(
  id: 'v1',
  itemId: 'i1',
  effectiveFrom: day,
  tracks: [Track.check()],
  schedule: Schedule(Every(1, EveryUnit.week, day), slots: const ['morning']),
  extra: const {'k': 1},
  createdAt: t0,
  createdBy: 'u1',
);

final entry = Entry(
  id: 'e1',
  userId: 'u1',
  deviceId: 'd1',
  itemId: 'i1',
  op: EntryOp.add,
  amount: 2,
  occurredOn: day,
  recordedAt: t0,
  tz: 'Asia/Kolkata',
  idempotencyKey: 'k1',
);

void main() {
  // name, the row the domain writes
  final rows = <(String, Map<String, Object?>)>[
    ('items', item.toRow()),
    ('item_versions', version.toRow()),
    ('entries', entry.toRow()),
    (
      'item_events',
      ItemEvent(
        id: 'ev1',
        itemId: 'i1',
        kind: ItemEventKind.archive,
        onDate: day,
        recordedAt: t0,
        userId: 'u1',
      ).toRow(),
    ),
    (
      'pauses',
      Pause(id: 'p1', from: day, createdAt: t0, createdBy: 'u1').toRow(),
    ),
    (
      'occurrence_overrides',
      OccurrenceOverride(
        id: 'o1',
        itemId: 'i1',
        originalPeriodStart: day,
        action: OverrideAction.move,
        newDate: day.addDays(1),
        createdAt: t0,
        createdBy: 'u1',
      ).toRow(),
    ),
    (
      'reminders',
      Reminder(
        id: 'r1',
        itemId: 'i1',
        rule: const AtTime('07:30'),
        repeat: const ReminderRepeat(everyMinutes: 10, times: 2),
        updatedAt: t0,
      ).toRow(),
    ),
    (
      'categories',
      const Category(
        id: 'c1',
        name: 'Home',
        color: '#fff',
        sortOrder: 2,
        createdBy: 'u1',
      ).toRow(),
    ),
    ('tags', const Tag(id: 't1', name: 'daily', createdBy: 'u1').toRow()),
    (
      'settings',
      SettingRow(
        userId: 'u1',
        key: 'dayStartHour',
        value: 4,
        updatedAt: t0,
      ).toRow(),
    ),
    (
      'scheduled_notifications',
      ScheduledNotification(
        key: 'i1|2026-11-19|-|r1|0',
        id: 123,
        reminderId: 'r1',
        itemId: 'i1',
        occurrenceKey: day,
        scheduledFor: t0,
      ).toRow(),
    ),
  ];

  group('row keys match the table columns', () {
    for (final (name, row) in rows) {
      test(name, () {
        expect(row.keys.toSet(), columns(name));
      });
    }
  });

  group('a row survives a real SQLite round trip', () {
    for (final (name, row) in rows) {
      test('$name stores and returns the same values', () {
        expect(viaSqlite(name, row), row);
      });
    }

    test('items come back as the same item', () {
      final back = Item.fromRow(viaSqlite('items', item.toRow()));
      expect(back.toRow(), item.toRow());
    });

    test('versions come back with their JSON columns intact', () {
      final back = ItemVersion.fromRow(
        viaSqlite('item_versions', version.toRow()),
      );
      expect(back.toRow(), version.toRow());
      expect(back.schedule.slots, ['morning']);
    });

    test('E4 an amount of 2 comes back as 2.0 and reads as an entry', () {
      final back = Entry.fromRow(viaSqlite('entries', entry.toRow()));
      expect(back.amount, 2);
      expect(back.toRow(), entry.toRow());
    });

    test('L2 an open pause keeps a null item and a null end', () {
      final pause = Pause(id: 'p1', from: day, createdAt: t0, createdBy: 'u1');
      final back = Pause.fromRow(viaSqlite('pauses', pause.toRow()));
      expect(back.itemId, isNull);
      expect(back.to, isNull);
    });

    test('RM2 a reminder keeps only_if_unmet as an integer', () {
      final row = viaSqlite(
        'reminders',
        Reminder(
          id: 'r1',
          itemId: 'i1',
          rule: const AtTime('07:30'),
          updatedAt: t0,
        ).toRow(),
      );
      expect(row['only_if_unmet'], 1);
      expect(Reminder.fromRow(row).onlyIfUnmet, isTrue);
    });
  });

  group('settings rows (4.6)', () {
    test('every setting key becomes a settings row and loads back', () {
      final settings = UserSettings(
        homeTimezone: 'Asia/Kolkata',
        dayStartHour: 4,
        weekStart: DateTime.sunday,
      );
      final db = openDb();
      for (final e in settings.toKeyValues().entries) {
        db.execute(
          'INSERT INTO settings (id, user_id, key, value, updated_at) '
          'VALUES (?, ?, ?, ?, ?)',
          ['u1:${e.key}', 'u1', e.key, jsonEncode(e.value), formatInstant(t0)],
        );
      }
      final loaded = {
        for (final r in db.select('SELECT key, value FROM settings'))
          r['key'] as String: jsonDecode(r['value'] as String),
      };
      expect(
        UserSettings.fromKeyValues(loaded).toKeyValues(),
        settings.toKeyValues(),
      );
    });
  });
}
