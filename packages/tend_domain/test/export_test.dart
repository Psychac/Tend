import 'dart:convert';

import 'package:tend_domain/src/crc32.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String iso) => LocalDate.parse(iso);
final t0 = DateTime.utc(2026, 11, 1, 8);
final exportedAt = DateTime.utc(2026, 11, 20, 12);

Item item(
  String id, {
  String? presetId,
  List<String> tags = const [],
  String? categoryId,
}) => Item(
  id: id,
  name: 'Item $id',
  notes: 'note',
  categoryId: categoryId,
  tags: tags,
  timezone: 'Asia/Kolkata',
  createdBy: 'u1',
  createdAt: t0,
  presetId: presetId,
  versions: [
    ItemVersion(
      id: 'v-$id',
      itemId: id,
      effectiveFrom: d('2026-11-01'),
      tracks: [
        const Track(
          id: 'main',
          measurement: Measurement(
            MeasureType.quantity,
            unit: 'glasses',
            step: 1,
          ),
          target: Target(Comparator.atLeast, 8, dayOverrides: {6: 10}),
          minimumTarget: Target(Comparator.atLeast, 2),
        ),
      ],
      schedule: Schedule(
        Every(1, EveryUnit.day, d('2026-11-01')),
        slots: const ['morning', '20:30'],
        excludedDates: [d('2026-12-25')],
      ),
      policy: const Policy(
        graceDays: 1,
        onMiss: OnMiss.overdue,
        trackStreak: true,
      ),
      extra: const {'k': 'v'},
      createdAt: t0,
      createdBy: 'u1',
    ),
  ],
  events: [
    ItemEvent(
      id: 'ev-$id',
      itemId: id,
      kind: ItemEventKind.archive,
      onDate: d('2026-11-10'),
      recordedAt: t0,
      userId: 'u1',
    ),
  ],
);

Entry entry(
  String id,
  String itemId, {
  EntryVisibility vis = EntryVisibility.private,
  String key = '',
  EntryOp op = EntryOp.add,
  int sec = 0,
}) => Entry(
  id: id,
  userId: 'u1',
  deviceId: 'd1',
  itemId: itemId,
  trackId: 'main',
  op: op,
  amount: op == EntryOp.add ? 1.5 : null,
  slot: 'morning',
  forPeriod: d('2026-11-16'),
  level: EntryLevel.full,
  visibility: vis,
  occurredOn: d('2026-11-16'),
  occurredAt: t0,
  recordedAt: t0.add(Duration(seconds: sec)),
  tz: 'Asia/Kolkata',
  source: EntrySource.increment,
  idempotencyKey: key.isEmpty ? 'key-$id' : key,
  note: 'felt good',
);

TendBackup sample() => TendBackup.of(
  items: [
    item('i2', presetId: 'water', tags: ['t1'], categoryId: 'c1'),
    item('i1', presetId: 'read'),
  ],
  categories: const [
    Category(
      id: 'c1',
      name: 'Home',
      color: '#fff',
      sortOrder: 2,
      createdBy: 'u1',
    ),
  ],
  tags: const [Tag(id: 't1', name: 'daily', createdBy: 'u1')],
  entries: [
    entry('e2', 'i1', sec: 2),
    entry('e1', 'i1', vis: EntryVisibility.shared, sec: 1),
    // CH3: a maintenance record, so the round trip covers its details.
    Entry.fromRow({
      ...entry('e3', 'i2', op: EntryOp.complete, sec: 3).toRow(),
      'performed_by': 'the plumber',
      'duration_seconds': 5400,
      'cost': 1200.5,
    }),
  ],
  pauses: [
    Pause(id: 'p1', from: d('2026-12-01'), createdAt: t0, createdBy: 'u1'),
  ],
  overrides: [
    OccurrenceOverride(
      id: 'o1',
      itemId: 'i1',
      originalPeriodStart: d('2026-11-18'),
      action: OverrideAction.move,
      newDate: d('2026-11-19'),
      createdAt: t0,
      createdBy: 'u1',
    ),
  ],
  reminders: [
    Reminder(
      id: 'r1',
      itemId: 'i1',
      rule: const AtSlot('morning'),
      repeat: const ReminderRepeat(everyMinutes: 10, times: 2),
      onlyIfUnmet: false,
      snooze: const ReminderSnooze(minutes: 15),
      updatedAt: t0,
    ),
  ],
  settings: SettingRow.of(
    'u1',
    UserSettings(dayStartHour: 4, homeTimezone: 'Asia/Kolkata'),
    t0,
  ),
);

/// Through real JSON text, as a file would be.
Object? viaText(Map<String, Object?> json) => jsonDecode(jsonEncode(json));

Map<String, Object?> exported({TendBackup? b, bool includePrivate = true}) =>
    exportData(
      b ?? sample(),
      exportedAt: exportedAt,
      includePrivate: includePrivate,
    );

void main() {
  group('format (XP1, XP2, TX50, TX51)', () {
    test('XP2 the file names the app and carries a format version', () {
      final j = exported();
      expect(j['app'], 'tend');
      expect(j['formatVersion'], formatVersion);
      expect(j['exportedAt'], '2026-11-20T12:00:00.000Z');
    });

    test('XP2 an export with zero items is valid and imports as nothing', () {
      final j = exportData(const TendBackup(), exportedAt: exportedAt);
      final r = importData(viaText(j));
      expect(r.report.totalAdded, 0);
      expect(r.toAdd.isEmpty, isTrue);
      expect(
        ((j['integrity'] as Map<String, dynamic>)['counts']
                as Map<String, dynamic>)
            .values,
        everyElement(0),
      );
    });

    test('XP1 it lists the presets used, sorted and unique', () {
      expect(exported()['presets'], ['read', 'water']);
    });

    test('XP1 sources only: no derived values or caches are in the file', () {
      // Every key in the file, at any depth.
      final keys = <String>{};
      void walk(Object? v) {
        if (v is Map) {
          for (final e in v.entries) {
            keys.add('${e.key}');
            walk(e.value);
          }
        } else if (v is List) {
          v.forEach(walk);
        }
      }

      walk(jsonDecode(jsonEncode(exported())));
      for (final word in [
        'streak',
        'period_cache',
        'watermark',
        'progress',
        'ratio',
      ]) {
        // A whole word of a key, so "duration_seconds" is no match for ratio.
        final asWord = RegExp('(^|_)$word(_|\$)', caseSensitive: false);
        expect(keys.where(asWord.hasMatch), isEmpty, reason: word);
      }
    });

    test('TX51 two exports of the same data are byte-identical', () {
      expect(jsonEncode(exported()), jsonEncode(exported()));
    });

    test('TX51 the order the caller supplies rows in does not matter', () {
      final b = sample();
      final shuffled = TendBackup(
        categories: b.categories,
        tags: b.tags,
        items: b.items.reversed.toList(),
        versions: b.versions.reversed.toList(),
        events: b.events.reversed.toList(),
        entries: b.entries.reversed.toList(),
        pauses: b.pauses,
        overrides: b.overrides,
        reminders: b.reminders,
        settings: b.settings.reversed.toList(),
      );
      expect(jsonEncode(exported(b: shuffled)), jsonEncode(exported(b: b)));
    });

    test('TX51 keys are written in sorted order', () {
      final keys = exported().keys.toList();
      expect(keys, [...keys]..sort());
      final data = (exported()['data'] as Map<String, dynamic>).keys.toList();
      expect(data, [...data]..sort());
    });

    test('TX51 the integrity block holds counts and a hash', () {
      final integrity = exported()['integrity'] as Map<String, Object?>;
      final counts = integrity['counts'] as Map<String, Object?>;
      expect(counts['items'], 2);
      expect(counts['entries'], 3);
      expect(counts['versions'], 2);
      expect(counts['reminders'], 1);
      expect(integrity['crc32'], matches(RegExp(r'^[0-9a-f]{8}$')));
    });

    test('JSON columns are real JSON in the file, not strings', () {
      final versions =
          ((exported()['data'] as Map<String, dynamic>)['versions']
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(versions.first['schedule'], isA<Map<String, dynamic>>());
      expect(versions.first['tracks'], isA<List<dynamic>>());
      final reminders =
          ((exported()['data'] as Map<String, dynamic>)['reminders']
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(reminders.single['rule'], isA<Map<String, dynamic>>());
      expect(reminders.single['only_if_unmet'], false);
    });

    test('entries are written in fold order (E1)', () {
      final entries =
          ((exported()['data'] as Map<String, dynamic>)['entries']
                  as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(entries.map((e) => e['id']), ['e1', 'e2', 'e3']);
    });
  });

  group('round trip (XP1, XP3)', () {
    test('a full backup comes back identical', () {
      final b = sample();
      final r = importData(viaText(exported(b: b)));
      expect(
        jsonEncode(exportData(r.toAdd, exportedAt: exportedAt)),
        jsonEncode(exported(b: b)),
      );
    });

    group('whole numbers read the same on the phone and the web (XP3)', () {
      // JavaScript decodes `1.0` as 1 and writes it back as `1`.
      Object? asJavaScriptReadsIt(Object? v) {
        if (v is Map) {
          return <String, Object?>{
            for (final e in v.entries)
              e.key as String: asJavaScriptReadsIt(e.value),
          };
        }
        if (v is List) return [for (final e in v) asJavaScriptReadsIt(e)];
        if (v is double && v == v.truncateToDouble()) return v.toInt();
        return v;
      }

      TendBackup withWholeAmount() {
        final b = sample();
        return TendBackup(
          categories: b.categories,
          tags: b.tags,
          items: b.items,
          versions: b.versions,
          events: b.events,
          entries: [
            for (final e in b.entries)
              e.amount == null
                  ? e
                  : Entry.fromRow({...e.toRow(), 'amount': 2.0}),
          ],
          pauses: b.pauses,
          overrides: b.overrides,
          reminders: b.reminders,
          settings: b.settings,
        );
      }

      test('a whole amount is written without a decimal point', () {
        final text = jsonEncode(exported(b: withWholeAmount()));
        expect(text, contains('"amount":2'));
        expect(text, isNot(contains('"amount":2.0')));
      });

      test('a file read the way JavaScript reads it passes its check', () {
        final file = asJavaScriptReadsIt(
          viaText(exported(b: withWholeAmount())),
        );
        final r = importData(file);
        expect(r.toAdd.entries.where((e) => e.amount == 2), isNotEmpty);
      });

      test('an older file whose check was made over 1.0 still imports', () {
        final j =
            viaText(exported(b: withWholeAmount())) as Map<String, Object?>;
        final data = j['data'] as Map<String, Object?>;
        for (final e
            in (data['entries'] as List<dynamic>)
                .cast<Map<String, Object?>>()) {
          if (e['amount'] != null) {
            e['amount'] = (e['amount'] as num).toDouble();
          }
        }
        // The old check: keys sorted, numbers left as they were.
        Object? sorted(Object? v) {
          if (v is Map) {
            final keys = v.keys.cast<String>().toList()..sort();
            return {for (final k in keys) k: sorted(v[k])};
          }
          if (v is List) return [for (final e in v) sorted(e)];
          return v;
        }

        final oldCrc = crc32(jsonEncode(sorted(data)))
            .toRadixString(16)
            .padLeft(8, '0');
        (j['integrity'] as Map<String, Object?>)['crc32'] = oldCrc;
        expect(importData(j).toAdd.entries, hasLength(3));
      });
    });

    test(
      'U6 a version saved before behaviour was stored gets it on import',
      () {
        final old = ItemVersion(
          id: 'v-old',
          itemId: 'i1',
          effectiveFrom: d('2026-11-01'),
          tracks: [Track.check()],
          schedule: const Schedule(MonthDays({MonthDays.lastDay})),
          createdAt: t0,
          createdBy: 'u1',
        );
        final b = TendBackup(
          items: sample().items.where((i) => i.id == 'i1').toList(),
          versions: [old],
        );
        final v = importData(viaText(exported(b: b))).toAdd.versions.single;
        // The last day of each month recurs monthly: it waits until done (D1).
        expect(v.policy.onMiss, OnMiss.overdue);
        expect(v.policy.trackStreak, isFalse);
      },
    );

    test('items come back with their versions, events and tags', () {
      final r = importData(viaText(exported()));
      final items = {for (final i in r.toAdd.assembledItems) i.id: i};
      final i2 = items['i2']!;
      expect(i2.tags, ['t1']);
      expect(i2.categoryId, 'c1');
      expect(i2.presetId, 'water');
      expect(i2.versions.single.schedule.slots, ['morning', '20:30']);
      expect(i2.versions.single.tracks.single.target!.dayOverrides, {6: 10});
      expect(i2.versions.single.tracks.single.minimumTarget!.value, 2);
      expect(i2.versions.single.policy.onMiss, OnMiss.overdue);
      expect(i2.versions.single.extra, {'k': 'v'});
      expect(i2.events.single.kind, ItemEventKind.archive);
    });

    test('entries keep every field, including ids and keys (E11)', () {
      final r = importData(viaText(exported()));
      final e = r.toAdd.entries.firstWhere((e) => e.id == 'e1');
      expect(
        e.toRow(),
        entry('e1', 'i1', vis: EntryVisibility.shared, sec: 1).toRow(),
      );
    });

    test('reminders keep their rule, repeat, snooze and onlyIfUnmet', () {
      final r = importData(viaText(exported())).toAdd.reminders.single;
      expect(r.rule, const AtSlot('morning'));
      expect(r.repeat, const ReminderRepeat(everyMinutes: 10, times: 2));
      expect(r.snooze, const ReminderSnooze(minutes: 15));
      expect(r.onlyIfUnmet, isFalse);
    });

    test('settings come back and rebuild the user settings', () {
      final r = importData(viaText(exported()));
      final s = SettingRow.toSettings('u1', r.toAdd.settings);
      expect(s.dayStartHour, 4);
      expect(s.homeTimezone, 'Asia/Kolkata');
    });

    test('pauses, overrides, categories and tags come back', () {
      final r = importData(viaText(exported())).toAdd;
      expect(r.pauses.single.to, isNull);
      expect(r.overrides.single.newDate, d('2026-11-19'));
      expect(r.categories.single.name, 'Home');
      expect(r.tags.single.name, 'daily');
    });

    test('the restored data evaluates the same as the original', () {
      final b = sample();
      final r = importData(viaText(exported(b: b))).toAdd;
      PeriodState stateOf(Item it, List<Entry> es) => evaluateItem(
        item: it,
        entries: es,
        today: d('2026-11-20'),
        from: d('2026-11-16'),
        to: d('2026-11-16'),
      ).single.result.state;
      final original = b.assembledItems.firstWhere((i) => i.id == 'i1');
      final restored = r.assembledItems.firstWhere((i) => i.id == 'i1');
      expect(stateOf(restored, r.entries), stateOf(original, b.entries));
    });
  });

  group('idempotent import (XP3, TX52)', () {
    test('importing into an empty app adds everything', () {
      final r = importData(viaText(exported()));
      expect(r.report.added['items'], 2);
      expect(r.report.added['entries'], 3);
      expect(r.report.totalSkipped, 0);
    });

    test('XP3 importing the same file twice adds nothing the second time', () {
      final first = importData(viaText(exported()));
      final second = importData(viaText(exported()), existing: first.toAdd);
      expect(second.report.totalAdded, 0);
      expect(second.report.skipped['entries'], 3);
      expect(second.report.skipped['items'], 2);
      expect(second.toAdd.isEmpty, isTrue);
    });

    test('XP3 an entry with an existing idempotency key is skipped', () {
      final existing = TendBackup.of(
        items: [item('i1')],
        entries: [entry('other-id', 'i1', key: 'key-e2')],
      );
      final r = importData(viaText(exported()), existing: existing);
      expect(r.toAdd.entries.map((e) => e.id), isNot(contains('e2')));
      expect(r.report.skipped['entries'], 1);
    });

    test('XP3 an entry with an existing id is skipped', () {
      final existing = TendBackup.of(
        items: [item('i1')],
        entries: [entry('e1', 'i1', key: 'different')],
      );
      final r = importData(viaText(exported()), existing: existing);
      expect(r.toAdd.entries.map((e) => e.id), isNot(contains('e1')));
    });

    test('XP3 a partly overlapping import adds only the new rows', () {
      final first = importData(
        viaText(
          exported(
            b: TendBackup.of(items: [item('i1')], entries: [entry('e1', 'i1')]),
          ),
        ),
      );
      final r = importData(viaText(exported()), existing: first.toAdd);
      expect(r.report.added['items'], 1);
      expect(r.report.skipped['items'], 1);
      expect(r.report.added['entries'], 2);
    });

    test('XP3 duplicate rows inside one file are added once', () {
      final b = TendBackup(
        items: [item('i1')],
        entries: [entry('e1', 'i1'), entry('e1', 'i1')],
      );
      final r = importData(viaText(exported(b: b)));
      expect(r.report.added['entries'], 1);
      expect(r.report.skipped['entries'], 1);
    });

    group('pause ends (L4)', () {
      Pause p({LocalDate? to, String? itemId, LocalDate? from}) => Pause(
        id: 'p1',
        itemId: itemId,
        from: from ?? d('2026-12-01'),
        to: to,
        createdAt: t0,
        createdBy: 'u1',
      );
      ImportResult run(Pause here, Pause inFile) => importData(
        viaText(exported(b: TendBackup.of(pauses: [inFile]))),
        existing: TendBackup.of(pauses: [here]),
      );

      test('L4 a file with an earlier end ends a pause here sooner', () {
        final r = run(p(to: d('2026-12-10')), p(to: d('2026-12-04')));
        expect(r.endedPauses.single.to, d('2026-12-04'));
        expect(r.report.pausesEnded, 1);
        expect(r.report.changedAnything, isTrue);
        expect(r.toAdd.pauses, isEmpty);
      });

      test('L4 a file end closes an open pause here', () {
        final r = run(p(), p(to: d('2026-12-04')));
        expect(r.endedPauses.single.to, d('2026-12-04'));
      });

      test('L4 a later or missing end in the file changes nothing', () {
        expect(
          run(p(to: d('2026-12-04')), p(to: d('2026-12-10'))).endedPauses,
          isEmpty,
        );
        final open = run(p(to: d('2026-12-04')), p());
        expect(open.endedPauses, isEmpty);
        expect(open.report.changedAnything, isFalse);
      });

      test(
        'L4 importing the earlier end twice changes nothing the second time',
        () {
          final first = run(p(to: d('2026-12-10')), p(to: d('2026-12-04')));
          final again = run(first.endedPauses.single, p(to: d('2026-12-04')));
          expect(again.endedPauses, isEmpty);
        },
      );

      test('L4 a same-id pause on another start is not the same pause', () {
        final r = run(
          p(to: d('2026-12-10')),
          p(from: d('2026-11-20'), to: d('2026-11-25')),
        );
        expect(r.endedPauses, isEmpty);
      });
    });

    test('TX52 the report counts added and skipped per section', () {
      final first = importData(viaText(exported()));
      final r = importData(viaText(exported()), existing: first.toAdd);
      expect(
        r.report.skipped.keys,
        containsAll(['items', 'versions', 'entries', 'reminders']),
      );
    });
  });

  group('refusing bad files (XP4, TX51, TX52)', () {
    FormatException fails(Object? json, {TendBackup? existing}) {
      try {
        importData(json, existing: existing ?? const TendBackup());
      } on FormatException catch (e) {
        return e;
      }
      fail('expected a FormatException');
    }

    test('something that is not a Tend export is refused', () {
      expect(fails('hello').message, contains('not a Tend export'));
      expect(fails({'app': 'other'}).message, contains('not a Tend export'));
      expect(fails(null).message, contains('not a Tend export'));
    });

    test(
      'XP4 a file from the earlier model is refused with a clear message',
      () {
        final e = fails({
          'app': 'tend',
          'version': 1,
          'items': <Object?>[],
          'facts': <Object?>[],
        });
        expect(e.message, contains('earlier version'));
      },
    );

    test('TX52 a newer format is refused and says to update', () {
      final j = exported()..['formatVersion'] = formatVersion + 1;
      expect(fails(viaText(j)).message, contains('Update the app'));
    });

    test('TX52 an older format with no converter is refused', () {
      final j = exported()..['formatVersion'] = 0;
      expect(fails(viaText(j)).message, contains('no longer supported'));
    });

    test('a missing or non-numeric format version is refused', () {
      final j = exported()..remove('formatVersion');
      expect(fails(viaText(j)).message, contains('format version'));
    });

    test('TX51 a truncated file is detected, nothing imported', () {
      final j = viaText(exported()) as Map<String, Object?>;
      ((j['data'] as Map<String, dynamic>)['entries'] as List<dynamic>)
          .removeLast();
      expect(fails(j).message, contains('truncated or damaged'));
    });

    test('TX51 a changed value is detected by the hash', () {
      final j = viaText(exported()) as Map<String, Object?>;
      (((j['data'] as Map<String, dynamic>)['items'] as List<dynamic>).first
              as Map<String, dynamic>)['name'] =
          'Tampered';
      expect(fails(j).message, contains('truncated or damaged'));
    });

    test('TX51 a file with its data cut off is refused', () {
      final j = viaText(exported()) as Map<String, Object?>;
      j.remove('integrity');
      expect(fails(j).message, contains('incomplete'));
    });

    test('a row that refers to an unknown item is refused', () {
      final b = TendBackup(entries: [entry('e1', 'ghost')]);
      expect(fails(viaText(exported(b: b))).message, contains('unknown item'));
    });

    group('an undo for an entry that is here under another id (G7, E8)', () {
      Entry undoOf(String id, String target) => Entry.fromRow({
        ...entry(
          id,
          'i1',
          vis: EntryVisibility.shared,
          op: EntryOp.void_,
        ).toRow(),
        'voids': target,
        'amount': null,
      });
      final here = TendBackup.of(
        items: [item('i1')],
        entries: [entry('a', 'i1', key: 'done-k')],
      );

      test('is pointed at the entry here', () {
        final file = TendBackup(
          entries: [
            entry('b', 'i1', key: 'done-k'),
            undoOf('u', 'b'),
          ],
        );
        final r = importData(viaText(exported(b: file)), existing: here);
        expect(r.toAdd.entries.map((e) => e.id), ['u']);
        expect(r.toAdd.entries.single.voids, 'a');
        expect(r.report.added['entries'], 1);
      });

      test('is dropped when that entry is already undone here', () {
        final undone = TendBackup.of(
          items: [item('i1')],
          entries: [
            entry('a', 'i1', key: 'done-k'),
            undoOf('x', 'a'),
          ],
        );
        final file = TendBackup(
          entries: [
            entry('b', 'i1', key: 'done-k'),
            undoOf('u', 'b'),
          ],
        );
        final r = importData(viaText(exported(b: file)), existing: undone);
        expect(r.toAdd.entries, isEmpty);
        expect(r.report.added['entries'], 0);
      });
    });

    test('G6 a version that is not valid refuses the file', () {
      final bad = ItemVersion(
        id: 'v-bad',
        itemId: 'i1',
        effectiveFrom: d('2026-11-01'),
        tracks: [Track.check()],
        schedule: const Schedule(Weekdays({})),
        createdAt: t0,
        createdBy: 'u1',
      );
      final b = TendBackup(
        items: sample().items.where((i) => i.id == 'i1').toList(),
        versions: [bad],
      );
      expect(
        fails(viaText(exported(b: b))).message,
        contains('not a valid schedule'),
      );
    });

    test('a row that refers to an item already in the app is accepted', () {
      final b = TendBackup(entries: [entry('e1', 'i1')]);
      final r = importData(
        viaText(exported(b: b)),
        existing: TendBackup.of(items: [item('i1')]),
      );
      expect(r.report.added['entries'], 1);
    });

    test('a bad row names its section and position', () {
      final j = viaText(exported()) as Map<String, Object?>;
      (((j['data'] as Map<String, dynamic>)['entries'] as List<dynamic>).first
              as Map<String, dynamic>)['op'] =
          'teleport';
      // Recompute the hash so only the bad row is the problem.
      final data = j['data'] as Map<String, Object?>;
      final fixed = exportData(const TendBackup(), exportedAt: exportedAt);
      expect(fixed, isNotNull);
      j['integrity'] = {
        'counts': (j['integrity'] as Map<String, dynamic>)['counts'],
        'crc32': _recompute(data),
      };
      final e = fails(j);
      expect(e.message, contains('entries'));
      expect(e.message, contains('Row 0'));
    });
  });

  group('privacy (PV1, TX53)', () {
    test('TX53 a shareable export leaves out private entries', () {
      final j = exported(includePrivate: false);
      final entries =
          ((j['data'] as Map<String, dynamic>)['entries'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(entries.map((e) => e['id']), ['e1']);
      expect(entries.single['visibility'], 'shared');
    });

    test('TX53 a shareable export leaves out settings, reminders, categories, tags', () {
      final data =
          exported(includePrivate: false)['data'] as Map<String, dynamic>;
      for (final k in ['settings', 'reminders', 'categories', 'tags']) {
        expect(data[k], isEmpty, reason: k);
      }
    });

    test('PV1 a shareable export carries no notes, on entries or items', () {
      final data =
          exported(includePrivate: false)['data'] as Map<String, dynamic>;
      final entries = (data['entries'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final items = (data['items'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(entries.map((e) => e['note']), everyElement(isNull));
      expect(items.map((i) => i['notes']), everyElement(isNull));
      // The owner's own backup keeps them.
      final full = exported()['data'] as Map<String, dynamic>;
      expect(
        (full['entries'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .first['note'],
        'felt good',
      );
      expect(
        (full['items'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .first['notes'],
        'note',
      );
    });

    test('PV1 a shareable export carries no cost, though it keeps who and how long', () {
      final b = sample();
      final record = Entry.fromRow({
        ...entry('e9', 'i1', vis: EntryVisibility.shared, sec: 9).toRow(),
        'performed_by': 'the plumber',
        'duration_seconds': 5400,
        'cost': 1200.5,
      });
      final withRecord = TendBackup(
        categories: b.categories,
        tags: b.tags,
        items: b.items,
        versions: b.versions,
        events: b.events,
        entries: [...b.entries, record],
        pauses: b.pauses,
        overrides: b.overrides,
        reminders: b.reminders,
        settings: b.settings,
      );
      final shared =
          exportData(
                withRecord,
                exportedAt: exportedAt,
                includePrivate: false,
              )['data']
              as Map<String, dynamic>;
      final row = (shared['entries'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((e) => e['id'] == 'e9');
      expect(row['cost'], isNull);
      expect(row['performed_by'], 'the plumber');
      expect(row['duration_seconds'], 5400);
      // The owner's own backup keeps it.
      final full =
          exportData(withRecord, exportedAt: exportedAt)['data']
              as Map<String, dynamic>;
      final own = (full['entries'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((e) => e['id'] == 'e9');
      expect(own['cost'], 1200.5);
    });

    test('PV1 a shareable export leaves out the amounts of rating tracks', () {
      final b = sample();
      final mood = ItemVersion(
        id: 'v-mood',
        itemId: 'i1',
        effectiveFrom: d('2026-11-20'),
        tracks: const [
          Track(id: 'mood', measurement: Measurement(MeasureType.rating)),
        ],
        schedule: Schedule(Every(1, EveryUnit.day, d('2026-11-01'))),
        createdAt: t0,
        createdBy: 'u1',
      );
      final rated = Entry.fromRow({
        ...entry('e9', 'i1', vis: EntryVisibility.shared).toRow(),
        'track_id': 'mood',
        'op': 'set',
        'amount': 4,
      });
      final withMood = TendBackup(
        categories: b.categories,
        tags: b.tags,
        items: b.items,
        versions: [...b.versions, mood],
        events: b.events,
        entries: [...b.entries, rated],
        pauses: b.pauses,
        overrides: b.overrides,
        reminders: b.reminders,
        settings: b.settings,
      );
      final data =
          exportData(
                withMood,
                exportedAt: exportedAt,
                includePrivate: false,
              )['data']
              as Map<String, dynamic>;
      final byId = {
        for (final e
            in (data['entries'] as List<dynamic>).cast<Map<String, dynamic>>())
          e['id']: e,
      };
      expect(byId['e9']!['amount'], isNull);
      expect(byId['e1']!['amount'], 1.5); // a count stays
    });

    test('TX53 a shareable export still passes its own integrity check', () {
      final r = importData(viaText(exported(includePrivate: false)));
      expect(r.toAdd.entries.length, 1);
    });

    test(
      'PV1 the full backup keeps private entries (it is the owner\'s backup)',
      () {
        final entries =
            (exported()['data'] as Map<String, dynamic>)['entries'] as List;
        expect(entries.length, 3);
      },
    );
  });
}

String _recompute(Map<String, Object?> data) {
  // Mirrors the exporter: canonical (sorted-key) JSON, CRC-32, 8 hex digits.
  Object? canon(Object? v) {
    if (v is Map) {
      final keys = v.keys.cast<String>().toList()..sort();
      return {for (final k in keys) k: canon(v[k])};
    }
    if (v is List) return [for (final e in v) canon(e)];
    return v;
  }

  return crc32(jsonEncode(canon(data))).toRadixString(16).padLeft(8, '0');
}
