// QS46: the pull-apply logic is plain database code, tested here directly
// over a database, without a server double.

import 'package:tend_data/src/pull_applier.dart';
import 'package:tend_data/tend_data.dart';
import 'package:test/test.dart';

import 'sqlite_database.dart';
import 'support/fixtures.dart';

void main() {
  late SqliteTestDatabase db;
  final applier = PullApplier(clock: () => t0);

  Future<Set<String>> page(List<PulledChange> changes) =>
      db.transaction((tx) => applier.applyPage(tx, changes));

  Future<List<String>> ids(String table) async => [
    for (final r in await db.getAll('SELECT id FROM $table ORDER BY id'))
      r['id'] as String,
  ];

  PulledRow partnerItem(String id) => PulledRow(
    table: 'partner_items',
    row: {
      'id': id,
      'structure': 'habit',
      'name': 'Walk',
      'timezone': 'UTC',
      'mode': 'together',
      'created_by': 'u2',
      'created_at': '2026-11-01T00:00:00Z',
    },
  );

  PulledRow access(String item, String kind) => PulledRow(
    table: 'item_access',
    row: {'id': '$item:u1', 'item_id': item, 'user_id': 'u1', 'access': kind},
  );

  setUp(() async {
    (db, _) = await open();
  });

  test('QS46 the table facts: which tables are read through access', () {
    expect(
      [
        for (final t in tendSchema.tables)
          if (t.readThroughAccess) '${t.name}.${t.itemColumn}',
      ],
      unorderedEquals([
        'partner_items.id',
        'partner_item_versions.item_id',
        'shared_entries.item_id',
        'item_members.item_id',
      ]),
    );
    expect(tendSchema.pulled('item_access')!.grantsAccess, isTrue);
    expect(tendSchema.pulled('device_state'), isNull);
    expect(tendSchema.pulled('not_a_table_yet'), isNull);
  });

  test('QS46 a changed kind of access drops what was read (TX80)', () async {
    await page([partnerItem('i1'), access('i1', 'partner')]);
    expect(await ids('partner_items'), ['i1']);

    final touched = await page([access('i1', 'member')]);
    expect(await ids('partner_items'), isEmpty);
    expect(await ids('item_access'), ['i1:u1']);
    expect(touched, containsAll(['item_access', 'partner_items']));
  });

  test('QS46 removed access forgets the item', () async {
    await page([partnerItem('i1'), access('i1', 'partner')]);
    await page([const PulledRemoval(table: 'item_access', rowId: 'i1:u1')]);
    expect(await ids('partner_items'), isEmpty);
    expect(await ids('item_access'), isEmpty);
  });

  test('QS46 a table this app does not know is ignored', () async {
    final touched = await page([
      const PulledRow(table: 'from_the_future', row: {'id': 'x'}),
    ]);
    expect(touched, isEmpty);
  });

  test('QS46 a reset replaces received rows', () async {
    await page([partnerItem('i1'), partnerItem('i2')]);
    final touched = await db.transaction(
      (tx) => applier.applyReset(tx, [partnerItem('i2')]),
    );
    expect(await ids('partner_items'), ['i2']);
    expect(touched, contains('partner_items'));
  });

  test('QS59 a reset sweeps each synced table in one delete, keeping '
      'unsent rows', () async {
    PulledRow own(String id) =>
        PulledRow(table: 'items', row: item(id).toRow());
    await page([own('i1'), own('i2'), own('i3'), own('i4')]);
    await db.execute(
      'INSERT INTO sync_outbox (id, seq, tx_id, table_name, row_id, op, data, '
      'item_id, created_at, attempts, last_error, state) '
      "VALUES ('o1', 1, 't1', 'items', 'i3', 'put', NULL, 'i3', "
      "'2026-11-01T00:00:00Z', 0, NULL, 'pending')",
    );
    db.executed.clear();
    final touched = await db.transaction(
      (tx) => applier.applyReset(tx, [own('i1')]),
    );
    expect(await ids('items'), ['i1', 'i3']);
    expect(touched, contains('items'));
    expect(
      db.executed.where((s) => s.startsWith('DELETE FROM items')),
      hasLength(1),
    );
  });
}
