import 'dart:convert';

import 'core.dart';
import 'crc32.dart';
import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'organization.dart';
import 'reminder.dart';
import 'settings.dart';
import 'track.dart';
import 'validate.dart';

// Export and import (spec 13.2, tech spec section 10). Sources only: derived
// values and caches are never exported (XP1). Rows use the same column names
// as the tables, with the JSON columns written as real JSON.

/// The format of the file. Files from the earlier model are not supported
/// (XP4); a file from a newer app is refused with a clear message.
const formatVersion = 1;

/// Everything a person owns, flat, as the tables hold it.
class TendBackup {
  const TendBackup({
    this.categories = const [],
    this.tags = const [],
    this.items = const [],
    this.versions = const [],
    this.events = const [],
    this.entries = const [],
    this.pauses = const [],
    this.overrides = const [],
    this.reminders = const [],
    this.settings = const [],
  });

  final List<Category> categories;
  final List<Tag> tags;

  /// Item metadata and tag ids only; versions and events are separate.
  final List<Item> items;
  final List<ItemVersion> versions;
  final List<ItemEvent> events;
  final List<Entry> entries;
  final List<Pause> pauses;
  final List<OccurrenceOverride> overrides;
  final List<Reminder> reminders;
  final List<SettingRow> settings;

  /// Splits [items] (which carry their versions and events) into the flat
  /// form.
  factory TendBackup.of({
    Iterable<Item> items = const [],
    Iterable<Category> categories = const [],
    Iterable<Tag> tags = const [],
    Iterable<Entry> entries = const [],
    Iterable<Pause> pauses = const [],
    Iterable<OccurrenceOverride> overrides = const [],
    Iterable<Reminder> reminders = const [],
    Iterable<SettingRow> settings = const [],
  }) => TendBackup(
    categories: categories.toList(),
    tags: tags.toList(),
    items: [for (final i in items) _bare(i)],
    versions: [for (final i in items) ...i.versions],
    events: [for (final i in items) ...i.events],
    entries: entries.toList(),
    pauses: pauses.toList(),
    overrides: overrides.toList(),
    reminders: reminders.toList(),
    settings: settings.toList(),
  );

  /// This data with every version's behaviour written in (U6): versions
  /// saved before it was stored get what it resolves to now, once. Returns
  /// this same object when nothing needed filling.
  ///
  /// [structures] names the structure of items not in [items] (an import's
  /// versions for items already here).
  TendBackup withFrozenBehaviour({
    Map<String, Structure> structures = const {},
  }) {
    final structureOf = {
      ...structures,
      for (final i in items) i.id: i.structure,
    };
    var changed = false;
    final next = [
      for (final v in versions)
        () {
          final f = frozenVersion(structureOf[v.itemId] ?? Structure.simple, v);
          if (!identical(f, v)) changed = true;
          return f;
        }(),
    ];
    if (!changed) return this;
    return copyWith(versions: next);
  }

  /// This data with every row [person]'s own, whoever it named. A setting's
  /// id follows its person.
  TendBackup ownedBy(String person) {
    List<T> own<T>(
      List<T> rows,
      Map<String, Object?> Function(T) toRow,
      T Function(Map<String, Object?>) fromRow,
      String column,
    ) => [
      for (final r in rows) fromRow({...toRow(r), column: person}),
    ];
    return copyWith(
      categories: own(
        categories,
        (c) => c.toRow(),
        Category.fromRow,
        'created_by',
      ),
      tags: own(tags, (t) => t.toRow(), Tag.fromRow, 'created_by'),
      items: [
        for (final i in items)
          Item.fromRow({...i.toRow(), 'created_by': person}, tags: i.tags),
      ],
      versions: [for (final v in versions) v.copyWith(createdBy: person)],
      events: own(events, (e) => e.toRow(), ItemEvent.fromRow, 'user_id'),
      entries: [for (final e in entries) e.copyWith(userId: person)],
      pauses: own(pauses, (p) => p.toRow(), Pause.fromRow, 'created_by'),
      overrides: own(
        overrides,
        (o) => o.toRow(),
        OccurrenceOverride.fromRow,
        'created_by',
      ),
      settings: own(settings, (s) => s.toRow(), SettingRow.fromRow, 'user_id'),
    );
  }

  /// This data with the named tables replaced and every other table kept.
  TendBackup copyWith({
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
    categories: categories ?? this.categories,
    tags: tags ?? this.tags,
    items: items ?? this.items,
    versions: versions ?? this.versions,
    events: events ?? this.events,
    entries: entries ?? this.entries,
    pauses: pauses ?? this.pauses,
    overrides: overrides ?? this.overrides,
    reminders: reminders ?? this.reminders,
    settings: settings ?? this.settings,
  );

  /// This data with [add]'s rows appended to every table, and each pause in
  /// [endedPauses] replacing the one with its id (an import ending a pause,
  /// L4). Settings stay as they are: the person's own win over a file's
  /// (QS84). The one place every table is merged, beside [copyWith].
  TendBackup merge(TendBackup add, {Iterable<Pause> endedPauses = const []}) {
    final ended = {for (final p in endedPauses) p.id: p};
    return TendBackup(
      categories: [...categories, ...add.categories],
      tags: [...tags, ...add.tags],
      items: [...items, ...add.items],
      versions: [...versions, ...add.versions],
      events: [...events, ...add.events],
      entries: [...entries, ...add.entries],
      pauses: [for (final p in pauses) ended[p.id] ?? p, ...add.pauses],
      overrides: [...overrides, ...add.overrides],
      reminders: [...reminders, ...add.reminders],
      settings: settings,
    );
  }

  /// Just the item [itemId] and what belongs to it: its category, tags,
  /// versions, events, entries, own pauses, overrides and reminders (UX 3.2,
  /// QS84). Settings are left out.
  TendBackup forItem(String itemId) {
    final row = items.firstWhere((i) => i.id == itemId);
    return TendBackup(
      categories: [
        for (final k in categories)
          if (k.id == row.categoryId) k,
      ],
      tags: [
        for (final t in tags)
          if (row.tags.contains(t.id)) t,
      ],
      items: [row],
      versions: [
        for (final v in versions)
          if (v.itemId == itemId) v,
      ],
      events: [
        for (final e in events)
          if (e.itemId == itemId) e,
      ],
      entries: [
        for (final e in entries)
          if (e.itemId == itemId) e,
      ],
      pauses: [
        for (final p in pauses)
          if (p.itemId == itemId) p,
      ],
      overrides: [
        for (final o in overrides)
          if (o.itemId == itemId) o,
      ],
      reminders: [
        for (final r in reminders)
          if (r.itemId == itemId) r,
      ],
    );
  }

  /// Everything but the item [itemId] and what belongs to it: what a purge
  /// leaves (L3).
  TendBackup withoutItem(String itemId) => copyWith(
    items: [
      for (final i in items)
        if (i.id != itemId) i,
    ],
    versions: [
      for (final v in versions)
        if (v.itemId != itemId) v,
    ],
    events: [
      for (final e in events)
        if (e.itemId != itemId) e,
    ],
    entries: [
      for (final e in entries)
        if (e.itemId != itemId) e,
    ],
    pauses: [
      for (final p in pauses)
        if (p.itemId != itemId) p,
    ],
    overrides: [
      for (final o in overrides)
        if (o.itemId != itemId) o,
    ],
    reminders: [
      for (final r in reminders)
        if (r.itemId != itemId) r,
    ],
  );

  /// The items with their versions and events put back.
  List<Item> get assembledItems =>
      assembledItemsKeeping(const TendBackup(), const []);

  /// [assembledItems], in one pass over versions and events, keeping each
  /// item of [previous] (assembled from [before]) whose row, versions and
  /// events are the very same objects here. A write touches one item, so
  /// the rest stay identical and caches keyed on them hold (QS96).
  List<Item> assembledItemsKeeping(TendBackup before, List<Item> previous) {
    final versionsOf = <String, List<ItemVersion>>{};
    for (final v in versions) {
      (versionsOf[v.itemId] ??= []).add(v);
    }
    final eventsOf = <String, List<ItemEvent>>{};
    for (final e in events) {
      (eventsOf[e.itemId] ??= []).add(e);
    }
    final rowsBefore = {for (final i in before.items) i.id: i};
    final kept = {for (final i in previous) i.id: i};
    return [
      for (final i in items)
        if (kept[i.id] case final old?
            when identical(rowsBefore[i.id], i) &&
                _sameObjects(old.versions, versionsOf[i.id] ?? const []) &&
                _sameObjects(old.events, eventsOf[i.id] ?? const []))
          old
        else
          i.copyWith(
            versions: versionsOf[i.id] ?? const [],
            events: eventsOf[i.id] ?? const [],
          ),
    ];
  }

  static bool _sameObjects<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var n = 0; n < a.length; n++) {
      if (!identical(a[n], b[n])) return false;
    }
    return true;
  }

  /// The preset ids the items use (XP1), sorted.
  List<String> get presetIds => ({
    for (final i in items)
      if (i.presetId != null) i.presetId!,
  }.toList()..sort());

  bool get isEmpty =>
      items.isEmpty &&
      entries.isEmpty &&
      categories.isEmpty &&
      tags.isEmpty &&
      pauses.isEmpty &&
      overrides.isEmpty &&
      reminders.isEmpty &&
      settings.isEmpty;
}

Item _bare(Item i) => i.copyWith(versions: const [], events: const []);

// ---------------------------------------------------------------------------
// Writing

/// Recursively sorts map keys, so two exports of the same data are identical
/// and diff cleanly (TX51).
///
/// Whole-number doubles become ints. The Dart VM writes `1.0` where
/// JavaScript writes `1`, so without this a file written on the phone would
/// fail its integrity check in the web build, and the reverse (XP3).
Object? _canonical(Object? v) {
  if (v is Map) {
    final keys = v.keys.cast<String>().toList()..sort();
    return {for (final k in keys) k: _canonical(v[k])};
  }
  if (v is List) return [for (final e in v) _canonical(e)];
  if (v is double && v == v.truncateToDouble() && v.abs() <= _maxSafeInt) {
    return v.toInt();
  }
  return v;
}

/// Sorted keys without number normalisation: how files were canonicalised
/// before whole doubles became ints. Only for checking older files.
Object? _sortedKeysOnly(Object? v) {
  if (v is Map) {
    final keys = v.keys.cast<String>().toList()..sort();
    return {for (final k in keys) k: _sortedKeysOnly(v[k])};
  }
  if (v is List) return [for (final e in v) _sortedKeysOnly(e)];
  return v;
}

/// The largest integer a JavaScript number holds exactly (2^53 − 1).
const _maxSafeInt = 9007199254740991.0;

Map<String, Object?> _versionOut(ItemVersion v) {
  final row = v.toRow();
  return {
    ...row,
    'schedule': jsonDecode(row['schedule'] as String),
    'tracks': jsonDecode(row['tracks'] as String),
    'policy': jsonDecode(row['policy'] as String),
    'extra': row['extra'] == null ? null : jsonDecode(row['extra'] as String),
  };
}

ItemVersion _versionIn(Map<String, Object?> j) => ItemVersion.fromRow({
  ...j,
  'schedule': jsonEncode(j['schedule']),
  'tracks': jsonEncode(j['tracks']),
  'policy': jsonEncode(j['policy']),
  'extra': j['extra'] == null ? null : jsonEncode(j['extra']),
});

Map<String, Object?> _reminderOut(Reminder r) {
  final row = r.toRow();
  return {
    ...row,
    'rule': jsonDecode(row['rule'] as String),
    'repeat': row['repeat'] == null
        ? null
        : jsonDecode(row['repeat'] as String),
    'snooze': row['snooze'] == null
        ? null
        : jsonDecode(row['snooze'] as String),
    'only_if_unmet': r.onlyIfUnmet,
  };
}

Reminder _reminderIn(Map<String, Object?> j) => Reminder.fromRow({
  ...j,
  'rule': jsonEncode(j['rule']),
  'repeat': j['repeat'] == null ? null : jsonEncode(j['repeat']),
  'snooze': j['snooze'] == null ? null : jsonEncode(j['snooze']),
  'only_if_unmet': j['only_if_unmet'] == true ? 1 : 0,
});

Map<String, Object?> _settingOut(SettingRow s) => {
  ...s.toRow(),
  'value': s.value,
};

SettingRow _settingIn(Map<String, Object?> j) =>
    SettingRow.fromRow({...j, 'value': jsonEncode(j['value'])});

Map<String, Object?> _itemOut(Item i) => {...i.toRow(), 'tags': i.tags};

Item _itemIn(Map<String, Object?> j) => Item.fromRow(
  j,
  tags: [
    for (final t in (j['tags'] as List<Object?>? ?? const [])) t as String,
  ],
);

/// The sections of the file, each a list of rows sorted by id (entries by
/// their fold order, E1).
Map<String, List<Map<String, Object?>>> _sections(
  TendBackup b,
  bool includePrivate,
) {
  List<Map<String, Object?>> sorted(Iterable<Map<String, Object?>> rows) =>
      rows.toList()
        ..sort((a, c) => (a['id'] as String).compareTo(c['id'] as String));

  final entries = [
    for (final e in b.entries)
      if (includePrivate || e.visibility == EntryVisibility.shared) e,
  ]..sort(Entry.compareForFold);

  // PV1: notes, the cost of a maintenance record (CH3) and the amounts of
  // rating tracks are always private, so a file to share carries none of
  // them (TX53).
  final ratingTracks = <String>{
    for (final v in b.versions)
      for (final t in v.tracks)
        if (t.measurement.type == MeasureType.rating) '${v.itemId}|${t.id}',
  };
  Map<String, Object?> entryOut(Entry e) {
    final row = e.toRow();
    if (includePrivate) return row;
    return {
      ...row,
      'note': null,
      'cost': null,
      if (ratingTracks.contains('${e.itemId}|${e.trackId}')) 'amount': null,
    };
  }

  return {
    'categories': includePrivate
        ? sorted(b.categories.map((c) => c.toRow()))
        : [],
    'entries': [for (final e in entries) entryOut(e)],
    'events': sorted(b.events.map((e) => e.toRow())),
    'items': sorted(
      b.items.map(
        (i) => includePrivate ? _itemOut(i) : {..._itemOut(i), 'notes': null},
      ),
    ),
    'overrides': sorted(b.overrides.map((o) => o.toRow())),
    'pauses': sorted(b.pauses.map((p) => p.toRow())),
    'reminders': includePrivate ? sorted(b.reminders.map(_reminderOut)) : [],
    'settings': includePrivate ? sorted(b.settings.map(_settingOut)) : [],
    'tags': includePrivate ? sorted(b.tags.map((t) => t.toRow())) : [],
    'versions': sorted(b.versions.map(_versionOut)),
  };
}

/// A JSON-encodable export of [backup]. Valid with zero items (XP2). Keys are
/// in a stable order and the `integrity` block holds counts and a CRC-32, so a
/// truncated or damaged file is detected (TX51).
///
/// With [includePrivate] false the result is fit to share: private entries
/// are left out, and so are settings, reminders, categories and tags, notes
/// on entries and items, and rating amounts (TX53, PV1).
Map<String, Object?> exportData(
  TendBackup backup, {
  required DateTime exportedAt,
  bool includePrivate = true,
}) {
  final data = _sections(backup, includePrivate);
  final canonical = _canonical(data) as Map<String, Object?>;
  return {
    'app': 'tend',
    'data': canonical,
    'exportedAt': formatInstant(exportedAt),
    'formatVersion': formatVersion,
    'integrity': {
      'counts': {for (final e in data.entries) e.key: e.value.length},
      'crc32': _hex(crc32(jsonEncode(canonical))),
    },
    'presets': backup.presetIds,
  };
}

String _hex(int n) => n.toRadixString(16).padLeft(8, '0');

// ---------------------------------------------------------------------------
// Reading

/// How many rows an import added and skipped, per section, and how many
/// pauses here it ended earlier (XP3, L4).
class ImportReport {
  const ImportReport({
    required this.added,
    required this.skipped,
    this.pausesEnded = 0,
  });
  final Map<String, int> added;
  final Map<String, int> skipped;
  final int pausesEnded;

  int get totalAdded => added.values.fold(0, (a, b) => a + b);
  int get totalSkipped => skipped.values.fold(0, (a, b) => a + b);

  /// Whether the import changed anything at all.
  bool get changedAnything => totalAdded > 0 || pausesEnded > 0;
}

/// What an import produced: the rows to add, the pauses here whose end moves
/// earlier (each already merged), and the report.
class ImportResult {
  const ImportResult(this.toAdd, this.report, {this.endedPauses = const []});
  final TendBackup toAdd;
  final ImportReport report;
  final List<Pause> endedPauses;
}

/// Points the undos and corrections in [kept] at the entries they mean here.
///
/// An entry in the file that was skipped because an entry with its
/// idempotency key is already here (under another id, as when two devices
/// wrote the same notification Done) is the same entry (E8). An undo or
/// correction in the file that names it is retargeted to the one here, so
/// the import is not refused for naming an entry that does not exist. An
/// undo that would retract something already undone here is dropped.
List<Entry> _retarget(List<Entry> kept, List<Entry> inFile, List<Entry> here) {
  final keptIds = {for (final e in kept) e.id};
  final hereIds = {for (final e in here) e.id};
  final idByKey = <String, String>{
    for (final e in here) e.idempotencyKey: e.id,
  };
  for (final e in kept) {
    idByKey.putIfAbsent(e.idempotencyKey, () => e.id);
  }
  final alias = <String, String>{};
  for (final e in inFile) {
    if (keptIds.contains(e.id) || hereIds.contains(e.id)) continue;
    final same = idByKey[e.idempotencyKey];
    if (same != null && same != e.id) alias[e.id] = same;
  }
  if (alias.isEmpty) return kept;

  final undone = {
    for (final e in here)
      if (e.op == EntryOp.void_ && e.voids != null) e.voids!,
  };
  final out = <Entry>[];
  for (final e in kept) {
    final voids = alias[e.voids] ?? e.voids;
    final supersedes = alias[e.supersedes] ?? e.supersedes;
    if (voids == e.voids && supersedes == e.supersedes) {
      out.add(e);
      if (e.op == EntryOp.void_ && voids != null) undone.add(voids);
      continue;
    }
    if (e.op == EntryOp.void_ && voids != null && !undone.add(voids)) {
      continue; // already undone here
    }
    out.add(
      Entry.fromRow({...e.toRow(), 'voids': voids, 'supersedes': supersedes}),
    );
  }
  return out;
}

/// The rows of an export's `data` block (each section a list of rows, as
/// [exportData] writes them) read back into a [TendBackup]. Missing sections
/// are empty. Throws a [FormatException] naming the row that cannot be read.
/// Checks nothing else: [importData] adds the integrity, ownership and
/// validity checks. The reference vectors (TX61) use it for their inputs.
TendBackup readExportData(Map<String, Object?> data) {
  List<T> read<T>(String key, T Function(Map<String, Object?>) decode) {
    final rows = data[key];
    if (rows == null) return const [];
    if (rows is! List) throw FormatException('"$key" is not a list.');
    final out = <T>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row is! Map<String, Object?>) {
        throw FormatException('Row $i of "$key" is not an object.');
      }
      try {
        out.add(decode(row));
      } on FormatException catch (e) {
        throw FormatException('Row $i of "$key": ${e.message}');
      } on TypeError {
        throw FormatException('Row $i of "$key" has a wrong field type.');
      }
    }
    return out;
  }

  return TendBackup(
    categories: read('categories', Category.fromRow),
    tags: read('tags', Tag.fromRow),
    items: read('items', _itemIn),
    versions: read('versions', _versionIn),
    events: read('events', ItemEvent.fromRow),
    entries: read('entries', Entry.fromRow),
    pauses: read('pauses', Pause.fromRow),
    overrides: read('overrides', OccurrenceOverride.fromRow),
    reminders: read('reminders', _reminderIn),
    settings: read('settings', _settingIn),
  );
}

/// Reads an export (a decoded JSON value). Throws a [FormatException] with a
/// message fit to show the person when the file cannot be used.
///
/// Every version in the file is checked with `validateVersion`; one that
/// is not valid refuses the whole file.
///
/// Import is idempotent (XP3): a row whose `id` already exists in [existing]
/// is skipped, and so is an entry whose idempotency key does. Importing the
/// same file twice adds nothing the second time. The one exception is a
/// pause: if the file has an earlier end for a pause already here, that end
/// is taken, since the earliest end wins (L4). A file row for the same pause
/// id on a different item or start is not the same pause and is ignored.
///
/// With [owner], every row becomes theirs: a file made before signing in, or
/// under another account, still names who made it, and the server takes only
/// a person's own rows (TX49).
ImportResult importData(
  Object? json, {
  TendBackup existing = const TendBackup(),
  String? owner,
}) {
  final data = _checkIntegrity(_checkHeader(json));
  final read = readExportData(data);
  final file = owner == null ? read : read.ownedBy(owner);
  _checkOwnership(file, existing);
  _checkVersions(file);
  return _merge(file, existing);
}

/// [json] as a Tend export of the current format, or a [FormatException]
/// saying why it is not one.
Map<String, Object?> _checkHeader(Object? json) {
  if (json is! Map<String, Object?> || json['app'] != 'tend') {
    throw const FormatException('This is not a Tend export file.');
  }
  final version = json['formatVersion'];
  if (version == null && json.containsKey('version')) {
    throw const FormatException(
      'This file is from an earlier version of Tend and cannot be imported.',
    );
  }
  if (version is! int) {
    throw const FormatException('This export has no format version.');
  }
  if (version > formatVersion) {
    throw FormatException(
      'This file was made by a newer Tend (format $version). '
      'Update the app to import it.',
    );
  }
  if (version < formatVersion) {
    throw FormatException('Export format $version is no longer supported.');
  }
  return json;
}

/// The export's `data` block, once its checksum and row counts match the
/// `integrity` block; a [FormatException] when the file is incomplete,
/// truncated or damaged.
Map<String, Object?> _checkIntegrity(Map<String, Object?> json) {
  final data = json['data'];
  final integrity = json['integrity'];
  if (data is! Map<String, Object?> || integrity is! Map<String, Object?>) {
    throw const FormatException('The file is incomplete.');
  }
  final canonical = _canonical(data) as Map<String, Object?>;
  final crc = integrity['crc32'];
  // Files and saves written before whole numbers were normalised carry a
  // CRC over `1.0`; the Dart VM still reproduces those bytes, so accept it.
  if (_hex(crc32(jsonEncode(canonical))) != crc &&
      _hex(crc32(jsonEncode(_sortedKeysOnly(data)))) != crc) {
    throw const FormatException(
      'The file looks truncated or damaged, so nothing was imported.',
    );
  }
  final counts = integrity['counts'];
  if (counts is Map<String, Object?>) {
    for (final e in data.entries) {
      final n = e.value is List ? (e.value as List).length : -1;
      if (counts[e.key] != n) {
        throw FormatException(
          'The file looks truncated: ${e.key} has $n rows, expected '
          '${counts[e.key]}.',
        );
      }
    }
  }
  return data;
}

/// Every row must belong to an item we will have: one already [existing]
/// or one in the [file].
void _checkOwnership(TendBackup file, TendBackup existing) {
  final itemIds = {
    for (final i in existing.items) i.id,
    for (final i in file.items) i.id,
  };
  void owned(String section, Iterable<String?> ids) {
    for (final id in ids) {
      if (id != null && !itemIds.contains(id)) {
        throw FormatException('A row in "$section" refers to an unknown item.');
      }
    }
  }

  owned('versions', file.versions.map((v) => v.itemId));
  owned('events', file.events.map((e) => e.itemId));
  owned('entries', file.entries.map((e) => e.itemId));
  owned('overrides', file.overrides.map((o) => o.itemId));
  owned('reminders', file.reminders.map((r) => r.itemId));
  owned('pauses', file.pauses.map((p) => p.itemId));
}

/// Every definition must be valid (6, 4.6): a hand-edited or damaged file
/// could otherwise bring in a schedule the app cannot evaluate.
void _checkVersions(TendBackup file) {
  for (var i = 0; i < file.versions.length; i++) {
    final issues = validateVersion(file.versions[i]);
    if (issues.isNotEmpty) {
      throw FormatException(
        'Row $i of "versions" is not a valid schedule: ${issues.first.message}.',
      );
    }
  }
}

/// The rows of a checked [file] that are new to [existing] (XP3), the
/// pauses here it ends earlier (L4), and the report of both.
ImportResult _merge(TendBackup file, TendBackup existing) {
  final tally = _Tally();

  final freshEntries = tally.fresh(
    'entries',
    file.entries,
    {for (final e in existing.entries) e.id},
    (e) => e.id,
    haveKeys: {for (final e in existing.entries) e.idempotencyKey},
    keyOf: (e) => e.idempotencyKey,
  );
  final entries = _retarget(freshEntries, file.entries, existing.entries);
  tally.record('entries', inFile: file.entries.length, kept: entries.length);

  final toAdd = TendBackup(
    categories: tally.fresh('categories', file.categories, {
      for (final c in existing.categories) c.id,
    }, (c) => c.id),
    tags: tally.fresh('tags', file.tags, {
      for (final t in existing.tags) t.id,
    }, (t) => t.id),
    items: tally.fresh('items', file.items, {
      for (final i in existing.items) i.id,
    }, (i) => i.id),
    versions: tally.fresh('versions', file.versions, {
      for (final v in existing.versions) v.id,
    }, (v) => v.id),
    events: tally.fresh('events', file.events, {
      for (final e in existing.events) e.id,
    }, (e) => e.id),
    entries: entries,
    pauses: tally.fresh('pauses', file.pauses, {
      for (final p in existing.pauses) p.id,
    }, (p) => p.id),
    overrides: tally.fresh('overrides', file.overrides, {
      for (final o in existing.overrides) o.id,
    }, (o) => o.id),
    reminders: tally.fresh('reminders', file.reminders, {
      for (final r in existing.reminders) r.id,
    }, (r) => r.id),
    settings: tally.fresh('settings', file.settings, {
      for (final s in existing.settings) s.id,
    }, (s) => s.id),
  );
  final ended = _endedPauses(file.pauses, existing.pauses);

  return ImportResult(
    // U6: versions from older files get their behaviour written in.
    toAdd.withFrozenBehaviour(
      structures: {for (final i in existing.items) i.id: i.structure},
    ),
    ImportReport(
      added: tally.added,
      skipped: tally.skipped,
      pausesEnded: ended.length,
    ),
    endedPauses: ended,
  );
}

/// How many rows of each section an import adds and skips (XP3).
class _Tally {
  final added = <String, int>{};
  final skipped = <String, int>{};

  /// Records that [kept] of the [inFile] rows of [section] are added.
  void record(String section, {required int inFile, required int kept}) {
    added[section] = kept;
    skipped[section] = inFile - kept;
  }

  /// The [rows] of [section] whose id is not in [have] (nor whose key is in
  /// [haveKeys], when [keyOf] gives one), keeping the first of any repeat in
  /// the file. Records the counts for [section].
  List<T> fresh<T>(
    String section,
    List<T> rows,
    Set<String> have,
    String Function(T) idOf, {
    Set<String>? haveKeys,
    String Function(T)? keyOf,
  }) {
    final seen = {...have};
    final seenKeys = {...?haveKeys};
    final out = <T>[];
    for (final row in rows) {
      final id = idOf(row);
      final key = keyOf?.call(row);
      if (seen.contains(id) || (key != null && seenKeys.contains(key))) {
        continue;
      }
      seen.add(id);
      if (key != null) seenKeys.add(key);
      out.add(row);
    }
    record(section, inFile: rows.length, kept: out.length);
    return out;
  }
}

/// Pauses already here that take the file's end because it is earlier
/// (L4), each merged. A file row for the same id on a different item or
/// start is not the same pause.
List<Pause> _endedPauses(List<Pause> inFile, List<Pause> here) {
  final ended = <String, Pause>{};
  final byId = {for (final p in here) p.id: p};
  for (final p in inFile) {
    final was = ended[p.id] ?? byId[p.id];
    if (was == null || p.to == null) continue;
    if (was.itemId != p.itemId || was.from != p.from) continue;
    final merged = was.close(p.to!);
    if (merged.to != was.to) ended[p.id] = merged;
  }
  return ended.values.toList();
}
