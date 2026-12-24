import 'dart:convert';

import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'sqlite_database.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

/// An export as it reads back from its file.
Object? jsonDecodeExport(Map<String, Object?> j) => jsonDecode(jsonEncode(j));
final t0 = DateTime.utc(2026, 11, 17, 9);

int _n = 0;
String nid() => 'id${++_n}';

Item item(
  String id, {
  ItemMode mode = ItemMode.justMe,
  String createdBy = 'u1',
  List<String> tags = const [],
  String? categoryId,
}) => Item(
  id: id,
  name: 'Item $id',
  timezone: 'Asia/Kolkata',
  mode: mode,
  createdBy: createdBy,
  createdAt: t0,
  tags: tags,
  categoryId: categoryId,
  presetId: 'water',
);

ItemVersion version(
  String itemId, {
  String? id,
  String from = '2026-11-01',
  Schedule? schedule,
  List<Track>? tracks,
}) => ItemVersion(
  id: id ?? 'v-$itemId',
  itemId: itemId,
  effectiveFrom: d(from),
  tracks: tracks ?? [Track.check()],
  schedule: schedule ?? Schedule(Every(1, EveryUnit.day, d('2026-11-01'))),
  extra: const {'k': 1},
  createdAt: t0,
  createdBy: 'u1',
);

Entry entry(
  String id,
  String itemId, {
  String? key,
  EntryOp op = EntryOp.add,
  num? amount = 1,
  String? voids,
  String? supersedes,
  int sec = 0,
  String device = 'd1',
}) => Entry(
  id: id,
  userId: 'u1',
  deviceId: device,
  itemId: itemId,
  op: op,
  amount: op == EntryOp.add ? amount : null,
  occurredOn: d('2026-11-16'),
  occurredAt: t0,
  recordedAt: t0.add(Duration(seconds: sec)),
  tz: 'UTC',
  idempotencyKey: key ?? 'key-$id',
  voids: voids,
  supersedes: supersedes,
  note: 'n',
);

TendBackup base({
  List<Entry>? entries,
  List<Item>? items,
  List<ItemVersion>? versions,
}) => TendBackup(
  items: items ?? [item('i1')],
  versions: versions ?? [version('i1')],
  entries: entries ?? [entry('e1', 'i1')],
);

TendBackup with_(
  TendBackup b, {
  List<Category>? categories,
  List<Tag>? tags,
  List<Item>? items,
  List<ItemVersion>? versions,
  List<ItemEvent>? events,
  List<Entry>? entries,
  List<Pause>? pauses,
  List<OccurrenceOverride>? overrides,
  List<Reminder>? reminders,
  List<SettingRow>? settings,
}) => TendBackup(
  categories: categories ?? b.categories,
  tags: tags ?? b.tags,
  items: items ?? b.items,
  versions: versions ?? b.versions,
  events: events ?? b.events,
  entries: entries ?? b.entries,
  pauses: pauses ?? b.pauses,
  overrides: overrides ?? b.overrides,
  reminders: reminders ?? b.reminders,
  settings: settings ?? b.settings,
);

Future<(SqliteTestDatabase, TendDataStore)> open({
  DateTime Function()? clock,
}) async {
  final db = SqliteTestDatabase();
  final store = TendDataStore(db, newId: nid, clock: clock ?? () => t0);
  await store.open();
  return (db, store);
}

Future<StorageViolation> refused(Future<void> Function() f) async {
  try {
    await f();
  } on StorageViolation catch (e) {
    return e;
  }
  fail('expected a StorageViolation');
}

Future<int> count(SqliteTestDatabase db, String table) async =>
    (await db.getAll('SELECT COUNT(*) AS n FROM $table')).single['n'] as int;

void main() {
  group('opening (TX21, TX22)', () {
    test('first use records the data version and a device id', () async {
      final (_, s) = await open();
      expect(await s.localState('schema_version'), '$dataVersion');
      expect(await s.deviceId(), isNotEmpty);
    });

    test('opening again keeps the same device id', () async {
      final (db, s) = await open();
      final id = await s.deviceId();
      final again = TendDataStore(db, newId: nid);
      await again.open();
      expect(await again.deviceId(), id);
    });

    test('TX22 data from a newer app is refused', () async {
      final (db, s) = await open();
      await s.setLocalState('schema_version', '${dataVersion + 1}');
      final e = await refused(() => TendDataStore(db, newId: nid).open());
      expect(e.rule, 'TX22');
    });

    test('an empty database loads as no data', () async {
      final (_, s) = await open();
      expect((await s.load()).isEmpty, isTrue);
    });
  });

  group('saving and loading', () {
    test('everything round trips', () async {
      final (_, s) = await open();
      final b = TendBackup(
        categories: const [
          Category(
            id: 'c1',
            name: 'Home',
            createdBy: 'u1',
            sortOrder: 2,
            color: '#fff',
          ),
        ],
        tags: const [Tag(id: 't1', name: 'daily', createdBy: 'u1')],
        items: [
          item('i1', tags: ['t1'], categoryId: 'c1'),
        ],
        versions: [version('i1')],
        events: [
          ItemEvent(
            id: 'ev1',
            itemId: 'i1',
            kind: ItemEventKind.archive,
            onDate: d('2026-11-10'),
            recordedAt: t0,
            userId: 'u1',
          ),
        ],
        entries: [entry('e1', 'i1', amount: 1.5)],
        pauses: [
          Pause(
            id: 'p1',
            from: d('2026-12-01'),
            createdAt: t0,
            createdBy: 'u1',
          ),
        ],
        overrides: [
          OccurrenceOverride(
            id: 'o1',
            itemId: 'i1',
            originalPeriodStart: d('2026-11-18'),
            action: OverrideAction.move,
            newDate: d('2026-11-19'),
            createdAt: t0,
            createdBy: 'u1',
          ),
        ],
        reminders: [
          Reminder(
            id: 'r1',
            itemId: 'i1',
            rule: const AtSlot('morning'),
            repeat: const ReminderRepeat(everyMinutes: 10, times: 2),
            updatedAt: t0,
          ),
        ],
        settings: SettingRow.of('u1', UserSettings(dayStartHour: 4), t0),
      );
      await s.save(b);
      final back = await s.load();
      expect(
        exportData(back, exportedAt: t0).toString(),
        exportData(b, exportedAt: t0).toString(),
      );
      expect(back.items.single.tags, ['t1']);
      expect(back.entries.single.amount, 1.5);
      expect(back.pauses.single.itemId, isNull);
    });

    test('saving the same state again changes nothing', () async {
      final (db, s) = await open();
      await s.save(base());
      final before = await count(db, 'entries');
      await s.save(base());
      expect(await count(db, 'entries'), before);
    });

    test('new entries are appended', () async {
      final (db, s) = await open();
      final b = base();
      await s.save(b);
      await s.save(
        with_(b, entries: [...b.entries, entry('e2', 'i1', sec: 1)]),
      );
      expect(await count(db, 'entries'), 2);
    });

    test('entries load in fold order', () async {
      final (_, s) = await open();
      final b = base(
        entries: [
          entry('b', 'i1', sec: 2),
          entry('a', 'i1', sec: 1),
          entry('c', 'i1', sec: 2, device: 'a'),
        ],
      );
      await s.save(b);
      expect((await s.load()).entries.map((e) => e.id), ['a', 'c', 'b']);
    });

    test('a loaded backup can be saved straight back', () async {
      final (_, s) = await open();
      await s.save(base());
      await s.save(await s.load());
    });
  });

  group('saving from a stale state (TX82)', () {
    // `b` is what the screen loaded; something else then writes to the
    // database (a background isolate today, sync later); the screen saves
    // its own change from `b`.
    Reminder reminder(String id) => Reminder(
      id: id,
      itemId: 'i1',
      rule: const AtSlot('morning'),
      updatedAt: t0,
    );

    test('rows added underneath are kept', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      await s.appendEntries([entry('e2', 'i1', sec: 1)]);

      await s.save(
        with_(b, entries: [...b.entries, entry('e3', 'i1', sec: 2)]),
        base: b,
      );

      expect((await s.load()).entries.map((e) => e.id), ['e1', 'e2', 'e3']);
    });

    test(
      'without a base, the same save is refused (the old behaviour)',
      () async {
        final (_, s) = await open();
        final b = base();
        await s.save(b);
        await s.appendEntries([entry('e2', 'i1', sec: 1)]);

        final e = await refused(
          () => s.save(
            with_(b, entries: [...b.entries, entry('e3', 'i1', sec: 2)]),
          ),
        );
        expect(e.rule, 'TX12');
      },
    );

    test('only the columns the screen changed are written', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      final i1 = b.items.single;
      await s.save(with_(b, items: [i1.copyWith(name: 'Renamed elsewhere')]));

      await s.save(
        with_(b, items: [i1.copyWith(colour: 'teal')]),
        base: b,
      );

      final now = (await s.load()).items.single;
      expect(now.name, 'Renamed elsewhere');
      expect(now.colour, 'teal');
    });

    test('a column both changed takes the screen\'s value', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      final i1 = b.items.single;
      await s.save(with_(b, items: [i1.copyWith(name: 'Elsewhere')]));

      await s.save(
        with_(b, items: [i1.copyWith(name: 'Here')]),
        base: b,
      );

      expect((await s.load()).items.single.name, 'Here');
    });

    test('a changed tag set merges like any other column', () async {
      final (_, s) = await open();
      final b = with_(
        base(),
        tags: const [
          Tag(id: 't1', name: 'home', createdBy: 'u1'),
          Tag(id: 't2', name: 'work', createdBy: 'u1'),
        ],
      );
      await s.save(b);
      final i1 = b.items.single;
      await s.save(with_(b, items: [i1.copyWith(name: 'Elsewhere')]));

      await s.save(
        with_(
          b,
          items: [
            i1.copyWith(tags: ['t1', 't2']),
          ],
        ),
        base: b,
      );

      final now = (await s.load()).items.single;
      expect(now.name, 'Elsewhere');
      expect(now.tags, ['t1', 't2']);
      expect(await s.db.getAll('SELECT id FROM item_tags'), hasLength(2));
    });

    test(
      'the screen\'s removal is applied; a row added underneath stays',
      () async {
        final (_, s) = await open();
        final b = with_(base(), reminders: [reminder('r1')]);
        await s.save(b);
        final now = await s.load();
        await s.save(with_(now, reminders: [...now.reminders, reminder('r2')]));

        await s.save(with_(b, reminders: const []), base: b);

        expect((await s.load()).reminders.map((r) => r.id), ['r2']);
      },
    );

    test(
      'a row the screen did not touch keeps the value written underneath',
      () async {
        final (_, s) = await open();
        final b = with_(base(), reminders: [reminder('r1')]);
        await s.save(b);
        final now = await s.load();
        final moved = Reminder(
          id: 'r1',
          itemId: 'i1',
          rule: const AtSlot('evening'),
          updatedAt: t0.add(const Duration(minutes: 1)),
        );
        await s.save(with_(now, reminders: [moved]));

        await s.save(
          with_(b, entries: [...b.entries, entry('e2', 'i1', sec: 1)]),
          base: b,
        );

        final r1 = (await s.load()).reminders.single;
        expect((r1.rule as AtSlot).slot, 'evening');
      },
    );

    test('the rules still apply: removing an entry is refused', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      await s.appendEntries([entry('e2', 'i1', sec: 1)]);

      final e = await refused(
        () => s.save(with_(b, entries: const []), base: b),
      );
      expect(e.rule, 'TX12');
      expect((await s.load()).entries, hasLength(2));
    });

    test('the rules are checked on the result: an entry for an item purged '
        'underneath is refused', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      await s.purgeItem('i1', userId: 'u1');

      final e = await refused(
        () => s.save(
          with_(b, entries: [...b.entries, entry('e2', 'i1', sec: 1)]),
          base: b,
        ),
      );
      expect(e.rule, 'TX17');
    });

    test('saving the same change twice is harmless (a retry)', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      final next = with_(
        b,
        entries: [...b.entries, entry('e2', 'i1', sec: 1)],
        items: [b.items.single.copyWith(name: 'Renamed')],
      );

      await s.save(next, base: b);
      await s.save(next, base: b);

      final now = await s.load();
      expect(now.entries, hasLength(2));
      expect(now.items.single.name, 'Renamed');
    });
  });

  group('append-only tables (TX12)', () {
    test('an entry cannot be changed', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      final changed = with_(b, entries: [entry('e1', 'i1', amount: 99)]);
      expect((await refused(() => s.save(changed))).rule, 'TX12');
    });

    test('an entry cannot be removed', () async {
      final (db, s) = await open();
      final b = base();
      await s.save(b);
      final e = await refused(() => s.save(with_(b, entries: const [])));
      expect(e.rule, 'TX12');
      expect(await count(db, 'entries'), 1);
    });

    test('a version cannot be changed or removed', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      final other = version('i1', schedule: const Schedule(Weekdays({1})));
      expect(
        (await refused(() => s.save(with_(b, versions: [other])))).rule,
        'TX12',
      );
      expect(
        (await refused(() => s.save(with_(b, versions: const [])))).rule,
        'TX12',
      );
    });

    test('an event and an override cannot be changed or removed', () async {
      final (_, s) = await open();
      final ev = ItemEvent(
        id: 'ev1',
        itemId: 'i1',
        kind: ItemEventKind.archive,
        onDate: d('2026-11-10'),
        recordedAt: t0,
        userId: 'u1',
      );
      final ov = OccurrenceOverride(
        id: 'o1',
        itemId: 'i1',
        originalPeriodStart: d('2026-11-18'),
        action: OverrideAction.exclude,
        createdAt: t0,
        createdBy: 'u1',
      );
      final b = with_(base(), events: [ev], overrides: [ov]);
      await s.save(b);
      expect(
        (await refused(() => s.save(with_(b, events: const [])))).rule,
        'TX12',
      );
      expect(
        (await refused(() => s.save(with_(b, overrides: const [])))).rule,
        'TX12',
      );
      final moved = OccurrenceOverride(
        id: 'o1',
        itemId: 'i1',
        originalPeriodStart: d('2026-11-18'),
        action: OverrideAction.move,
        newDate: d('2026-11-19'),
        createdAt: t0,
        createdBy: 'u1',
      );
      expect(
        (await refused(() => s.save(with_(b, overrides: [moved])))).rule,
        'TX12',
      );
    });

    test('a refused save writes nothing at all (TX31)', () async {
      final (db, s) = await open();
      final b = base();
      await s.save(b);
      // One valid new entry and one illegal change in the same save.
      final bad = with_(
        b,
        entries: [entry('e1', 'i1', amount: 99), entry('e2', 'i1')],
      );
      await refused(() => s.save(bad));
      expect(await count(db, 'entries'), 1);
      expect(db.rollbacks, greaterThan(0));
    });
  });

  group('idempotency and entry rules (E4, E5, E6, E8)', () {
    test('E8 two entries with one idempotency key are refused', () async {
      final (db, s) = await open();
      final b = base(
        entries: [
          entry('e1', 'i1', key: 'same'),
          entry('e2', 'i1', key: 'same'),
        ],
      );
      expect((await refused(() => s.save(b))).rule, 'E8');
      expect(await count(db, 'entries'), 0);
    });

    test('E8 a new entry reusing a stored key is refused', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      final dup = with_(
        b,
        entries: [
          ...b.entries,
          entry('e2', 'i1', key: 'key-e1'),
        ],
      );
      expect((await refused(() => s.save(dup))).rule, 'E8');
    });

    test('E4 a negative amount is refused', () async {
      final (_, s) = await open();
      expect(
        (await refused(
          () => s.save(base(entries: [entry('e1', 'i1', amount: -1)])),
        )).rule,
        'E4',
      );
    });

    test(
      'G7 importing an undo of an entry here under another id saves',
      () async {
        final (_, s) = await open();
        await s.save(base(entries: [entry('a', 'i1', key: 'done-k')]));
        final file = TendBackup(
          items: [item('i1')],
          versions: [version('i1')],
          entries: [
            entry('b', 'i1', key: 'done-k'),
            entry('u', 'i1', op: EntryOp.void_, voids: 'b'),
          ],
        );
        final here = await s.load();
        final r = importData(
          jsonDecodeExport(exportData(file, exportedAt: t0)),
          existing: here,
        );
        await s.save(
          with_(here, entries: [...here.entries, ...r.toAdd.entries]),
        );
        final saved = await s.load();
        expect(EntryLog(saved.entries).effective, isEmpty); // "a" is undone
      },
    );

    test('E7 G6 an entry dated in the future is refused', () async {
      final (_, s) = await open(); // now is 17 Nov
      final later = Entry.fromRow({
        ...entry('e1', 'i1').toRow(),
        'occurred_on': '2026-11-20',
        'occurred_at': null,
      });
      expect((await refused(() => s.save(base(entries: [later])))).rule, 'E7');
    });

    test('E7 G6 tomorrow in a zone ahead of UTC is not the future', () async {
      // 11:00 UTC on 17 Nov is already 01:00 on 18 Nov in UTC+14.
      final (_, s) = await open(clock: () => DateTime.utc(2026, 11, 17, 11));
      final early = Entry.fromRow({
        ...entry('e1', 'i1').toRow(),
        'occurred_on': '2026-11-18',
        'occurred_at': null,
      });
      await s.save(base(entries: [early]));
      expect((await s.load()).entries, hasLength(1));
    });

    test('RT1 G6 a rating out of range is refused', () async {
      final (_, s) = await open();
      final v = ItemVersion(
        id: 'v-i1',
        itemId: 'i1',
        effectiveFrom: d('2026-11-01'),
        tracks: const [
          Track(id: 'mood', measurement: Measurement(MeasureType.rating)),
        ],
        schedule: Schedule(Every(1, EveryUnit.day, d('2026-11-01'))),
        createdAt: t0,
        createdBy: 'u1',
      );
      final e = Entry.fromRow({
        ...entry('e1', 'i1').toRow(),
        'track_id': 'mood',
        'op': 'set',
        'amount': 9,
      });
      expect(
        (await refused(() => s.save(base(versions: [v], entries: [e])))).rule,
        'RT1',
      );
    });

    test('G6 an entry already stored is not checked again', () async {
      var at = t0;
      final (_, s) = await open(clock: () => at);
      await s.save(base());
      at = t0.subtract(const Duration(days: 30)); // the clock moved back
      await s.save(base()); // e1 is now "in the future" but already here
      expect((await s.load()).entries, hasLength(1));
    });

    test('E5 a void must name an existing entry', () async {
      final (_, s) = await open();
      final v = entry('v1', 'i1', op: EntryOp.void_, voids: 'ghost');
      expect(
        (await refused(() => s.save(base(entries: [entry('e1', 'i1'), v]))))
            .rule,
        'E5',
      );
    });

    test(
      'E5 a void of an entry passes, and a void of a void is refused',
      () async {
        final (_, s) = await open();
        final v1 = entry('v1', 'i1', op: EntryOp.void_, voids: 'e1', sec: 1);
        await s.save(base(entries: [entry('e1', 'i1'), v1]));
        final vv = entry('v2', 'i1', op: EntryOp.void_, voids: 'v1', sec: 2);
        final b = await s.load();
        expect(
          (await refused(() => s.save(with_(b, entries: [...b.entries, vv]))))
              .rule,
          'E5',
        );
      },
    );

    test('E6 a superseding entry must name one that exists', () async {
      final (_, s) = await open();
      final bad = entry('e2', 'i1', supersedes: 'ghost');
      expect(
        (await refused(() => s.save(base(entries: [entry('e1', 'i1'), bad]))))
            .rule,
        'E6',
      );
    });

    test('E6 a correction (void plus superseding entry) is accepted', () async {
      final (_, s) = await open();
      final b = base(
        entries: [
          entry('e1', 'i1'),
          entry('v1', 'i1', op: EntryOp.void_, voids: 'e1', sec: 1),
          entry('e2', 'i1', supersedes: 'e1', sec: 1),
        ],
      );
      await s.save(b);
      expect((await s.load()).entries, hasLength(3));
    });
  });

  group('appending entries without a full save (tech spec section 1)', () {
    test('a new entry is stored and loads like a saved one', () async {
      final (db, s) = await open();
      await s.save(base());
      await s.appendEntries([entry('e2', 'i1')]);
      expect(await count(db, 'entries'), 2);
      final viaSave = await open();
      await viaSave.$2.save(
        base(entries: [entry('e1', 'i1'), entry('e2', 'i1')]),
      );
      expect(
        [for (final e in (await s.load()).entries) e.toRow()],
        [for (final e in (await viaSave.$2.load()).entries) e.toRow()],
      );
    });

    test('the same entry again is a no-op; changed, it is refused', () async {
      final (db, s) = await open();
      await s.save(base());
      await s.appendEntries([entry('e1', 'i1')]);
      expect(await count(db, 'entries'), 1);
      final changed = entry('e1', 'i1', amount: 2);
      expect((await refused(() => s.appendEntries([changed]))).rule, 'TX12');
    });

    test('TX17 an entry for a missing item is refused', () async {
      final (db, s) = await open();
      await s.save(base());
      expect(
        (await refused(() => s.appendEntries([entry('e2', 'nope')]))).rule,
        'TX17',
      );
      expect(await count(db, 'entries'), 1);
    });

    test(
      'E8 a stored or repeated key is refused, and nothing is written',
      () async {
        final (db, s) = await open();
        await s.save(base());
        expect(
          (await refused(
            () => s.appendEntries([entry('e2', 'i1', key: 'key-e1')]),
          )).rule,
          'E8',
        );
        expect(
          (await refused(
            () => s.appendEntries([
              entry('e3', 'i1', key: 'k'),
              entry('e4', 'i1', key: 'k'),
            ]),
          )).rule,
          'E8',
        );
        expect(await count(db, 'entries'), 1);
      },
    );

    test('E4 the limit checked is the one the user saved (X8)', () async {
      const counted = Track(
        id: 'main',
        measurement: Measurement(MeasureType.count),
      );
      final b = base(
        versions: [
          version('i1', tracks: [counted]),
        ],
      );
      final big = entry('e2', 'i1', amount: 20000);

      // The default limit (10,000) refuses it, on both write paths.
      final (_, plain) = await open();
      await plain.save(b);
      expect((await refused(() => plain.appendEntries([big]))).rule, 'E4');
      expect(
        (await refused(
          () => plain.save(with_(b, entries: [...b.entries, big])),
        )).rule,
        'E4',
      );

      // Raised in settings, it is accepted on both.
      final raised = with_(
        b,
        settings: SettingRow.of('u1', UserSettings(maxCountAmount: 50000), t0),
      );
      final (db, s) = await open();
      await s.save(raised);
      await s.appendEntries([big]);
      await s.save(
        with_(
          raised,
          entries: [...raised.entries, big, entry('e3', 'i1', amount: 30000)],
        ),
      );
      expect(await count(db, 'entries'), 3);
    });

    test('E4 a negative amount is refused', () async {
      final (_, s) = await open();
      await s.save(base());
      expect(
        (await refused(() => s.appendEntries([entry('e2', 'i1', amount: -1)])))
            .rule,
        'E4',
      );
    });

    test(
      'E5 an undo needs its target; an undo of an undo is refused',
      () async {
        final (db, s) = await open();
        await s.save(base());
        await s.appendEntries([
          entry('u1', 'i1', op: EntryOp.void_, voids: 'e1'),
        ]);
        expect(await count(db, 'entries'), 2);
        expect(
          (await refused(
            () => s.appendEntries([
              entry('u2', 'i1', op: EntryOp.void_, voids: 'gone'),
            ]),
          )).rule,
          'E5',
        );
        expect(
          (await refused(
            () => s.appendEntries([
              entry('u3', 'i1', op: EntryOp.void_, voids: 'u1'),
            ]),
          )).rule,
          'E5',
        );
        // The target may come in the same batch.
        await s.appendEntries([
          entry('e9', 'i1'),
          entry('u9', 'i1', op: EntryOp.void_, voids: 'e9'),
        ]);
        expect(await count(db, 'entries'), 4);
      },
    );

    test('E6 a replacement needs what it replaces', () async {
      final (_, s) = await open();
      await s.save(base());
      expect(
        (await refused(
          () => s.appendEntries([entry('e2', 'i1', supersedes: 'gone')]),
        )).rule,
        'E6',
      );
      await s.appendEntries([entry('e3', 'i1', supersedes: 'e1')]);
    });
  });

  group('pauses (L4)', () {
    Pause pause({LocalDate? to, String? itemId = 'i1'}) => Pause(
      id: 'p1',
      itemId: itemId,
      from: d('2026-12-01'),
      to: to,
      createdAt: t0,
      createdBy: 'u1',
    );

    test('an open pause can be closed once', () async {
      final (_, s) = await open();
      final b = with_(base(), pauses: [pause()]);
      await s.save(b);
      await s.save(with_(b, pauses: [pause(to: d('2026-12-05'))]));
      expect((await s.load()).pauses.single.to, d('2026-12-05'));
    });

    test('an end can move earlier', () async {
      final (_, s) = await open();
      final b = with_(base(), pauses: [pause(to: d('2026-12-10'))]);
      await s.save(b);
      await s.save(with_(b, pauses: [pause(to: d('2026-12-03'))]));
      expect((await s.load()).pauses.single.to, d('2026-12-03'));
    });

    test('an end cannot move later or be removed', () async {
      final (_, s) = await open();
      final b = with_(base(), pauses: [pause(to: d('2026-12-05'))]);
      await s.save(b);
      final later = await refused(
        () => s.save(with_(b, pauses: [pause(to: d('2026-12-09'))])),
      );
      expect(later.rule, 'L4');
      final reopened = await refused(() => s.save(with_(b, pauses: [pause()])));
      expect(reopened.rule, 'L4');
    });

    test('a pause cannot be removed or have its start changed', () async {
      final (_, s) = await open();
      final b = with_(base(), pauses: [pause()]);
      await s.save(b);
      expect(
        (await refused(() => s.save(with_(b, pauses: const [])))).rule,
        'L4',
      );
      final moved = Pause(
        id: 'p1',
        itemId: 'i1',
        from: d('2026-12-02'),
        createdAt: t0,
        createdBy: 'u1',
      );
      expect(
        (await refused(() => s.save(with_(b, pauses: [moved])))).rule,
        'L4',
      );
    });

    test('a pause for all items has no item', () async {
      final (_, s) = await open();
      await s.save(with_(base(), pauses: [pause(itemId: null)]));
      expect((await s.load()).pauses.single.itemId, isNull);
    });
  });

  group('last-write-wins tables', () {
    test('an item can be renamed in place', () async {
      final (db, s) = await open();
      final b = base();
      await s.save(b);
      final renamed = Item(
        id: 'i1',
        name: 'Renamed',
        timezone: 'Asia/Kolkata',
        createdBy: 'u1',
        createdAt: t0,
        presetId: 'water',
      );
      await s.save(with_(b, items: [renamed]));
      expect((await s.load()).items.single.name, 'Renamed');
      expect(await count(db, 'items'), 1);
    });

    test('U1 an item\'s structure, zone and creator are fixed', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      Item changed({
        Structure st = Structure.simple,
        String zone = 'Asia/Kolkata',
        String by = 'u1',
      }) => Item(
        id: 'i1',
        structure: st,
        name: 'x',
        timezone: zone,
        createdBy: by,
        createdAt: t0,
      );
      for (final c in [
        changed(st: Structure.goal),
        changed(zone: 'UTC'),
        changed(by: 'u2'),
      ]) {
        expect((await refused(() => s.save(with_(b, items: [c])))).rule, 'U1');
      }
    });

    test('L3 an item cannot be dropped from a save, only purged', () async {
      final (db, s) = await open();
      await s.save(base());
      final e = await refused(() => s.save(const TendBackup()));
      expect(e.rule, 'L3');
      expect(await count(db, 'items'), 1);
    });

    test('reminders are replaced: new ones added, old ones deleted', () async {
      final (db, s) = await open();
      Reminder r(String id, String slot) =>
          Reminder(id: id, itemId: 'i1', rule: AtSlot(slot), updatedAt: t0);
      final b = with_(
        base(),
        reminders: [r('r1', 'morning'), r('r2', 'evening')],
      );
      await s.save(b);
      await s.save(with_(b, reminders: [r('r3', '08:00')]));
      expect((await s.load()).reminders.map((r) => r.id), ['r3']);
      expect(await count(db, 'reminders'), 1);
    });

    test('a reminder can be changed in place', () async {
      final (_, s) = await open();
      final b = with_(
        base(),
        reminders: [
          Reminder(
            id: 'r1',
            itemId: 'i1',
            rule: const AtTime('07:00'),
            updatedAt: t0,
          ),
        ],
      );
      await s.save(b);
      await s.save(
        with_(
          b,
          reminders: [
            Reminder(
              id: 'r1',
              itemId: 'i1',
              rule: const AtTime('08:00'),
              updatedAt: t0.add(const Duration(seconds: 1)),
            ),
          ],
        ),
      );
      expect((await s.load()).reminders.single.rule, const AtTime('08:00'));
    });

    test('settings are updated in place', () async {
      final (db, s) = await open();
      await s.save(
        with_(
          base(),
          settings: SettingRow.of('u1', UserSettings(dayStartHour: 0), t0),
        ),
      );
      await s.save(
        with_(
          base(),
          settings: SettingRow.of(
            'u1',
            UserSettings(dayStartHour: 4),
            t0.add(const Duration(seconds: 1)),
          ),
        ),
      );
      final loaded = SettingRow.toSettings('u1', (await s.load()).settings);
      expect(loaded.dayStartHour, 4);
      expect(
        await count(db, 'settings'),
        UserSettings(dayStartHour: 4).toKeyValues().length,
      ); // no home zone key
    });

    test('tags on an item are added and removed', () async {
      final (db, s) = await open();
      const tag1 = Tag(id: 't1', name: 'a', createdBy: 'u1');
      const tag2 = Tag(id: 't2', name: 'b', createdBy: 'u1');
      final b = with_(
        base(),
        tags: [tag1, tag2],
        items: [
          item('i1', tags: ['t1']),
        ],
      );
      await s.save(b);
      await s.save(
        with_(
          b,
          items: [
            item('i1', tags: ['t2']),
          ],
        ),
      );
      expect((await s.load()).items.single.tags, ['t2']);
      expect(await count(db, 'item_tags'), 1);
    });

    test('categories and tags can be renamed and deleted', () async {
      final (_, s) = await open();
      final b = with_(
        base(),
        categories: const [Category(id: 'c1', name: 'Home', createdBy: 'u1')],
      );
      await s.save(b);
      await s.save(
        with_(
          b,
          categories: const [
            Category(id: 'c1', name: 'House', createdBy: 'u1'),
          ],
        ),
      );
      expect((await s.load()).categories.single.name, 'House');
      await s.save(with_(b, categories: const []));
      expect((await s.load()).categories, isEmpty);
    });
  });

  group('references and definitions (TX17)', () {
    test('an entry for an item that does not exist is refused', () async {
      final (_, s) = await open();
      expect(
        (await refused(() => s.save(base(entries: [entry('e1', 'ghost')]))))
            .rule,
        'TX17',
      );
    });

    test(
      'a version, event, override, reminder or pause for no item is refused',
      () async {
        final (_, s) = await open();
        final b = base();
        final cases = <TendBackup>[
          with_(b, versions: [...b.versions, version('ghost')]),
          with_(
            b,
            events: [
              ItemEvent(
                id: 'ev',
                itemId: 'ghost',
                kind: ItemEventKind.archive,
                onDate: d('2026-11-10'),
                recordedAt: t0,
                userId: 'u',
              ),
            ],
          ),
          with_(
            b,
            overrides: [
              OccurrenceOverride(
                id: 'o',
                itemId: 'ghost',
                originalPeriodStart: d('2026-11-18'),
                action: OverrideAction.exclude,
                createdAt: t0,
                createdBy: 'u',
              ),
            ],
          ),
          with_(
            b,
            reminders: [
              Reminder(
                id: 'r',
                itemId: 'ghost',
                rule: const AtTime('07:00'),
                updatedAt: t0,
              ),
            ],
          ),
          with_(
            b,
            pauses: [
              Pause(
                id: 'p',
                itemId: 'ghost',
                from: d('2026-12-01'),
                createdAt: t0,
                createdBy: 'u',
              ),
            ],
          ),
        ];
        for (final c in cases) {
          expect((await refused(() => s.save(c))).rule, 'TX17');
        }
      },
    );

    test(
      'an item in a missing category, or with a missing tag, is refused',
      () async {
        final (_, s) = await open();
        expect(
          (await refused(
            () => s.save(base(items: [item('i1', categoryId: 'nope')])),
          )).rule,
          'TX17',
        );
        expect(
          (await refused(
            () => s.save(
              base(
                items: [
                  item('i1', tags: ['nope']),
                ],
              ),
            ),
          )).rule,
          'TX17',
        );
      },
    );

    test('an invalid new version is refused', () async {
      final (db, s) = await open();
      final bad = version('i1', schedule: const Schedule(Weekdays({})));
      expect((await refused(() => s.save(base(versions: [bad])))).rule, 'TX17');
      expect(await count(db, 'item_versions'), 0);
    });

    test('a valid version for an existing item is accepted', () async {
      final (_, s) = await open();
      final b = base();
      await s.save(b);
      final next = version(
        'i1',
        id: 'v2',
        from: '2026-12-01',
        schedule: const Schedule(Weekdays({1, 3})),
      );
      await s.save(with_(b, versions: [...b.versions, next]));
      expect((await s.load()).versions, hasLength(2));
    });
  });

  group('purge (L3, TX23, TX24)', () {
    Future<(SqliteTestDatabase, TendDataStore)> filled() async {
      final (db, s) = await open();
      final b = TendBackup(
        tags: const [Tag(id: 't1', name: 'a', createdBy: 'u1')],
        items: [
          item('i1', tags: ['t1']),
          item('i2'),
        ],
        versions: [version('i1'), version('i2')],
        events: [
          ItemEvent(
            id: 'ev1',
            itemId: 'i1',
            kind: ItemEventKind.archive,
            onDate: d('2026-11-10'),
            recordedAt: t0,
            userId: 'u1',
          ),
        ],
        entries: [
          entry('e1', 'i1'),
          entry('e2', 'i1', sec: 1),
          entry('e3', 'i2'),
        ],
        pauses: [
          Pause(
            id: 'p1',
            itemId: 'i1',
            from: d('2026-12-01'),
            createdAt: t0,
            createdBy: 'u1',
          ),
          Pause(
            id: 'p2',
            from: d('2026-12-01'),
            createdAt: t0,
            createdBy: 'u1',
          ),
        ],
        overrides: [
          OccurrenceOverride(
            id: 'o1',
            itemId: 'i1',
            originalPeriodStart: d('2026-11-18'),
            action: OverrideAction.exclude,
            createdAt: t0,
            createdBy: 'u1',
          ),
        ],
        reminders: [
          Reminder(
            id: 'r1',
            itemId: 'i1',
            rule: const AtTime('07:00'),
            updatedAt: t0,
          ),
        ],
      );
      await s.save(b);
      return (db, s);
    }

    test('purging removes the item and everything of its own', () async {
      final (db, s) = await filled();
      final r = await s.purgeItem('i1', userId: 'u1');
      expect(r.removed['entries'], 2);
      expect(r.removed['item_versions'], 1);
      expect(r.removed['items'], 1);
      final b = await s.load();
      expect(b.items.map((i) => i.id), ['i2']);
      expect(b.entries.map((e) => e.id), ['e3']);
      expect(b.versions.map((v) => v.itemId), ['i2']);
      expect(b.events, isEmpty);
      expect(b.overrides, isEmpty);
      expect(b.reminders, isEmpty);
      expect(await count(db, 'item_tags'), 0);
    });

    test('purging also removes what was received about the item', () async {
      final (db, s) = await filled();
      await db.execute(
        'INSERT INTO item_members (id, item_id, user_id, role, joined_at) '
        "VALUES ('i1:u2', 'i1', 'u2', 'member', '2026-11-16T00:00:00.000Z')",
      );
      await db.execute(
        'INSERT INTO item_members (id, item_id, user_id, role, joined_at) '
        "VALUES ('i2:u2', 'i2', 'u2', 'member', '2026-11-16T00:00:00.000Z')",
      );
      final r = await s.purgeItem('i1', userId: 'u1');
      expect(r.removed['item_members'], 1);
      expect(await count(db, 'item_members'), 1);
    });

    test('a pause for all items survives a purge', () async {
      final (_, s) = await filled();
      await s.purgeItem('i1', userId: 'u1');
      expect((await s.load()).pauses.map((p) => p.id), ['p2']);
    });

    test('TX24 a purge leaves an audit line with no content', () async {
      final (_, s) = await filled();
      await s.purgeItem('i1', userId: 'u1');
      final log = await s.purgeLog();
      expect(log, hasLength(1));
      expect(log.single.itemId, 'i1');
      expect(log.single.at, t0);
      expect(log.single.toJson().toString().contains('Item i1'), isFalse);
    });

    test('TX24 purges accumulate in order', () async {
      final (_, s) = await filled();
      await s.purgeItem('i1', userId: 'u1');
      await s.purgeItem('i2', userId: 'u1');
      expect((await s.purgeLog()).map((p) => p.itemId), ['i1', 'i2']);
    });

    test(
      'purging an item that does not exist is refused and logs nothing',
      () async {
        final (_, s) = await filled();
        expect(
          (await refused(() => s.purgeItem('ghost', userId: 'u1'))).rule,
          'L3',
        );
        expect(await s.purgeLog(), isEmpty);
      },
    );

    test('L3 Q4 only the creator may purge a shared item', () async {
      final (_, s) = await open();
      await s.save(
        base(
          items: [item('i1', mode: ItemMode.shared, createdBy: 'u1')],
        ),
      );
      expect((await refused(() => s.purgeItem('i1', userId: 'u2'))).rule, 'L3');
      await s.purgeItem('i1', userId: 'u1');
      expect((await s.load()).items, isEmpty);
    });

    test('after a purge the rest can still be saved', () async {
      final (_, s) = await filled();
      await s.purgeItem('i1', userId: 'u1');
      await s.save(await s.load());
    });
  });

  group('scheduled notifications (TX40)', () {
    ScheduledNotification sn(String key, {int hour = 9}) =>
        ScheduledNotification(
          key: key,
          id: notificationIdFor(key),
          reminderId: 'r1',
          itemId: 'i1',
          occurrenceKey: d('2026-12-06'),
          scheduledFor: DateTime.utc(2026, 12, 6, hour),
        );

    test('starts empty and remembers what was scheduled', () async {
      final (_, s) = await open();
      expect(await s.scheduledNotifications(), isEmpty);
      await s.recordScheduled(add: [sn('a'), sn('b', hour: 8)]);
      final back = await s.scheduledNotifications();
      expect([for (final n in back) n.key], ['b', 'a']);
      expect(back.first.id, notificationIdFor('b'));
      expect(back.first.scheduledFor, DateTime.utc(2026, 12, 6, 8));
    });

    test('a changed time replaces the row; a cancelled one goes', () async {
      final (_, s) = await open();
      await s.recordScheduled(add: [sn('a'), sn('b')]);
      await s.recordScheduled(add: [sn('a', hour: 10)], remove: [sn('b')]);
      final back = await s.scheduledNotifications();
      expect([for (final n in back) n.key], ['a']);
      expect(back.single.scheduledFor, DateTime.utc(2026, 12, 6, 10));
    });
  });
}
