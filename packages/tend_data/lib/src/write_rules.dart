import 'package:tend_domain/tend_domain.dart';

import 'database.dart';
import 'reads.dart';
import 'rebase.dart';
import 'violation.dart';

/// The rules a write must keep that the schema cannot enforce (tech spec
/// TX12, TX17, U1, L3, E4 to E8). Each refusal throws [StorageViolation]
/// through [violate], before anything is written.
///
/// A save checks the whole next state ([checkSave]); appending entries
/// checks only the new rows, reading what they touch ([AppendRules]). Both
/// share [EntryLinkRules] and [checkNewEntry], so an entry meets the same
/// rules either way.

/// The user's saved settings, so entry limits they raised (E4, E7) are the
/// ones checked. The store holds one person's settings.
UserSettings settingsOf(Iterable<SettingRow> rows) =>
    UserSettings.fromKeyValues({for (final r in rows) r.key: r.value});

/// Rules over the whole next state [next] of a save, where the database
/// holds [cur] (TX17, U1, L3, E4 to E8). [clock] gives "now" for the
/// entry check.
///
/// References and entry links are checked where this save could break
/// them: on rows it adds or changes, and on rows pointing at something it
/// removes (QS24). A row a pull wrote and the save leaves alone is the
/// server's to vouch for: a pull page can end inside a server transaction,
/// children before their parent, and a save meanwhile must not fail on it.
Future<void> checkSave(
  TendBackup cur,
  TendBackup next, {
  required DateTime Function() clock,
}) async {
  final itemIds = {for (final i in next.items) i.id};
  final categoryIds = {for (final c in next.categories) c.id};
  final tagIds = {for (final t in next.tags) t.id};
  final hadItems = {for (final i in cur.items) i.id};
  final hadCategories = {for (final c in cur.categories) c.id};
  final hadTags = {for (final t in cur.tags) t.id};

  /// Whether [target] is missing in a way this save is answerable for: the
  /// row is its own ([touched]), or the save removed the target.
  bool broken(
    String target,
    Set<String> present,
    Set<String> had,
    bool touched,
  ) => !present.contains(target) && (touched || had.contains(target));

  void owned(String table, String? id, bool touched) {
    if (id != null && broken(id, itemIds, hadItems, touched)) {
      violate('TX17', 'A row in $table refers to an item that does not exist.');
    }
  }

  final curItems = {for (final i in cur.items) i.id: i};
  for (final i in next.items) {
    final was = curItems[i.id];
    final touched =
        was == null ||
        (!identical(was, i) &&
            (!sameRow(was.toRow(), i.toRow()) || !_sameSet(was.tags, i.tags)));
    if (i.categoryId != null &&
        broken(i.categoryId!, categoryIds, hadCategories, touched)) {
      violate('TX17', 'Item "${i.name}" is in a category that does not exist.');
    }
    for (final t in i.tags) {
      if (broken(t, tagIds, hadTags, touched)) {
        violate('TX17', 'Item "${i.name}" has a tag that does not exist.');
      }
    }
  }
  final touchedVersion = _touched(cur.versions, (v) => v.id, (v) => v.toRow());
  for (final v in next.versions) {
    owned('item_versions', v.itemId, touchedVersion(v));
  }
  final touchedEvent = _touched(cur.events, (e) => e.id, (e) => e.toRow());
  for (final e in next.events) {
    owned('item_events', e.itemId, touchedEvent(e));
  }
  final touchedOverride = _touched(
    cur.overrides,
    (o) => o.id,
    (o) => o.toRow(),
  );
  for (final o in next.overrides) {
    owned('occurrence_overrides', o.itemId, touchedOverride(o));
  }
  final touchedReminder = _touched(
    cur.reminders,
    (r) => r.id,
    (r) => r.toRow(),
  );
  for (final r in next.reminders) {
    owned('reminders', r.itemId, touchedReminder(r));
  }
  final touchedPause = _touched(cur.pauses, (p) => p.id, (p) => p.toRow());
  for (final p in next.pauses) {
    owned('pauses', p.itemId, touchedPause(p));
  }

  // Void targets, replaced entries and keys: new entries are checked
  // against the whole next state. Entries are append-only, so one already
  // stored was checked when it was written, or came from the server.
  final entryById = {for (final e in next.entries) e.id: e};
  final knownEntries = {for (final e in cur.entries) e.id};
  final storedKeys = {for (final e in cur.entries) e.idempotencyKey: e.id};
  final links = EntryLinkRules(
    find: (id) async => entryById[id],
    keyStored: (e) async {
      final other = storedKeys[e.idempotencyKey];
      return other != null && other != e.id;
    },
  );
  for (final e in next.entries) {
    final isNew = !knownEntries.contains(e.id);
    owned('entries', e.itemId, isNew);
    if (isNew) await links.check(e);
  }

  // New entries must be valid (TX17, E4, E7, RT1, MV6, 5.3): the domain
  // checks them against the version in effect on their day.
  final versionsByItem = <String, List<ItemVersion>>{};
  for (final v in next.versions) {
    versionsByItem.putIfAbsent(v.itemId, () => []).add(v);
  }
  final settings = settingsOf(next.settings);
  for (final e in next.entries) {
    if (knownEntries.contains(e.id)) continue;
    checkNewEntry(e, versionsByItem[e.itemId], settings, clock: clock);
  }

  // New definitions must be valid (TX17): the domain checks them.
  final knownVersions = {for (final v in cur.versions) v.id};
  for (final v in next.versions) {
    if (knownVersions.contains(v.id)) continue;
    final issues = validateVersion(v);
    if (issues.isNotEmpty) {
      violate('TX17', 'A new version is not valid: ${issues.first}');
    }
  }

  // An item's identity is fixed for life (U1, T5).
  for (final i in next.items) {
    final was = curItems[i.id];
    if (was == null) continue;
    if (was.structure != i.structure ||
        was.timezone != i.timezone ||
        was.createdBy != i.createdBy ||
        was.createdAt != i.createdAt) {
      violate(
        'U1',
        'An item\'s structure, zone and creator are fixed when it is made.',
      );
    }
  }
  for (final i in cur.items) {
    if (!itemIds.contains(i.id)) {
      violate('L3', 'An item is only removed by purging it.');
    }
  }
}

/// Whether a row of the next state is new or changed against [cur], the
/// rows the database holds, matched by [id] and compared by [row].
bool Function(T) _touched<T>(
  List<T> cur,
  String Function(T) id,
  Map<String, Object?> Function(T) row,
) {
  // Rows are made only for objects that are not the very ones the
  // database gave: a rebased save keeps those for what it did not change
  // (QS101).
  final had = {for (final r in cur) id(r): r};
  return (r) {
    final was = had[id(r)];
    return was == null || (!identical(was, r) && !sameRow(row(was), row(r)));
  };
}

bool _sameSet(Iterable<String> a, Iterable<String> b) {
  final sa = a.toSet();
  return sa.length == b.toSet().length && sa.containsAll(b);
}

/// The rules that tie entries to each other, checked one entry at a time in
/// writing order: amounts are not negative (E4), idempotency keys are unique
/// (E8), a void names an entry that is not itself a void (E5), and a
/// replacement names an entry that exists (E6).
///
/// The same for a save and for an append; only where the named entries are
/// looked up differs.
class EntryLinkRules {
  EntryLinkRules({required this.find, this.keyStored});

  /// The entry with the given id among those being written or kept, or null
  /// when there is none.
  final Future<Entry?> Function(String? id) find;

  /// Whether an entry already stored, other than the given one, has its
  /// idempotency key. Null when every entry is checked here.
  final Future<bool> Function(Entry e)? keyStored;

  /// The idempotency keys checked so far, each to its entry's id.
  final _keys = <String, String>{};

  /// Checks [e], throwing [StorageViolation] if it breaks a rule.
  Future<void> check(Entry e) async {
    if (e.amount != null && (e.amount!.isNaN || e.amount!.isNegative)) {
      violate('E4', 'An entry has a negative amount.');
    }
    final stored = await keyStored?.call(e) ?? false;
    final other = _keys[e.idempotencyKey];
    if (stored || (other != null && other != e.id)) {
      violate(
        'E8',
        'Two entries share the idempotency key "${e.idempotencyKey}".',
      );
    }
    _keys[e.idempotencyKey] = e.id;
    if (e.op == EntryOp.void_) {
      final target = await find(e.voids);
      if (target == null) {
        violate('E5', 'A void refers to an entry that does not exist.');
      } else if (target.op == EntryOp.void_) {
        violate('E5', 'A void cannot itself be voided.');
      }
    }
    if (e.supersedes != null && await find(e.supersedes) == null) {
      violate('E6', 'An entry replaces one that does not exist.');
    }
  }
}

/// The rules for entries added without reading the rest of the data back
/// (the store's `appendEntries`): the same as a save's (TX12, TX17, E4 to
/// E8 and the domain's check), read from the database only for what each
/// entry touches.
class AppendRules {
  AppendRules._(this._tx, List<Entry> batch, this._settings, this._clock)
    : _inBatch = {for (final e in batch) e.id: e};

  /// Starts checking [batch], the entries to append in [tx].
  static Future<AppendRules> start(
    SqlRunner tx,
    List<Entry> batch, {
    required DateTime Function() clock,
  }) async {
    final settings = settingsOf([
      for (final row in await tableRows(tx, 'settings'))
        SettingRow.fromRow(row),
    ]);
    return AppendRules._(tx, batch, settings, clock);
  }

  final SqlRunner _tx;
  final Map<String, Entry> _inBatch;
  final UserSettings _settings;
  final DateTime Function() _clock;
  late final _links = EntryLinkRules(
    find: (id) async => _inBatch[id] ?? await _stored(id!),
    keyStored: (e) async => (await _tx.getAll(
      'SELECT id FROM entries WHERE idempotency_key = ? AND id != ?',
      [e.idempotencyKey, e.id],
    )).isNotEmpty,
  );

  /// Each item's versions, read once per item.
  final _versionsByItem = <String, List<ItemVersion>>{};

  Future<Entry?> _stored(String id) async {
    final rows = await _tx.getAll('SELECT * FROM entries WHERE id = ?', [id]);
    return rows.isEmpty ? null : Entry.fromRow(rows.single);
  }

  /// Checks [e], the next entry of the batch. Returns whether to insert it:
  /// false when the same entry is already stored, so a retry is harmless.
  /// Throws [StorageViolation] if it breaks a rule.
  Future<bool> check(Entry e) async {
    final was = await _stored(e.id);
    if (was != null) {
      if (!sameRow(was.toRow(), e.toRow())) {
        violate(
          'TX12',
          'A row in entries was changed; entries is append-only.',
        );
      }
      return false;
    }

    var versions = _versionsByItem[e.itemId];
    if (versions == null) {
      final items = await _tx.getAll('SELECT id FROM items WHERE id = ?', [
        e.itemId,
      ]);
      if (items.isEmpty) {
        violate(
          'TX17',
          'A row in entries refers to an item that does not exist.',
        );
      }
      versions = _versionsByItem[e.itemId] = [
        for (final row in await _tx.getAll(
          'SELECT * FROM item_versions WHERE item_id = ?',
          [e.itemId],
        ))
          ItemVersion.fromRow(row),
      ];
    }

    await _links.check(e);
    checkNewEntry(e, versions, _settings, clock: _clock);
    return true;
  }
}

/// The domain's check of a new entry against the version in effect on its
/// day (TX17, E4, E7, RT1, MV6, 5.3). Void targets and duplicate keys are
/// checked by [EntryLinkRules]; two undos of one entry are allowed, since
/// two phones can each undo offline once sync exists. The store has no zone
/// database, so "today" is the date in the zone furthest ahead (UTC+14): no
/// real zone's date is refused as being in the future.
void checkNewEntry(
  Entry e,
  List<ItemVersion>? versions,
  UserSettings settings, {
  required DateTime Function() clock,
}) {
  if (versions == null || versions.isEmpty) return;
  final now = clock().toUtc();
  final ahead = now.add(const Duration(hours: 14));
  final latestToday = LocalDate(ahead.year, ahead.month, ahead.day);
  final version =
      versionInEffect(versions, e.forPeriod ?? e.occurredOn) ??
      (versions.toList()
            ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom)))
          .first;
  final issues = [
    for (final i in validateEntry(
      e,
      version: version,
      log: EntryLog(const []),
      now: now,
      today: latestToday,
      settings: settings,
    ))
      if (i.rule != 'E5' && i.rule != 'E8' && i.rule != 'L1') i,
  ];
  if (issues.isNotEmpty) {
    violate(
      issues.first.rule,
      'An entry is not valid: ${issues.first.message}.',
    );
  }
}
