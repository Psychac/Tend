import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart' show base, entry, open;

/// Data version 2: entries written with the `this-device` placeholder get the
/// phone's real id, in the table and in the queued uploads (found when the
/// server refused the first upload, 22 Dec 2026).
void main() {
  const phone = '0f8c2a52-6d1e-4b8e-9a3f-2c6b1e7d4a90';
  const other = '5b2f7c11-8e4d-4a6b-b1c9-0d3e5f7a8b21';

  Future<TendDataStore> atVersion1() async {
    final (db, s) = await open();
    await writeLocalState(s.db, 'device_id', phone);
    await s.moveToAccount('u1');
    await s.save(
      base(
        entries: [
          entry('e1', 'i1', device: 'this-device'),
          entry('e2', 'i1', device: 'this-device', sec: 1),
          entry('e3', 'i1', device: other, sec: 2),
        ],
      ),
    );
    await writeLocalState(s.db, 'schema_version', '1');
    final reopened = TendDataStore(db, newId: s.newId);
    await reopened.open();
    return reopened;
  }

  Future<Map<String, String>> devicesOf(TendDataStore s) async => {
    for (final r in await s.db.getAll('SELECT id, device_id FROM entries'))
      r['id'] as String: r['device_id'] as String,
  };

  test('placeholder device ids become the phone\'s own', () async {
    final s = await atVersion1();
    expect(await devicesOf(s), {'e1': phone, 'e2': phone, 'e3': other});
    expect(await s.localState('schema_version'), '2');
  });

  test('queued uploads of those entries carry the real id', () async {
    final s = await atVersion1();
    final queued = {
      for (final c in await s.outbox())
        if (c.table == 'entries') c.rowId: c.data!['device_id'],
    };
    expect(queued, {'e1': phone, 'e2': phone, 'e3': other});
  });

  test('a second open changes nothing', () async {
    final s = await atVersion1();
    final before = await devicesOf(s);
    await s.open();
    expect(await devicesOf(s), before);
  });
}
