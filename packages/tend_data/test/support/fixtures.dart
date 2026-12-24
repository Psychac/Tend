// Shared builders and setup for tend_data tests: rows, backups, a store over
// in-memory SQLite, and the bare schema.
import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import '../sqlite_database.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

/// An export as it reads back from its file.
Object? jsonDecodeExport(Map<String, Object?> j) => jsonDecode(jsonEncode(j));
final t0 = DateTime.utc(2026, 11, 17, 9);

int _n = 0;
String nid() => 'id${++_n}';

Item item(
  String id, {
  ItemMode mode = ItemMode.justMe,
  String createdBy = 'u1',
  List<String> tags = const [],
  String? categoryId,
}) => Item(
  id: id,
  name: 'Item $id',
  timezone: 'Asia/Kolkata',
  mode: mode,
  createdBy: createdBy,
  createdAt: t0,
  tags: tags,
  categoryId: categoryId,
  presetId: 'water',
);

ItemVersion version(
  String itemId, {
  String? id,
  String from = '2026-11-01',
  Schedule? schedule,
  List<Track>? tracks,
}) => ItemVersion(
  id: id ?? 'v-$itemId',
  itemId: itemId,
  effectiveFrom: d(from),
  tracks: tracks ?? [Track.check()],
  schedule: schedule ?? Schedule(Every(1, EveryUnit.day, d('2026-11-01'))),
  extra: const {'k': 1},
  createdAt: t0,
  createdBy: 'u1',
);

Entry entry(
  String id,
  String itemId, {
  String? key,
  EntryOp op = EntryOp.add,
  num? amount = 1,
  String? voids,
  String? supersedes,
  int sec = 0,
  String device = 'd1',
}) => Entry(
  id: id,
  userId: 'u1',
  deviceId: device,
  itemId: itemId,
  op: op,
  amount: op == EntryOp.add ? amount : null,
  occurredOn: d('2026-11-16'),
  occurredAt: t0,
  recordedAt: t0.add(Duration(seconds: sec)),
  tz: 'UTC',
  idempotencyKey: key ?? 'key-$id',
  voids: voids,
  supersedes: supersedes,
  note: 'n',
);

TendBackup base({
  List<Entry>? entries,
  List<Item>? items,
  List<ItemVersion>? versions,
}) => TendBackup(
  items: items ?? [item('i1')],
  versions: versions ?? [version('i1')],
  entries: entries ?? [entry('e1', 'i1')],
);

TendBackup with_(
  TendBackup b, {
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
  categories: categories ?? b.categories,
  tags: tags ?? b.tags,
  items: items ?? b.items,
  versions: versions ?? b.versions,
  events: events ?? b.events,
  entries: entries ?? b.entries,
  pauses: pauses ?? b.pauses,
  overrides: overrides ?? b.overrides,
  reminders: reminders ?? b.reminders,
  settings: settings ?? b.settings,
);

Future<(SqliteTestDatabase, TendDataStore)> open({
  DateTime Function()? clock,
}) async {
  final db = SqliteTestDatabase();
  final store = TendDataStore(db, newId: nid, clock: clock ?? () => t0);
  await store.open();
  return (db, store);
}

Future<StorageViolation> refused(Future<void> Function() f) async {
  try {
    await f();
  } on StorageViolation catch (e) {
    return e;
  }
  fail('expected a StorageViolation');
}

Future<int> count(SqliteTestDatabase db, String table) async =>
    (await db.getAll('SELECT COUNT(*) AS n FROM $table')).single['n'] as int;

/// The declared schema's table [name].
Table table(String name) => tendSchema.tables.firstWhere((t) => t.name == name);

/// A bare in-memory database with the schema created.
Database openDb() {
  final db = sqlite3.openInMemory();
  for (final sql in createStatements(tendSchema)) {
    db.execute(sql);
  }
  return db;
}

ItemEvent archived({String itemId = 'i1'}) => ItemEvent(
  id: 'ev1',
  itemId: itemId,
  kind: ItemEventKind.archive,
  onDate: d('2026-11-10'),
  recordedAt: t0,
  userId: 'u1',
);

/// An override of 18 Nov: excluded, or with [move], moved to 19 Nov.
OccurrenceOverride overrideOf({String itemId = 'i1', bool move = false}) =>
    OccurrenceOverride(
      id: 'o1',
      itemId: itemId,
      originalPeriodStart: d('2026-11-18'),
      action: move ? OverrideAction.move : OverrideAction.exclude,
      newDate: move ? d('2026-11-19') : null,
      createdAt: t0,
      createdBy: 'u1',
    );

Pause pause({
  String id = 'p1',
  String? itemId = 'i1',
  String from = '2026-12-01',
  LocalDate? to,
}) => Pause(
  id: id,
  itemId: itemId,
  from: d(from),
  to: to,
  createdAt: t0,
  createdBy: 'u1',
);
