import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';

import 'database.dart';
import 'ddl.dart';
import 'local_state.dart';
import 'migrations.dart';
import 'outbox.dart';
import 'schema.dart';
import 'v01_move.dart';
import 'violation.dart';

/// Stores Tend's data in the local database and enforces the rules the schema
/// cannot (tech spec TX12, TX17, TX23, TX31, TX32).
///
/// It reads and writes the same [TendBackup] the app and the export use, so
/// the app can swap its store without changing a screen. [save] takes the
/// whole next state and applies only what changed, in one transaction:
///
/// - **Append-only tables** (entries, versions, events, overrides): new rows
///   are inserted; an existing row may not change or disappear.
/// - **Pauses** may only have their end set or moved earlier (L4).
/// - **Last-write-wins tables** (items, reminders, categories, tags,
///   settings) are updated in place. An item's structure, zone, creator and
///   creation time are fixed for life (U1, T5), and an item is removed only by
///   [purgeItem].
/// - **Idempotency keys are unique** (E8), and every row must point at
///   something that exists.
///
/// A refused save throws [StorageViolation] and writes nothing.
class TendDataStore {
  TendDataStore(this.db, {required this.newId, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final TendDatabase db;
  final IdGenerator newId;
  final DateTime Function() _clock;

  static const _stateVersion = 'schema_version';
  static const _stateDevice = 'device_id';

  // ---- Opening ----------------------------------------------------------

  /// Prepares the database: brings its tables up to [tendSchema] (the schema
  /// step), records the data version and device id on first use, and runs any
  /// data migrations (TX21). Refuses data written by a newer app (TX22).
  ///
  /// [v01] gives the rows of a v0.1 database on this phone, or null without
  /// one; they are moved in one transaction right after the schema step,
  /// before the device id is read or made (TX87). Returns what the move did;
  /// a failed move throws, and the next open tries again.
  Future<V01Move> open({Future<V01Rows?> Function()? v01}) async {
    await db.transaction((tx) => applySchema(tx, tendSchema));
    final move = v01 == null
        ? V01Move.nothing
        : await db.transaction((tx) => moveFromV01(tx, v01, now: _clock()));
    final stored = await localState(_stateVersion);
    var current = stored == null ? dataVersion : int.parse(stored);
    if (current > dataVersion) {
      throw StorageViolation(
        'TX22',
        'This data was saved by a newer version of the app '
            '(data version $current, this app reads $dataVersion).',
      );
    }
    if (stored == null) await setLocalState(_stateVersion, '$dataVersion');
    if (await localState(_stateDevice) == null) {
      await setLocalState(_stateDevice, newId());
    }
    current = await migrate(
      current: current,
      migrations: dataMigrations,
      transaction: db.transaction,
      saveVersion: (tx, v) => setLocalState(_stateVersion, '$v', on: tx),
    );
    return move;
  }

  /// The signed-in account, or null while signed out. Changes are recorded
  /// in the outbox only while there is one (TX70).
  Future<String?> account() => localState(accountIdKey);

  /// The unsent changes, oldest first (TX46).
  Future<List<OutboxChange>> outbox() async => [
    for (final row in await db.getAll('SELECT * FROM sync_outbox ORDER BY seq'))
      OutboxChange.fromRow(row),
  ];

  /// Whether anything of [itemId] waits to be uploaded, or was refused
  /// (TX85): before an invite, the server must have the item (9.10).
  Future<bool> unsent(String itemId) async => (await db.getAll(
    'SELECT 1 FROM sync_outbox WHERE item_id = ? LIMIT 1',
    [itemId],
  )).isNotEmpty;

  /// This device's id, the tie-break for entries (SY6).
  Future<String> deviceId() async => (await localState(_stateDevice))!;

  Future<String?> localState(String key) async {
    final rows = await db.getAll('SELECT value FROM local_state WHERE id = ?', [
      key,
    ]);
    return rows.isEmpty ? null : rows.single['value'] as String?;
  }

  /// Sets one local-state value, through [on] when inside a transaction.
  Future<void> setLocalState(String key, String value, {SqlRunner? on}) async {
    final r = on ?? db;
    final rows = await r.getAll('SELECT id FROM local_state WHERE id = ?', [
      key,
    ]);
    if (rows.isEmpty) {
      await r.execute(
        'INSERT INTO local_state (id, key, value) VALUES (?, ?, ?)',
        [key, key, value],
      );
    } else {
      await r.execute('UPDATE local_state SET value = ? WHERE id = ?', [
        value,
        key,
      ]);
    }
  }

  // ---- Reading ----------------------------------------------------------

  /// Everything in the database.
  Future<TendBackup> load() => _load(db);

  Future<List<Map<String, Object?>>> _rows(SqlRunner r, String table) =>
      r.getAll('SELECT * FROM $table ORDER BY id');

  Future<TendBackup> _load(SqlRunner r) async {
    final itemTags = <String, List<String>>{};
    for (final row in await _rows(r, 'item_tags')) {
      itemTags
          .putIfAbsent(row['item_id'] as String, () => [])
          .add(row['tag_id'] as String);
    }
    final items = [
      for (final row in await _rows(r, 'items'))
        Item.fromRow(row, tags: [...?itemTags[row['id'] as String]]..sort()),
    ];
    return TendBackup(
      categories: [
        for (final row in await _rows(r, 'categories')) Category.fromRow(row),
      ],
      tags: [for (final row in await _rows(r, 'tags')) Tag.fromRow(row)],
      items: items,
      versions: [
        for (final row in await _rows(r, 'item_versions'))
          ItemVersion.fromRow(row),
      ],
      events: [
        for (final row in await _rows(r, 'item_events')) ItemEvent.fromRow(row),
      ],
      entries: [
        for (final row in await r.getAll(
          'SELECT * FROM entries ORDER BY recorded_at, device_id, id',
        ))
          Entry.fromRow(row),
      ],
      pauses: [for (final row in await _rows(r, 'pauses')) Pause.fromRow(row)],
      overrides: [
        for (final row in await _rows(r, 'occurrence_overrides'))
          OccurrenceOverride.fromRow(row),
      ],
      reminders: [
        for (final row in await _rows(r, 'reminders')) Reminder.fromRow(row),
      ],
      settings: [
        for (final row in await _rows(r, 'settings')) SettingRow.fromRow(row),
      ],
    );
  }

  /// What the phone holds about other people: the received tables (tech
  /// spec 9.2, 9.4), never written here.
  Future<SocialData> loadSocial() => db.transaction((r) async {
    final versions = <String, List<Map<String, Object?>>>{};
    for (final v in await _rows(r, 'partner_item_versions')) {
      versions.putIfAbsent(v['item_id'] as String, () => []).add(v);
    }
    return SocialData(
      people: [for (final row in await _rows(r, 'people')) Person.fromRow(row)],
      pairings: [
        for (final row in await _rows(r, 'pairings')) Pairing.fromRow(row),
      ],
      pairingMembers: [
        for (final row in await _rows(r, 'pairing_members'))
          PairingMember.fromRow(row),
      ],
      itemMembers: [
        for (final row in await _rows(r, 'item_members'))
          ItemMember.fromRow(row),
      ],
      partnerItems: [
        for (final row in await _rows(r, 'partner_items'))
          partnerItemFromRows(row, versions[row['id']] ?? const []),
      ],
      sharedEntries: [
        for (final row in await r.getAll(
          'SELECT * FROM shared_entries ORDER BY recorded_at, id',
        ))
          sharedEntryFromRow(row),
      ],
      cheers: [
        for (final row in await r.getAll(
          'SELECT * FROM cheers ORDER BY sent_at, id',
        ))
          Cheer.fromRow(row),
      ],
    );
  });

  /// Records a cheer the person sends (SO11) and queues it to upload, in
  /// one transaction. Only while signed in: a cheer goes to someone, so it
  /// means nothing on this phone alone. A repeat of the same cheer adds
  /// nothing; the server checks who may send it (TX29a).
  Future<void> addCheer(Cheer cheer) => db.transaction((tx) async {
    final out = await _outbox(tx);
    if (out == null) {
      _violate('SO11', 'A cheer is sent only while signed in.');
    }
    final was = await tx.getAll('SELECT id FROM cheers WHERE id = ?', [
      cheer.id,
    ]);
    if (was.isNotEmpty) return;
    await _insert(tx, 'cheers', cheer.toRow(), out);
  });

  // ---- Writing ----------------------------------------------------------

  /// Writes a change, all in one transaction (TX31). Throws
  /// [StorageViolation], writing nothing, if it would break a rule (see the
  /// class comment).
  ///
  /// With [base], the state the caller loaded and changed into [next], only
  /// that change is applied to the database as it is now (TX82):
  ///
  /// - rows the caller added are added, and rows it removed are removed
  ///   (where the table allows it);
  /// - in a row the caller changed, only the columns it changed are written,
  ///   so a column changed underneath (by sync, or by a background isolate)
  ///   keeps its new value;
  /// - rows the caller never saw, added since it loaded, are kept.
  ///
  /// The rules are checked on the result. Without [base], the database is
  /// made to hold exactly [next]: for a first fill and for tests.
  Future<void> save(TendBackup next, {TendBackup? base}) =>
      db.transaction((tx) async {
        final current = await _load(tx);
        final target = base == null ? next : _rebase(current, base, next);
        _check(current, target);
        await _apply(tx, current, target, await _outbox(tx));
      });

  /// [current] with the change from [base] to [next] applied (TX82).
  TendBackup _rebase(TendBackup current, TendBackup base, TendBackup next) {
    List<T> merge<T>(
      List<T> Function(TendBackup) rows, {
      required String Function(T) idOf,
      required Map<String, Object?> Function(T) rowOf,
      required T Function(Map<String, Object?>) fromRow,
    }) => _mergeRows(
      rows(current),
      rows(base),
      rows(next),
      idOf: idOf,
      rowOf: rowOf,
      fromRow: fromRow,
    );

    // An item's tag ids ride along as one more column, so a changed tag set
    // is merged like any other changed value.
    Map<String, Object?> itemRow(Item i) => {
      ...i.toRow(),
      '_tags': jsonEncode(i.tags),
    };
    Item itemFromRow(Map<String, Object?> row) => Item.fromRow(
      row,
      tags: [for (final t in jsonDecode(row['_tags'] as String) as List) '$t'],
    );

    return TendBackup(
      categories: merge(
        (d) => d.categories,
        idOf: (c) => c.id,
        rowOf: (c) => c.toRow(),
        fromRow: Category.fromRow,
      ),
      tags: merge(
        (d) => d.tags,
        idOf: (t) => t.id,
        rowOf: (t) => t.toRow(),
        fromRow: Tag.fromRow,
      ),
      items: merge(
        (d) => d.items,
        idOf: (i) => i.id,
        rowOf: itemRow,
        fromRow: itemFromRow,
      ),
      versions: merge(
        (d) => d.versions,
        idOf: (v) => v.id,
        rowOf: (v) => v.toRow(),
        fromRow: ItemVersion.fromRow,
      ),
      events: merge(
        (d) => d.events,
        idOf: (e) => e.id,
        rowOf: (e) => e.toRow(),
        fromRow: ItemEvent.fromRow,
      ),
      entries: merge(
        (d) => d.entries,
        idOf: (e) => e.id,
        rowOf: (e) => e.toRow(),
        fromRow: Entry.fromRow,
      ),
      pauses: merge(
        (d) => d.pauses,
        idOf: (p) => p.id,
        rowOf: (p) => p.toRow(),
        fromRow: Pause.fromRow,
      ),
      overrides: merge(
        (d) => d.overrides,
        idOf: (o) => o.id,
        rowOf: (o) => o.toRow(),
        fromRow: OccurrenceOverride.fromRow,
      ),
      reminders: merge(
        (d) => d.reminders,
        idOf: (r) => r.id,
        rowOf: (r) => r.toRow(),
        fromRow: Reminder.fromRow,
      ),
      settings: merge(
        (d) => d.settings,
        idOf: (s) => s.id,
        rowOf: (s) => s.toRow(),
        fromRow: SettingRow.fromRow,
      ),
    );
  }

  /// One table of [_rebase]. Starts from [current] (in its order, then new
  /// rows in [next]'s order) and applies the change from [base] to [next]:
  ///
  /// - in [base], not in [next]: removed. The table's rules then decide
  ///   whether a removal is allowed (it is not for append-only rows, items
  ///   or pauses).
  /// - not in [base]: [next]'s row. If the database already holds a
  ///   different row with that id, the table's rules decide.
  /// - in both and different: the columns that differ are written over the
  ///   current row. If the row is gone from the database, [next]'s row
  ///   comes back.
  /// - in both and the same: whatever the database holds now, or nothing if
  ///   it is gone.
  List<T> _mergeRows<T>(
    List<T> current,
    List<T> base,
    List<T> next, {
    required String Function(T) idOf,
    required Map<String, Object?> Function(T) rowOf,
    required T Function(Map<String, Object?>) fromRow,
  }) {
    final out = {for (final c in current) idOf(c): c};
    final before = {for (final b in base) idOf(b): b};
    final after = {for (final n in next) idOf(n)};
    for (final id in before.keys) {
      if (!after.contains(id)) out.remove(id);
    }
    for (final n in next) {
      final id = idOf(n);
      final was = before[id];
      if (was == null) {
        out[id] = n;
        continue;
      }
      final a = rowOf(was);
      final b = rowOf(n);
      if (_same(a, b)) continue;
      final now = out[id];
      if (now == null) {
        out[id] = n;
        continue;
      }
      out[id] = fromRow({
        ...rowOf(now),
        for (final k in b.keys)
          if (a[k] != b[k]) k: b[k],
      });
    }
    return out.values.toList();
  }

  /// Adds [entries] without reading the rest of the data back: the fast path
  /// for a tap (tech spec section 1, under 100 ms). The same rules as [save]
  /// apply to the new rows (TX12, TX17, E4 to E8 and the domain's check),
  /// read from the database only for what they touch. All or none are
  /// written. An entry already stored with the same id and content is
  /// skipped, so a retry is harmless.
  Future<void> appendEntries(Iterable<Entry> entries) => db.transaction((
    tx,
  ) async {
    final out = await _outbox(tx);
    final batch = entries.toList();
    final inBatch = {for (final e in batch) e.id: e};
    final keys = <String, String>{};
    final versionsByItem = <String, List<ItemVersion>>{};
    final settings = _settingsOf([
      for (final row in await _rows(tx, 'settings')) SettingRow.fromRow(row),
    ]);

    Future<Entry?> stored(String id) async {
      final rows = await tx.getAll('SELECT * FROM entries WHERE id = ?', [id]);
      return rows.isEmpty ? null : Entry.fromRow(rows.single);
    }

    for (final e in batch) {
      final was = await stored(e.id);
      if (was != null) {
        if (!_same(was.toRow(), e.toRow())) {
          _violate(
            'TX12',
            'A row in entries was changed; entries is '
                'append-only.',
          );
        }
        continue;
      }

      var versions = versionsByItem[e.itemId];
      if (versions == null) {
        final items = await tx.getAll('SELECT id FROM items WHERE id = ?', [
          e.itemId,
        ]);
        if (items.isEmpty) {
          _violate(
            'TX17',
            'A row in entries refers to an item that does not exist.',
          );
        }
        versions = versionsByItem[e.itemId] = [
          for (final row in await tx.getAll(
            'SELECT * FROM item_versions WHERE item_id = ?',
            [e.itemId],
          ))
            ItemVersion.fromRow(row),
        ];
      }

      if (e.amount != null && (e.amount!.isNaN || e.amount!.isNegative)) {
        _violate('E4', 'An entry has a negative amount.');
      }
      final sameKey = await tx.getAll(
        'SELECT id FROM entries WHERE idempotency_key = ? AND id != ?',
        [e.idempotencyKey, e.id],
      );
      final other = keys[e.idempotencyKey];
      if (sameKey.isNotEmpty || (other != null && other != e.id)) {
        _violate(
          'E8',
          'Two entries share the idempotency key "${e.idempotencyKey}".',
        );
      }
      keys[e.idempotencyKey] = e.id;
      if (e.op == EntryOp.void_) {
        final target = inBatch[e.voids] ?? await stored(e.voids!);
        if (target == null) {
          _violate('E5', 'A void refers to an entry that does not exist.');
        } else if (target.op == EntryOp.void_) {
          _violate('E5', 'A void cannot itself be voided.');
        }
      }
      if (e.supersedes != null &&
          !inBatch.containsKey(e.supersedes) &&
          await stored(e.supersedes!) == null) {
        _violate('E6', 'An entry replaces one that does not exist.');
      }
      _checkNewEntry(e, versions, settings);
      await _insert(tx, 'entries', e.toRow(), out);
    }
  });

  /// The user's saved settings, so entry limits they raised (E4, E7) are the
  /// ones checked. The store holds one person's settings.
  static UserSettings _settingsOf(Iterable<SettingRow> rows) =>
      UserSettings.fromKeyValues({for (final r in rows) r.key: r.value});

  /// The domain's check of a new entry against the version in effect on its
  /// day (TX17, E4, E7, RT1, MV6, 5.3). Void targets and duplicate keys are
  /// checked by the caller; two undos of one entry are allowed, since two
  /// phones can each undo offline once sync exists. The store has no zone
  /// database, so "today" is the date in the zone furthest ahead (UTC+14):
  /// no real zone's date is refused as being in the future.
  void _checkNewEntry(
    Entry e,
    List<ItemVersion>? versions,
    UserSettings settings,
  ) {
    if (versions == null || versions.isEmpty) return;
    final now = _clock().toUtc();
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
      _violate(
        issues.first.rule,
        'An entry is not valid: ${issues.first.message}.',
      );
    }
  }

  void _violate(String rule, String message) =>
      throw StorageViolation(rule, message);

  // Rules over the whole next state (TX17).
  void _check(TendBackup cur, TendBackup next) {
    final itemIds = {for (final i in next.items) i.id};
    final categoryIds = {for (final c in next.categories) c.id};
    final tagIds = {for (final t in next.tags) t.id};

    void owned(String table, String? id) {
      if (id != null && !itemIds.contains(id)) {
        _violate(
          'TX17',
          'A row in $table refers to an item that does not exist.',
        );
      }
    }

    for (final i in next.items) {
      if (i.categoryId != null && !categoryIds.contains(i.categoryId)) {
        _violate(
          'TX17',
          'Item "${i.name}" is in a category that does not exist.',
        );
      }
      for (final t in i.tags) {
        if (!tagIds.contains(t)) {
          _violate('TX17', 'Item "${i.name}" has a tag that does not exist.');
        }
      }
    }
    for (final v in next.versions) {
      owned('item_versions', v.itemId);
    }
    for (final e in next.events) {
      owned('item_events', e.itemId);
    }
    for (final o in next.overrides) {
      owned('occurrence_overrides', o.itemId);
    }
    for (final r in next.reminders) {
      owned('reminders', r.itemId);
    }
    for (final p in next.pauses) {
      owned('pauses', p.itemId);
    }

    final entryById = {for (final e in next.entries) e.id: e};
    final keys = <String, String>{};
    for (final e in next.entries) {
      owned('entries', e.itemId);
      if (e.amount != null && (e.amount!.isNaN || e.amount!.isNegative)) {
        _violate('E4', 'An entry has a negative amount.');
      }
      final other = keys[e.idempotencyKey];
      if (other != null && other != e.id) {
        _violate(
          'E8',
          'Two entries share the idempotency key "${e.idempotencyKey}".',
        );
      }
      keys[e.idempotencyKey] = e.id;
      if (e.op == EntryOp.void_) {
        final target = entryById[e.voids];
        if (target == null) {
          _violate('E5', 'A void refers to an entry that does not exist.');
        } else if (target.op == EntryOp.void_) {
          _violate('E5', 'A void cannot itself be voided.');
        }
      }
      if (e.supersedes != null && !entryById.containsKey(e.supersedes)) {
        _violate('E6', 'An entry replaces one that does not exist.');
      }
    }

    // New entries must be valid (TX17, E4, E7, RT1, MV6, 5.3): the domain
    // checks them against the version in effect on their day. Void targets
    // and duplicate keys are checked above over the whole next state; two
    // undos of one entry are allowed here, since two phones can each undo
    // offline once sync exists. The store has no zone database, so "today"
    // is the date in the zone furthest ahead (UTC+14): no real zone's date
    // is refused as being in the future.
    final versionsByItem = <String, List<ItemVersion>>{};
    for (final v in next.versions) {
      versionsByItem.putIfAbsent(v.itemId, () => []).add(v);
    }
    final knownEntries = {for (final e in cur.entries) e.id};
    final settings = _settingsOf(next.settings);
    for (final e in next.entries) {
      if (knownEntries.contains(e.id)) continue;
      _checkNewEntry(e, versionsByItem[e.itemId], settings);
    }

    // New definitions must be valid (TX17): the domain checks them.
    final knownVersions = {for (final v in cur.versions) v.id};
    for (final v in next.versions) {
      if (knownVersions.contains(v.id)) continue;
      final issues = validateVersion(v);
      if (issues.isNotEmpty) {
        _violate('TX17', 'A new version is not valid: ${issues.first}');
      }
    }

    // An item's identity is fixed for life (U1, T5).
    final curItems = {for (final i in cur.items) i.id: i};
    for (final i in next.items) {
      final was = curItems[i.id];
      if (was == null) continue;
      if (was.structure != i.structure ||
          was.timezone != i.timezone ||
          was.createdBy != i.createdBy ||
          was.createdAt != i.createdAt) {
        _violate(
          'U1',
          'An item\'s structure, zone and creator are fixed when it is made.',
        );
      }
    }
    for (final i in cur.items) {
      if (!itemIds.contains(i.id)) {
        _violate('L3', 'An item is only removed by purging it.');
      }
    }
  }

  bool _same(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || a[k] != b[k]) return false;
    }
    return true;
  }

  /// The outbox for the transaction [tx], or null while signed out (TX70).
  Future<OutboxWriter?> _outbox(SqlRunner tx) =>
      OutboxWriter.open(tx, txId: newId(), now: _clock());

  /// Inserts [row], and records it in [out] (TX81).
  Future<void> _insert(
    SqlRunner r,
    String table,
    Map<String, Object?> row, [
    OutboxWriter? out,
  ]) async {
    final names = row.keys.toList();
    await r.execute(
      'INSERT INTO $table (${names.join(', ')}) '
      'VALUES (${List.filled(names.length, '?').join(', ')})',
      [for (final n in names) row[n]],
    );
    await out?.put(table, row);
  }

  /// Writes the columns of [row] that differ from [old], and records just
  /// those in [out] (TX81; per-column last write wins, 9.8).
  Future<void> _update(
    SqlRunner r,
    String table,
    Map<String, Object?> old,
    Map<String, Object?> row, [
    OutboxWriter? out,
  ]) async {
    final changed = {
      for (final k in row.keys)
        if (k != 'id' && old[k] != row[k]) k: row[k],
    };
    if (changed.isEmpty) return;
    final names = changed.keys.toList();
    await r.execute(
      'UPDATE $table SET ${names.map((n) => '$n = ?').join(', ')} WHERE id = ?',
      [for (final n in names) changed[n], row['id']],
    );
    await out?.patch(
      table,
      row['id'] as String,
      changed,
      itemId: OutboxWriter.itemOf(table, row),
    );
  }

  /// Deletes the row [old], and records the removal in [out] (TX81).
  Future<void> _delete(
    SqlRunner r,
    String table,
    Map<String, Object?> old, [
    OutboxWriter? out,
  ]) async {
    final id = old['id'] as String;
    await r.execute('DELETE FROM $table WHERE id = ?', [id]);
    await out?.delete(table, id, itemId: OutboxWriter.itemOf(table, old));
  }

  /// Append-only: insert new rows, refuse any change or removal (TX12).
  Future<void> _appendOnly<T>(
    SqlRunner tx, {
    required String table,
    required Iterable<T> existing,
    required Iterable<T> next,
    required String Function(T) idOf,
    required Map<String, Object?> Function(T) rowOf,
    OutboxWriter? out,
  }) async {
    final have = {for (final e in existing) idOf(e): e};
    final want = {for (final n in next) idOf(n): n};
    for (final id in have.keys) {
      if (!want.containsKey(id)) {
        _violate('TX12', 'A row in $table was removed; $table is append-only.');
      }
    }
    for (final n in next) {
      final was = have[idOf(n)];
      if (was == null) {
        await _insert(tx, table, rowOf(n), out);
      } else if (!_same(rowOf(was), rowOf(n))) {
        _violate('TX12', 'A row in $table was changed; $table is append-only.');
      }
    }
  }

  /// Last-write-wins: insert new rows, update changed ones, delete missing.
  Future<void> _lww<T>(
    SqlRunner tx, {
    required String table,
    required Iterable<T> existing,
    required Iterable<T> next,
    required String Function(T) idOf,
    required Map<String, Object?> Function(T) rowOf,
    bool deleteMissing = true,
    OutboxWriter? out,
  }) async {
    final have = {for (final e in existing) idOf(e): e};
    final want = {for (final n in next) idOf(n)};
    if (deleteMissing) {
      for (final MapEntry(key: id, value: was) in have.entries) {
        if (!want.contains(id)) await _delete(tx, table, rowOf(was), out);
      }
    }
    for (final n in next) {
      final was = have[idOf(n)];
      if (was == null) {
        await _insert(tx, table, rowOf(n), out);
      } else if (!_same(rowOf(was), rowOf(n))) {
        await _update(tx, table, rowOf(was), rowOf(n), out);
      }
    }
  }

  Future<void> _apply(
    SqlRunner tx,
    TendBackup cur,
    TendBackup next,
    OutboxWriter? out,
  ) async {
    // Parents first, so every row has what it points at.
    await _lww(
      tx,
      table: 'categories',
      existing: cur.categories,
      next: next.categories,
      idOf: (c) => c.id,
      rowOf: (c) => c.toRow(),
      out: out,
    );
    await _lww(
      tx,
      table: 'tags',
      existing: cur.tags,
      next: next.tags,
      idOf: (t) => t.id,
      rowOf: (t) => t.toRow(),
      out: out,
    );
    await _lww(
      tx,
      table: 'items',
      existing: cur.items,
      next: next.items,
      idOf: (i) => i.id,
      rowOf: (i) => i.toRow(),
      deleteMissing: false,
      out: out,
    );
    await _applyItemTags(tx, cur, next, out);

    await _appendOnly(
      tx,
      table: 'item_versions',
      existing: cur.versions,
      next: next.versions,
      idOf: (v) => v.id,
      rowOf: (v) => v.toRow(),
      out: out,
    );
    await _appendOnly(
      tx,
      table: 'item_events',
      existing: cur.events,
      next: next.events,
      idOf: (e) => e.id,
      rowOf: (e) => e.toRow(),
      out: out,
    );
    await _appendOnly(
      tx,
      table: 'entries',
      existing: cur.entries,
      next: next.entries,
      idOf: (e) => e.id,
      rowOf: (e) => e.toRow(),
      out: out,
    );
    await _appendOnly(
      tx,
      table: 'occurrence_overrides',
      existing: cur.overrides,
      next: next.overrides,
      idOf: (o) => o.id,
      rowOf: (o) => o.toRow(),
      out: out,
    );
    await _applyPauses(tx, cur, next, out);

    await _lww(
      tx,
      table: 'reminders',
      existing: cur.reminders,
      next: next.reminders,
      idOf: (r) => r.id,
      rowOf: (r) => r.toRow(),
      out: out,
    );
    await _lww(
      tx,
      table: 'settings',
      existing: cur.settings,
      next: next.settings,
      idOf: (s) => s.id,
      rowOf: (s) => s.toRow(),
      out: out,
    );
  }

  /// Pauses are inserted, and an end may be set or moved earlier (L4).
  Future<void> _applyPauses(
    SqlRunner tx,
    TendBackup cur,
    TendBackup next,
    OutboxWriter? out,
  ) async {
    final have = {for (final p in cur.pauses) p.id: p};
    final want = {for (final p in next.pauses) p.id};
    for (final id in have.keys) {
      if (!want.contains(id)) {
        _violate('L4', 'A pause cannot be removed; end it instead.');
      }
    }
    for (final p in next.pauses) {
      final was = have[p.id];
      if (was == null) {
        await _insert(tx, 'pauses', p.toRow(), out);
        continue;
      }
      final a = was.toRow();
      final b = p.toRow();
      final onlyEndChanged = _same(
        {...a}..remove('to_date'),
        {...b}..remove('to_date'),
      );
      if (!onlyEndChanged) {
        _violate('L4', 'A pause can only have its end date set.');
      }
      if (a['to_date'] != b['to_date']) {
        if (p.to == null || (was.to != null && !p.to!.isBefore(was.to!))) {
          _violate('L4', 'A pause end can only move earlier.');
        }
        await _update(tx, 'pauses', a, b, out);
      }
    }
  }

  Future<void> _applyItemTags(
    SqlRunner tx,
    TendBackup cur,
    TendBackup next,
    OutboxWriter? out,
  ) async {
    final had = {for (final i in cur.items) i.id: i.tags.toSet()};
    for (final i in next.items) {
      final before = had[i.id] ?? <String>{};
      final after = i.tags.toSet();
      Map<String, Object?> row(String t) => {
        'id': '${i.id}:$t',
        'item_id': i.id,
        'tag_id': t,
      };
      for (final t in before.difference(after)) {
        await _delete(tx, 'item_tags', row(t), out);
      }
      for (final t in after.difference(before)) {
        await _insert(tx, 'item_tags', row(t), out);
      }
    }
  }

  // ---- Accounts (9.9, TX49, TX86) ---------------------------------------

  /// The person's own tables and the column naming the person in each.
  static const _personColumns = {
    'categories': 'created_by',
    'tags': 'created_by',
    'items': 'created_by',
    'item_versions': 'created_by',
    'item_events': 'user_id',
    'occurrence_overrides': 'created_by',
    'pauses': 'created_by',
    'settings': 'user_id',
    'entries': 'user_id',
  };

  /// Makes this phone's data [accountId]'s, on signing in (9.9, TX49), in
  /// one transaction:
  ///
  /// - with no account yet, every row's person becomes [accountId] (the one
  ///   change append-only rows allow, TX12), the account is recorded, and
  ///   every row is queued to upload, parents first, so a first round sends
  ///   it all. Rows keep their ids, so a second phone of an account that
  ///   already has data adds its own rows and duplicates nothing;
  /// - signed in to [accountId] before (and signed out since), nothing
  ///   changes: sync carries on with what is unsent (TX86);
  /// - holding another account's data, it is refused with [StorageViolation]
  ///   `TX86`, writing nothing: two accounts are never merged. The way out is
  ///   to export, then [erase].
  Future<AccountMove> moveToAccount(String accountId) => db.transaction((
    tx,
  ) async {
    final held = await readLocalState(tx, accountIdKey);
    if (held == accountId) return AccountMove.alreadyThis;
    if (held != null) {
      _violate(
        'TX86',
        'This phone holds another account\'s data. Export it, then erase '
            'this phone\'s data, to sign in as someone else.',
      );
    }

    for (final MapEntry(key: table, value: column) in _personColumns.entries) {
      await tx.execute('UPDATE $table SET $column = ?', [accountId]);
    }
    await _moveSettingIds(tx, accountId);
    // Safe to drop (TX13), and computed for the old id.
    await tx.execute('DELETE FROM period_cache');

    await writeLocalState(tx, accountIdKey, accountId);
    final out = (await _outbox(tx))!;
    final all = await _load(tx);
    Future<void> putAll<T>(
      String table,
      Iterable<T> rows,
      Map<String, Object?> Function(T) rowOf,
    ) async {
      for (final r in rows) {
        await out.put(table, rowOf(r));
      }
    }

    await putAll('categories', all.categories, (c) => c.toRow());
    await putAll('tags', all.tags, (t) => t.toRow());
    await putAll('items', all.items, (i) => i.toRow());
    await putAll('item_tags', [
      for (final i in all.items)
        for (final t in i.tags) (i.id, t),
    ], (it) => {'id': '${it.$1}:${it.$2}', 'item_id': it.$1, 'tag_id': it.$2});
    await putAll('item_versions', all.versions, (v) => v.toRow());
    await putAll('item_events', all.events, (e) => e.toRow());
    await putAll('occurrence_overrides', all.overrides, (o) => o.toRow());
    await putAll('pauses', all.pauses, (p) => p.toRow());
    await putAll('reminders', all.reminders, (r) => r.toRow());
    await putAll('settings', all.settings, (s) => s.toRow());
    await putAll('entries', _namedFirst(all.entries), (e) => e.toRow());
    return AccountMove.moved;
  });

  /// Settings ids are `<user_id>:<key>` (4.2), so they move too. Should two
  /// people's settings be here (a restored backup), the newest per key stays.
  Future<void> _moveSettingIds(SqlRunner tx, String accountId) async {
    final newest = <String, Map<String, Object?>>{};
    for (final row in await tx.getAll(
      'SELECT * FROM settings ORDER BY updated_at, id',
    )) {
      newest[row['key'] as String] = row;
    }
    await tx.execute('DELETE FROM settings');
    for (final row in newest.values) {
      await _insert(tx, 'settings', {...row, 'id': '$accountId:${row['key']}'});
    }
  }

  /// [entries] in recording order, with every entry after any entry it voids
  /// or supersedes, so the server has what each one names (9.9).
  static List<Entry> _namedFirst(List<Entry> entries) {
    final byId = {for (final e in entries) e.id: e};
    final done = <String>{};
    final order = <Entry>[];
    void add(Entry e) {
      if (!done.add(e.id)) return;
      for (final named in [e.voids, e.supersedes]) {
        final n = byId[named];
        if (n != null) add(n);
      }
      order.add(e);
    }

    entries.forEach(add);
    return order;
  }

  /// Erases everything this phone holds, its account included, keeping only
  /// the device id and data version: the way out of TX86, after an export.
  /// Unsent changes are lost, so the app asks first.
  Future<void> erase() => db.transaction((tx) async {
    for (final t in tendSchema.tables) {
      if (t.name == 'local_state') continue;
      await tx.execute('DELETE FROM ${t.name}');
    }
    await tx.execute('DELETE FROM local_state WHERE id NOT IN (?, ?)', [
      _stateDevice,
      _stateVersion,
    ]);
  });

  // ---- Purge (L3, TX23, TX24) -------------------------------------------

  /// Deletes an item and everything that belongs to it, in one transaction.
  /// This is the only way history is destroyed (L3). On a shared item only
  /// its creator may purge it. Leaves an audit line with no content (TX24).
  Future<PurgeRecord> purgeItem(
    String itemId, {
    required String userId,
  }) => db.transaction((tx) async {
    final items = await tx.getAll('SELECT * FROM items WHERE id = ?', [itemId]);
    if (items.isEmpty) {
      _violate('L3', 'There is no such item to purge.');
    }
    final item = Item.fromRow(items.single);
    if (item.mode != ItemMode.justMe && item.createdBy != userId) {
      _violate('L3', 'Only the person who made a shared item can purge it.');
    }

    final removed = <String, int>{};
    Future<void> wipe(String table, String where) async {
      final rows = await tx.getAll('SELECT id FROM $table WHERE $where = ?', [
        itemId,
      ]);
      removed[table] = rows.length;
      if (rows.isNotEmpty) {
        await tx.execute('DELETE FROM $table WHERE $where = ?', [itemId]);
      }
    }

    for (final table in const [
      'entries',
      'item_versions',
      'item_events',
      'occurrence_overrides',
      'pauses',
      'reminders',
      'item_tags',
      'period_cache',
      'scheduled_notifications',
    ]) {
      await wipe(table, 'item_id');
    }
    await tx.execute('DELETE FROM items WHERE id = ?', [itemId]);
    removed['items'] = 1;

    // Sync (TX81): the item's unsent changes would only be refused now, so
    // they go, and the server is asked to purge it too. An item the server
    // never had is already purged there (9.3).
    final out = await _outbox(tx);
    if (out != null) {
      await tx.execute('DELETE FROM sync_outbox WHERE item_id = ?', [itemId]);
      await out.call(
        'purge_item',
        {'p_item_id': itemId},
        table: 'items',
        rowId: itemId,
        itemId: itemId,
      );
    }

    final record = PurgeRecord(
      itemId: itemId,
      at: _clock().toUtc(),
      removed: removed,
    );
    await appendPurgeRecord(tx, record);
    return record;
  });

  /// Every purge so far, oldest first.
  Future<List<PurgeRecord>> purgeLog([SqlRunner? runner]) =>
      readPurgeLog(runner ?? db);

  // ---- Scheduled notifications (TX40) ------------------------------------

  /// What the OS was last told to schedule. The plan is diffed against this,
  /// never against the OS itself.
  Future<List<ScheduledNotification>> scheduledNotifications() async => [
    for (final row in await db.getAll(
      'SELECT * FROM scheduled_notifications ORDER BY scheduled_for',
    ))
      ScheduledNotification.fromRow(row),
  ];

  /// Records that [remove] were cancelled and [add] were scheduled (a changed
  /// one replaces the old row), in one transaction.
  Future<void> recordScheduled({
    Iterable<ScheduledNotification> add = const [],
    Iterable<ScheduledNotification> remove = const [],
  }) => db.transaction((tx) async {
    for (final s in [...remove, ...add]) {
      await tx.execute('DELETE FROM scheduled_notifications WHERE id = ?', [
        s.key,
      ]);
    }
    for (final s in add) {
      final row = s.toRow();
      await tx.execute(
        'INSERT INTO scheduled_notifications (id, notification_key, '
        'notification_id, reminder_id, item_id, occurrence_key, scheduled_for) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          row['id'],
          row['notification_key'],
          row['notification_id'],
          row['reminder_id'],
          row['item_id'],
          row['occurrence_key'],
          row['scheduled_for'],
        ],
      );
    }
  });
}
