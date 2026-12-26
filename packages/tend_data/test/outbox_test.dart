import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart'
    show base, d, entry, item, open, pause, refused, t0, version, with_;

/// Changes recorded for upload (tech spec 9.2, TX46, TX70, TX81).
Future<TendDataStore> signedIn() async {
  final (_, s) = await open();
  await s.moveToAccount('u1');
  return s;
}

String ops(List<OutboxChange> changes) =>
    changes.map((c) => '${c.op.name} ${c.table}/${c.rowId}').join(', ');

Reminder reminder(String id, {String slot = 'morning'}) =>
    Reminder(id: id, itemId: 'i1', rule: AtSlot(slot), updatedAt: t0);

void main() {
  group('signed out (TX70)', () {
    test('nothing is recorded', () async {
      final (_, s) = await open();
      await s.save(base());
      await s.appendEntries([entry('e2', 'i1', sec: 1)]);
      expect(await s.account(), isNull);
      expect(await s.outbox(), isEmpty);
    });
  });

  group('recorded with the change (TX81)', () {
    test('a save records a put per new row, parents first, as one '
        'transaction', () async {
      final s = await signedIn();
      await s.save(base());
      final out = await s.outbox();
      expect(ops(out), 'put items/i1, put item_versions/v-i1, put entries/e1');
      expect(out.map((c) => c.txId).toSet(), hasLength(1));
      expect(out.map((c) => c.seq), [1, 2, 3]);
      expect(out.map((c) => c.itemId), ['i1', 'i1', 'i1']);
      expect(out.every((c) => c.state == OutboxState.pending), isTrue);
    });

    test('a put carries the whole row', () async {
      final s = await signedIn();
      await s.save(base());
      final put = (await s.outbox()).last;
      expect(put.data, entry('e1', 'i1').toRow());
    });

    test('each transaction has its own id, in order', () async {
      final s = await signedIn();
      await s.save(base());
      await s.appendEntries([entry('e2', 'i1', sec: 1)]);
      final out = await s.outbox();
      expect(ops(out.skip(3).toList()), 'put entries/e2');
      expect(out.last.txId, isNot(out.first.txId));
      expect(out.last.seq, 4);
    });

    test('an entry already stored is not recorded again', () async {
      final s = await signedIn();
      await s.save(base());
      await s.appendEntries([entry('e1', 'i1')]);
      expect(await s.outbox(), hasLength(3));
    });

    test('a change records only the columns that changed (9.8)', () async {
      final s = await signedIn();
      final b = base();
      await s.save(b);
      final before = (await s.outbox()).length;

      await s.save(with_(b, items: [b.items.single.copyWith(name: 'Ferns')]));

      final patch = (await s.outbox()).skip(before).single;
      expect(patch.op, OutboxOp.patch);
      expect(patch.table, 'items');
      expect(patch.rowId, 'i1');
      expect(patch.itemId, 'i1');
      expect(patch.data, {'name': 'Ferns'});
    });

    test('a rebased save records just the screen\'s change (TX82)', () async {
      final s = await signedIn();
      final b = base();
      await s.save(b);
      await s.save(with_(b, items: [b.items.single.copyWith(name: 'Moved')]));
      final before = (await s.outbox()).length;

      await s.save(
        with_(b, items: [b.items.single.copyWith(colour: 'teal')]),
        base: b,
      );

      final last = (await s.outbox()).skip(before).single;
      expect(last.data, {'colour': 'teal'});
    });

    test('a removed reminder records a delete for its item', () async {
      final s = await signedIn();
      final b = with_(base(), reminders: [reminder('r1')]);
      await s.save(b);
      final before = (await s.outbox()).length;

      await s.save(with_(b, reminders: const []));

      final del = (await s.outbox()).skip(before).single;
      expect(del.op, OutboxOp.delete);
      expect(del.table, 'reminders');
      expect(del.rowId, 'r1');
      expect(del.itemId, 'i1');
      expect(del.data, isNull);
    });

    test('item tags are recorded as their own rows', () async {
      final s = await signedIn();
      final b = with_(
        base(),
        tags: const [
          Tag(id: 't1', name: 'home', createdBy: 'u1'),
          Tag(id: 't2', name: 'work', createdBy: 'u1'),
        ],
        items: [
          item('i1', tags: ['t1']),
        ],
      );
      await s.save(b);
      final before = (await s.outbox()).length;

      await s.save(
        with_(
          b,
          items: [
            item('i1', tags: ['t2']),
          ],
        ),
      );

      expect(
        ops((await s.outbox()).skip(before).toList()),
        'delete item_tags/i1:t1, put item_tags/i1:t2',
      );
    });

    test('a pause end is a patch of to_date (L4)', () async {
      final s = await signedIn();
      final b = with_(base(), pauses: [pause()]);
      await s.save(b);
      final before = (await s.outbox()).length;

      await s.save(with_(b, pauses: [pause(to: d('2026-12-05'))]));

      final patch = (await s.outbox()).skip(before).single;
      expect(patch.op, OutboxOp.patch);
      expect(patch.data, {'to_date': '2026-12-05'});
    });

    test('saving the same state again records nothing', () async {
      final s = await signedIn();
      await s.save(base());
      await s.save(base());
      expect(await s.outbox(), hasLength(3));
    });

    test('a refused save records nothing (TX31)', () async {
      final s = await signedIn();
      final b = base();
      await s.save(b);
      await refused(() => s.save(with_(b, entries: const [])));
      await refused(
        () => s.appendEntries([entry('e9', 'no-such-item', sec: 1)]),
      );
      expect(await s.outbox(), hasLength(3));
    });

    test('device-only writes are never recorded', () async {
      final s = await signedIn();
      await writeLocalState(s.db, 'something', 'x');
      await s.recordScheduled(
        add: [
          ScheduledNotification(
            key: 'k1',
            id: 1,
            reminderId: 'r1',
            itemId: 'i1',
            occurrenceKey: d('2026-12-01'),
            scheduledFor: t0,
          ),
        ],
      );
      expect(await s.outbox(), isEmpty);
    });
  });

  test(
    'QS102 a queue rewrite decodes only the rows its filter picks',
    () async {
      final (db, s) = await open();
      await s.moveToAccount('u1');
      await s.save(base());
      await s.appendEntries([entry('e2', 'i1', sec: 1)]);
      final seen = <Object?>[];
      await db.transaction((tx) async {
        await rewriteQueuedEntries(
          tx,
          where: "json_extract(data, '\$.id') = ?",
          args: ['e2'],
          (data) {
            seen.add(data['id']);
            return {...data, 'rewritten': true};
          },
        );
      });
      expect(seen, ['e2']);
      final out = await s.outbox();
      expect(out.last.data!['rewritten'], isTrue);
      expect(out[2].data!['rewritten'], isNull);
    },
  );

  group('purge (L3, TX23)', () {
    test(
      'drops the item\'s unsent changes and asks the server to purge it',
      () async {
        final s = await signedIn();
        await s.save(
          with_(
            base(),
            items: [item('i1'), item('i2')],
            versions: [version('i1'), version('i2')],
          ),
        );

        await s.purgeItem('i1', userId: 'u1');

        final out = await s.outbox();
        expect(ops(out), 'put items/i2, put item_versions/v-i2, call items/i1');
        expect(out.last.data, {
          'fn': 'purge_item',
          'args': {'p_item_id': 'i1'},
        });
        expect(out.last.seq, greaterThan(out[1].seq));
      },
    );

    test('signed out, a purge records nothing', () async {
      final (_, s) = await open();
      await s.save(base());
      await s.purgeItem('i1', userId: 'u1');
      expect(await s.outbox(), isEmpty);
    });
  });
}
