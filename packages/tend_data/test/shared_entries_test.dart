// Other members' entries on a shared item (v0.3 step 3): received into
// shared_entries and read on their own, never as the person's own data.
import 'package:tend_data/src/pull_applier.dart';
import 'package:tend_data/tend_data.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  test('TX71 SC1 a member\'s received entry is read by othersEntries and '
      'never by load', () async {
    final (db, store) = await open();
    final applier = PullApplier(clock: () => t0);
    await db.transaction(
      (tx) => applier.applyPage(tx, const [
        PulledRow(
          table: 'item_access',
          row: {
            'id': 'i1:u1',
            'item_id': 'i1',
            'user_id': 'u1',
            'access': 'member',
          },
        ),
        PulledRow(
          table: 'shared_entries',
          row: {
            'id': 'sams',
            'item_id': 'i1',
            'user_id': 'sam',
            'op': 'complete',
            'occurred_on': '2026-11-17',
            'recorded_at': '2026-11-17T08:00:00.000Z',
          },
        ),
      ]),
    );

    final others = await store.othersEntries();
    expect(others.map((e) => (e.id, e.userId, e.itemId)), [
      ('sams', 'sam', 'i1'),
    ]);
    expect((await store.load()).entries, isEmpty);
  });
}
