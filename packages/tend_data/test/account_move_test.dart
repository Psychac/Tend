import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'sqlite_database.dart';
import 'support/fixtures.dart';

/// Signing in on a phone used alone (tech spec 9.9): the local-to-account
/// move (TX49) and one phone, one account (TX86). The harness runs it
/// against the server in `sync_sim_test.dart`.

const who = 'local';
const acct = '00000000-0000-0000-0000-0000000000a1';

/// One row in every table of the person's own, written before signing in.
TendBackup everything() => TendBackup(
  categories: const [
    Category(id: 'c1', name: 'Home', createdBy: who, sortOrder: 1),
  ],
  tags: const [Tag(id: 't1', name: 'daily', createdBy: who)],
  items: [
    item('i1', createdBy: who, tags: ['t1'], categoryId: 'c1'),
  ],
  versions: [version('i1')],
  events: [
    ItemEvent(
      id: 'ev1',
      itemId: 'i1',
      kind: ItemEventKind.archive,
      onDate: d('2026-11-10'),
      recordedAt: t0,
      userId: who,
    ),
  ],
  // e3 is recorded first but voids e2: it must still go after it.
  entries: [
    entry('e1', 'i1', sec: 1),
    entry('e2', 'i1', sec: 5),
    entry('e3', 'i1', op: EntryOp.void_, voids: 'e2', sec: 0),
  ],
  pauses: [
    Pause(id: 'p1', from: d('2026-12-01'), createdAt: t0, createdBy: who),
  ],
  overrides: [
    OccurrenceOverride(
      id: 'o1',
      itemId: 'i1',
      originalPeriodStart: d('2026-11-18'),
      action: OverrideAction.move,
      newDate: d('2026-11-19'),
      createdAt: t0,
      createdBy: who,
    ),
  ],
  reminders: [
    Reminder(
      id: 'r1',
      itemId: 'i1',
      rule: const AtSlot('morning'),
      updatedAt: t0,
    ),
  ],
  settings: SettingRow.of(who, UserSettings(dayStartHour: 4), t0),
);

/// A store holding [everything], moved to [acct].
Future<(SqliteTestDatabase, TendDataStore)> moved() async {
  final (db, s) = await open();
  await s.save(everything());
  await s.moveToAccount(acct);
  return (db, s);
}

void main() {
  group('the local-to-account move (TX49)', () {
    test('every row becomes the account\'s', () async {
      final (db, s) = await open();
      await s.save(everything());
      expect(await s.moveToAccount(acct), AccountMove.moved);

      for (final (table, column) in const [
        ('categories', 'created_by'),
        ('tags', 'created_by'),
        ('items', 'created_by'),
        ('item_versions', 'created_by'),
        ('item_events', 'user_id'),
        ('occurrence_overrides', 'created_by'),
        ('pauses', 'created_by'),
        ('settings', 'user_id'),
        ('entries', 'user_id'),
      ]) {
        final people = await db.getAll(
          'SELECT DISTINCT $column AS p FROM $table',
        );
        expect([for (final r in people) r['p']], [acct], reason: table);
      }
      final settings = await db.getAll('SELECT id, key FROM settings');
      expect(settings, isNotEmpty);
      for (final r in settings) {
        expect(r['id'], '$acct:${r['key']}');
      }
      expect(await s.account(), acct);
      // Still a valid state, with the ids it had.
      final back = await s.load();
      expect([for (final e in back.entries) e.id]..sort(), ['e1', 'e2', 'e3']);
      expect(back.items.single.tags, ['t1']);
    });

    test('every row is queued, parents first: what no item owns, then each '
        'item on its own (TX49, TX85)', () async {
      final (_, s) = await moved();

      final out = await s.outbox();
      expect({for (final c in out) c.txId}, hasLength(2));
      expect({
        for (final c in out)
          if (c.itemId == 'i1') c.txId,
      }, hasLength(1));
      expect({for (final c in out) c.op}, {OutboxOp.put});
      expect(
        [for (final c in out) '${c.table}/${c.rowId}'],
        [
          'categories/c1',
          'tags/t1',
          // A pause of everything belongs to no item.
          'pauses/p1',
          for (final c in out)
            if (c.table == 'settings') 'settings/${c.rowId}',
          'items/i1',
          'item_tags/i1:t1',
          'item_versions/v-i1',
          'item_events/ev1',
          'occurrence_overrides/o1',
          'reminders/r1',
          // Recording order is e3, e1, e2; e2 moves up before e3, which voids it.
          'entries/e2',
          'entries/e3',
          'entries/e1',
        ],
      );
      for (final c in out.where((c) => c.table != 'item_tags')) {
        expect(c.data!['id'], c.rowId);
        expect(
          c.data!.values,
          isNot(contains(who)),
          reason: '${c.table} names the old person',
        );
      }
      expect(out.first.data!['created_by'], acct);
    });

    test('an item the server refuses keeps back only itself (TX85)', () async {
      final server = FakeSyncServer();
      // i1 is someone else's there: this phone has it from an old backup.
      final (otherDb, other) = await open();
      await other.moveToAccount('other');
      await other.save(
        TendBackup(
          items: [item('i1', createdBy: 'other')],
          versions: [version('i1').copyWith(createdBy: 'other')],
        ),
      );
      final theirs = SyncEngine(otherDb, server.as('other'), owner: 'o');
      await theirs.sync();

      final (db, s) = await open();
      await s.save(
        TendBackup(
          items: [
            item('i1', createdBy: who),
            item('i2', createdBy: who),
          ],
          versions: [version('i1'), version('i2')],
          entries: [entry('e1', 'i1'), entry('e2', 'i2', sec: 1)],
        ),
      );
      await s.moveToAccount(acct);
      final mine = SyncEngine(db, server.as(acct), owner: 'm');
      for (var i = 0; i < 3; i++) {
        await mine.sync();
      }

      final left = await s.outbox();
      expect({for (final c in left) c.itemId}, {'i1'});
      expect({for (final c in left) c.state}, {OutboxState.quarantined});
      final (freshDb, fresh) = await open();
      await fresh.moveToAccount(acct);
      await SyncEngine(freshDb, server.as(acct), owner: 'f').sync();
      final there = await fresh.load();
      expect([for (final i in there.items) i.id], ['i2']);
      expect([for (final e in there.entries) e.id], ['e2']);
    });

    test('nothing to move: signed in, with nothing queued', () async {
      final (_, s) = await open();
      expect(await s.moveToAccount(acct), AccountMove.moved);
      expect(await s.account(), acct);
      expect(await s.outbox(), isEmpty);
    });

    test('two people\'s settings for one key keep the newest', () async {
      final (db, s) = await open();
      await s.save(
        TendBackup(
          settings: [
            SettingRow(userId: who, key: 'k', value: 'old', updatedAt: t0),
            SettingRow(
              userId: 'restored',
              key: 'k',
              value: 'new',
              updatedAt: t0.add(const Duration(minutes: 1)),
            ),
          ],
        ),
      );
      await s.moveToAccount(acct);
      expect(await db.getAll('SELECT id, user_id, value FROM settings'), [
        {'id': '$acct:k', 'user_id': acct, 'value': '"new"'},
      ]);
    });

    test('the period cache, computed for the old id, is dropped', () async {
      final (db, s) = await open();
      await s.save(everything());
      await db.execute(
        'INSERT INTO period_cache (id, item_id, version_id, period_start, '
        "watermark, result) VALUES ('pc1', 'i1', 'v-i1', '2026-11-16', 'w', '{}')",
      );
      await s.moveToAccount(acct);
      expect(await count(db, 'period_cache'), 0);
    });
  });

  group('one phone, one account (TX86)', () {
    test('signing in again to the same account changes nothing', () async {
      final (db, s) = await moved();
      final before = await s.outbox();
      final entries = await db.getAll('SELECT * FROM entries ORDER BY id');

      expect(await s.moveToAccount(acct), AccountMove.alreadyThis);
      expect((await s.outbox()).length, before.length);
      expect(await db.getAll('SELECT * FROM entries ORDER BY id'), entries);
    });

    test('another account is refused, writing nothing', () async {
      final (db, s) = await moved();
      final outbox = (await s.outbox()).length;

      final e = await refused(() => s.moveToAccount('someone-else'));
      expect(e.rule, 'TX86');
      expect(await s.account(), acct);
      expect((await s.outbox()).length, outbox);
      expect((await db.getAll('SELECT DISTINCT user_id FROM entries')).single, {
        'user_id': acct,
      });
    });

    test(
      'erasing keeps only the device, then another account may sign in',
      () async {
        final (db, s) = await moved();
        await writeLocalState(s.db, 'sync_cursor', '{"from":"9"}');
        await s.recordScheduled(
          add: [
            ScheduledNotification(
              key: 'k1',
              id: 1,
              reminderId: 'r1',
              itemId: 'i1',
              occurrenceKey: d('2026-11-17'),
              scheduledFor: t0,
              content: 'x',
            ),
          ],
        );
        final device = await s.deviceId();

        await s.erase();
        expect((await s.load()).isEmpty, isTrue);
        expect(await s.outbox(), isEmpty);
        expect(await s.account(), isNull);
        expect(await s.localState('sync_cursor'), isNull);
        expect(await s.deviceId(), device);
        expect(await s.localState('schema_version'), '$dataVersion');
        for (final t in tendSchema.tables) {
          if (t.name == 'local_state') continue;
          // Android still holds it: the next plan cancels it (TX40).
          if (t.name == 'scheduled_notifications') {
            expect(await s.scheduledNotifications(), hasLength(1));
            continue;
          }
          expect(await count(db, t.name), 0, reason: t.name);
        }

        expect(await s.moveToAccount('someone-else'), AccountMove.moved);
        expect(await s.account(), 'someone-else');
      },
    );
  });
}
