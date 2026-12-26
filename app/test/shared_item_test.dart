// Shared items in the app (v0.3 step 3): another member's entries reach the
// item's view, Today and reminder planning, and never the person's own data.
import 'package:flutter_test/flutter_test.dart';
import 'package:tend/data/store.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend_domain/tend_domain.dart';

import 'reminders_test.dart' show FakePort, times;
import 'support/fixtures.dart' show make;

/// Tuesday 17 Nov 2026, 07:00 UTC: today's 08:00 reminder is still ahead.
final _t0 = DateTime.utc(2026, 11, 17, 7);
final _tuesday = LocalDate(2026, 11, 17);

void main() {
  /// A controller with a morning item, made [mode], and Sam's done today on
  /// it as sync would have received it.
  Future<(TendController, Item)> withSamsDone(ItemMode mode) async {
    final store = MemoryStore();
    final c = await make(store: store, clock: () => _t0);
    final added = (await c.addItem(
      name: 'Bins',
      schedule: const Schedule(
        Weekdays({1, 2, 3, 4, 5, 6, 7}),
        slots: ['08:00'],
      ),
    ))!;
    final data = c.data;
    await store.save(
      data.copyWith(
        items: [
          for (final i in data.items)
            i.id == added.id
                ? Item.fromRow({...i.toRow(), 'mode': mode.wire})
                : i,
        ],
      ),
    );
    store.others = [
      Entry(
        id: 'sams-done',
        userId: 'sam',
        deviceId: 'sams-phone',
        itemId: added.id,
        op: EntryOp.complete,
        visibility: EntryVisibility.shared,
        occurredOn: _tuesday,
        recordedAt: _t0.subtract(const Duration(minutes: 5)),
        tz: 'UTC',
        source: EntrySource.manual,
        idempotencyKey: 'shared:sams-done',
      ),
    ];
    await c.load();
    return (c, c.reads.itemById(added.id)!);
  }

  test('SC1 another member\'s done makes my shared item done; it is not '
      'mine to undo (SY3)', () async {
    final (c, item) = await withSamsDone(ItemMode.shared);
    final view = c.reads.viewFor(item);
    expect(view.isDue, isFalse);
    final todays = view.periods.firstWhere(
      (p) => p.occurrence.contains(_tuesday),
    );
    expect(todays.creditedTo, 'sam');
    expect(c.reads.doneToday(item), isNull);
  });

  test('RM2 another member\'s done suppresses my reminder for today', () async {
    final (c, _) = await withSamsDone(ItemMode.shared);
    final port = FakePort();
    await replan(c, port);
    expect(times(port).first, DateTime.utc(2026, 11, 18, 8));
  });

  test('SC1 another person\'s entry on an item that is not shared counts '
      'for nothing', () async {
    final (c, item) = await withSamsDone(ItemMode.justMe);
    expect(c.reads.viewFor(item).isDue, isTrue);
    final port = FakePort();
    await replan(c, port);
    expect(times(port).first, DateTime.utc(2026, 11, 17, 8));
  });

  test(
    'XP1 another member\'s entries are never in my data or my export',
    () async {
      final (c, _) = await withSamsDone(ItemMode.shared);
      expect(c.data.entries.map((e) => e.id), isNot(contains('sams-done')));
      expect(c.reads.exportJson(), isNot(contains('sams-done')));
    },
  );
}
