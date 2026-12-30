import 'package:tend_domain/tend_domain.dart';

import 'database.dart';
import 'outbox.dart';
import 'reads.dart';
import 'table_writes.dart';
import 'violation.dart';

/// What the phone holds about other people (tech spec 9.2, 9.4), and the
/// one social row the person writes: a cheer (SO11).

/// The received tables, never written here.
Future<SocialData> readSocial(SqlRunner r) async {
  final versions = <String, List<Map<String, Object?>>>{};
  for (final v in await tableRows(r, 'partner_item_versions')) {
    versions.putIfAbsent(v['item_id'] as String, () => []).add(v);
  }
  return SocialData(
    people: [
      for (final row in await tableRows(r, 'people')) Person.fromRow(row),
    ],
    pairings: [
      for (final row in await tableRows(r, 'pairings')) Pairing.fromRow(row),
    ],
    pairingMembers: [
      for (final row in await tableRows(r, 'pairing_members'))
        PairingMember.fromRow(row),
    ],
    itemMembers: await readItemMembers(r),
    partnerItems: [
      for (final row in await tableRows(r, 'partner_items'))
        partnerItemFromRows(row, versions[row['id']] ?? const []),
    ],
    sharedEntries: await readOthersEntries(r),
    cheers: [
      for (final row in await r.getAll(
        'SELECT * FROM cheers ORDER BY sent_at, id',
      ))
        Cheer.fromRow(row),
    ],
  );
}

/// Who is and was on the Shared items (12.2), as received.
Future<List<ItemMember>> readItemMembers(SqlRunner r) async => [
  for (final row in await tableRows(r, 'item_members')) ItemMember.fromRow(row),
];

/// Other people's shared entries, as received (TX71): on Together copies and
/// on shared items. Never the person's own.
Future<List<Entry>> readOthersEntries(SqlRunner r) async => [
  for (final row in await r.getAll(
    'SELECT * FROM shared_entries ORDER BY recorded_at, id',
  ))
    sharedEntryFromRow(row),
];

/// Records [cheer] in [tx] and queues it in [out] to upload. Refused while
/// signed out ([out] is null): a cheer goes to someone, so it means nothing
/// on this phone alone. A repeat of the same cheer adds nothing.
Future<void> recordCheer(SqlRunner tx, Cheer cheer, OutboxWriter? out) async {
  if (out == null) {
    violate('SO11', 'A cheer is sent only while signed in.');
  }
  final was = await tx.getAll('SELECT id FROM cheers WHERE id = ?', [cheer.id]);
  if (was.isNotEmpty) return;
  await insertRow(tx, 'cheers', cheer.toRow(), out);
}
