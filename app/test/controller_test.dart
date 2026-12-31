import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tend/data/store.dart';
import 'package:tend/platform/zones.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

void main() {
  _importOwnerTests();
  test(
    'QS57 derived lists and the preview are reused until a change',
    () async {
      final c = await make();
      final walk = await c.addFromPreset(preset('walk'));
      final everything = c.reads.everything;
      final tiles = c.reads.todayTiles;
      expect(identical(c.reads.everything, everything), isTrue);
      expect(identical(c.reads.todayTiles, tiles), isTrue);
      const weekly = Schedule(Weekdays({1, 4}));
      final preview = c.reads.previewDates(weekly);
      expect(identical(c.reads.previewDates(weekly), preview), isTrue);
      expect(
        identical(c.reads.previewDates(const Schedule(Weekdays({2}))), preview),
        isFalse,
      );

      await c.markDone(c.reads.viewFor(walk));
      expect(identical(c.reads.everything, everything), isFalse);
      expect(identical(c.reads.todayTiles, tiles), isFalse);
    },
  );

  test('QS68 Resume works under a pause for every item, and keeps the '
      'others paused', () async {
    final first = await make();
    final a = await first.addFromPreset(preset('walk'));
    final b = await first.addFromPreset(preset('water'));
    final all = Pause(
      id: 'all',
      from: first.today.addDays(-2),
      createdAt: t0,
      createdBy: 'u1',
    );
    final c = await make(
      store: MemoryStore(first.data.copyWith(pauses: [all])),
    );
    expect(c.reads.isPaused(a), isTrue);
    expect(c.reads.isPaused(b), isTrue);

    final ends = await c.resumeAll([a]);
    expect(ends, {a: null});
    expect(c.reads.isPaused(a), isFalse);
    expect(c.reads.isPaused(b), isTrue);
  });

  test('QS67 a tap made while a reload reads stays on screen', () async {
    final store = _HeldLoads();
    final c = await make(store: store);
    final walk = await c.addFromPreset(preset('walk'));

    store.hold = Completer<void>();
    final reload = c.load();
    await Future<void>.delayed(Duration.zero); // the read has started
    final tap = c.markDone(c.reads.viewFor(walk));
    store.hold!.complete();
    store.hold = null;
    await reload;
    await tap;

    expect(c.data.entries, hasLength(1));
    expect((await store.load()).entries, hasLength(1));
    expect(store.loads, greaterThanOrEqualTo(3)); // read again after the tap
  });

  test('QS96 a write rebuilds only the items it touched', () async {
    final c = await make();
    await c.addFromPreset(preset('walk'));
    await c.addFromPreset(preset('water'));
    final items = c.items;
    final settings = c.settings;
    // A tap adds an entry: no item, version or event changed.
    await c.markDone(c.reads.viewFor(items.first));
    expect(identical(c.items, items), isTrue);
    expect(identical(c.settings, settings), isTrue);
    // Archiving one keeps the other's object.
    await c.archive(items.first);
    expect(identical(c.items[1], items[1]), isTrue);
    expect(identical(c.items.first, items.first), isFalse);
    // A settings change reads the settings again, not the items.
    final before = c.items;
    await c.saveSettings(c.settings.copyWith(snoozeMinutes: 20));
    expect(identical(c.items, before), isTrue);
    expect(c.settings.snoozeMinutes, 20);
  });

  test('QS91 no API is kept only for tests', () {
    final controller = File('lib/state/controller.dart').readAsStringSync();
    expect(controller, isNot(contains('List<Entry> get entries')));
    expect(controller, isNot(contains('List<Pause> get pauses')));
    expect(
      File('lib/state/reads.dart').readAsStringSync(),
      isNot(contains('get todayRows')),
    );
  });

  test('QS80 the controller does not forward reads one by one', () {
    final source = File('lib/state/controller.dart').readAsStringSync();
    // A member whose whole body is a call on reads.
    final forward = RegExp(r'=>\s*reads\.\w+(\([^()]*\))?;');
    expect(forward.allMatches(source), isEmpty);
  });

  _writePathTests();
  _viewCacheTests();
  group('time zones (TX35)', () {
    test('old zone names resolve and unknown ones fall back to UTC', () {
      expect(canonicalZone('Asia/Calcutta'), 'Asia/Kolkata');
      expect(canonicalZone('Mars/Olympus'), 'UTC');
      expect(canonicalZone('Europe/London'), 'Europe/London');
    });

    test('the resolver gives real offsets, including daylight saving', () {
      const z = DeviceZones();
      expect(
        z.offsetAt('Asia/Kolkata', t0),
        const Duration(hours: 5, minutes: 30),
      );
      expect(
        z.offsetAt('Europe/London', DateTime.utc(2026, 7, 1)),
        const Duration(hours: 1),
      );
      expect(
        z.offsetAt('Europe/London', DateTime.utc(2026, 12, 1)),
        Duration.zero,
      );
    });

    test('today follows the device zone', () async {
      final late = DateTime.utc(2026, 11, 17, 20);
      final c = await make(clock: () => late, timezone: 'Asia/Kolkata');
      expect(c.today, LocalDate(2026, 11, 18));
    });
  });

  group('device id (data version 2)', () {
    test('entries carry the store\'s device id', () async {
      final c = await make(
        store: _DeviceStore('7d0c9a1e-3b52-4f6a-8e21-9c4d5b6a7f80'),
      );
      final item = await c.addFromPreset(preset('walk'));
      final e = await c.markDone(c.reads.viewFor(item));
      expect(e!.deviceId, '7d0c9a1e-3b52-4f6a-8e21-9c4d5b6a7f80');
    });

    test('a store with none gets a made id, never a placeholder', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      final e = await c.markDone(c.reads.viewFor(item));
      expect(
        e!.deviceId,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ),
        ),
      );
    });
  });

  group('items', () {
    test('a preset adds an item, its version and slot reminders', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      expect(c.items.single.id, item.id);
      expect(c.items.single.versions, hasLength(1));
      expect(c.reads.activeItems, hasLength(1));
    });

    test('a quota item counts to its target, one per day (G2)', () async {
      var at = t0; // Tuesday
      final c = await make(clock: () => at);
      final item = await c.addFromPreset(preset('gym'));
      var v = c.reads.viewFor(item);
      expect(statusLine(v), '0 of 3 this week');
      await c.markDone(v);
      v = c.reads.viewFor(item);
      expect(statusLine(v), '1 of 3 this week');
      await c.markDone(v); // the same day again does not count
      expect(statusLine(c.reads.viewFor(item)), '1 of 3 this week');
      at = at.add(const Duration(days: 1));
      await c.markDone(c.reads.viewFor(item));
      at = at.add(const Duration(days: 1));
      await c.markDone(c.reads.viewFor(item));
      expect(
        c.reads.viewFor(item).isDue,
        isFalse,
      ); // met: nothing left this week
    });

    test('a "just log" item is logged without ever being due', () async {
      final c = await make();
      final item = (await c.addItem(
        name: 'Headache',
        schedule: const Schedule(AsNeeded()),
      ))!;
      expect(dueNow(c), isEmpty);
      final e = await c.markDone(c.reads.viewFor(item));
      expect(e, isNotNull);
      expect(statusLine(c.reads.viewFor(item)), 'Last: today');
    });

    test('a refused definition adds nothing', () async {
      final c = await make();
      final item = await c.addItem(
        name: 'Bad',
        schedule: const Schedule(Weekdays({})),
      );
      expect(item, isNull);
      expect(c.items, isEmpty);
    });

    test('archive hides an item everywhere and undo brings it back', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      expect(dueNow(c), hasLength(1));
      await c.archive(item);
      expect(c.reads.activeItems, isEmpty);
      expect(dueNow(c), isEmpty);
      expect(c.reads.everything, isEmpty);
      expect(c.data.entries, isEmpty); // nothing was deleted
      await c.unarchive(item);
      expect(c.reads.activeItems, hasLength(1));
      expect(dueNow(c), hasLength(1));
    });

    test('pause takes an item off Today and resume puts it back', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      await c.pause(item);
      expect(c.reads.isPaused(item), isTrue);
      expect(dueNow(c), isEmpty);
      await c.resume(item);
      expect(c.reads.isPaused(item), isFalse);
      expect(dueNow(c), hasLength(1));
    });

    test('doneDays lists the days with a completion', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      await c.markDone(c.reads.viewFor(item));
      expect(c.reads.doneDays(item), {LocalDate(2026, 11, 17)});
    });

    test('QS100 done days are folded once per change of the entries', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      final none = c.reads.doneDays(item, days: null);
      expect(none, isEmpty);
      await c.markDone(c.reads.viewFor(item));
      final all = c.reads.doneDays(item, days: null);
      expect(all, {LocalDate(2026, 11, 17)});
      expect(identical(c.reads.doneDays(item, days: null), all), isTrue);
      expect(() => all.add(LocalDate(2026, 11, 1)), throwsUnsupportedError);
      expect(c.reads.doneDays(item, days: 1), {LocalDate(2026, 11, 17)});
    });
  });

  group('editing (V1 to V3)', () {
    test('renaming changes no version', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      final v = c.items.single.versions.single;
      await c.updateItem(
        item,
        name: 'Long walk',
        schedule: v.schedule,
        tracks: v.tracks,
        policy: v.policy,
      );
      expect(c.items.single.name, 'Long walk');
      expect(c.items.single.versions, hasLength(1));
    });

    test(
      'changing the schedule appends a version and keeps the old one',
      () async {
        final c = await make();
        final item = await c.addFromPreset(preset('walk'));
        final first = c.items.single.versions.single;
        final ok = await c.updateItem(
          item,
          name: 'Walk',
          schedule: const Schedule(Weekdays({1, 3})),
        );
        expect(ok, isTrue);
        final versions = c.items.single.versions;
        expect(versions, hasLength(2));
        expect(versions.first.toRow(), first.toRow()); // never changed
        expect(versions.last.schedule.rule, const Weekdays({1, 3}));
      },
    );

    test(
      'V4 after a unit change, saving it unchanged adds no version',
      () async {
        // The clock moves on between saves, as it does in real use, so the
        // later edit is the newer version.
        var at = DateTime.utc(2026, 11, 17, 9);
        final c = await make(clock: () => at);
        final item = await c.addFromPreset(preset('water'));
        final v = c.items.single.versions.single;
        // The edit screen always builds its track with the id "main".
        const litres = Track(
          id: 'main',
          measurement: Measurement(
            MeasureType.quantity,
            unit: 'litres',
            step: 1,
          ),
          target: Target(Comparator.atLeast, 2),
          inputMethod: InputMethod.increment,
        );
        at = at.add(const Duration(minutes: 5));
        await c.updateItem(
          item,
          name: 'Drink water',
          schedule: v.schedule,
          tracks: [litres],
        );
        final saved = c.items.single.versions.last;
        expect(saved.tracks.single.id, isNot('main'));
        at = at.add(const Duration(minutes: 5));
        await c.updateItem(
          c.items.single,
          name: 'Drink water',
          schedule: saved.schedule,
          tracks: [litres],
          policy: saved.policy,
        );
        expect(c.items.single.versions, hasLength(2));
      },
    );

    test('V3b an edit taken back before it starts', () async {
      var at = DateTime.utc(2026, 11, 17, 9);
      final c = await make(clock: () => at);
      const week = Schedule(PeriodQuota(QuotaPeriod.week));
      Track times(int n) => Track(
        id: 'main',
        measurement: const Measurement(MeasureType.count, step: 1),
        target: Target(Comparator.atLeast, n),
        inputMethod: InputMethod.increment,
      );
      await c.addItem(name: 'Gym', schedule: week, tracks: [times(3)]);
      Future<num> save(int n) async {
        at = at.add(const Duration(minutes: 5));
        await c.updateItem(
          c.items.single,
          name: 'Gym',
          schedule: week,
          tracks: [times(n)],
        );
        final next = currentVersion(c.items.single, c.today.addDays(7));
        return next.tracks.single.target!.value;
      }

      expect(await save(4), 4);
      expect(await save(3), 3);
      // This week is judged as it began.
      final now = currentVersion(c.items.single, c.today);
      expect(now.tracks.single.target!.value, 3);
      // A name alone keeps what waits.
      expect(await save(5), 5);
      expect(
        editedVersion(c.items.single, c.today).tracks.single.target!.value,
        5,
      );
    });

    test('an edit that is refused changes nothing', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      final ok = await c.updateItem(
        item,
        name: 'Walk',
        schedule: const Schedule(Weekdays({})),
      );
      expect(ok, isFalse);
      expect(c.items.single.versions, hasLength(1));
    });

    test(
      'a weekly edit starts next week and leaves this week as it was',
      () async {
        final c = await make();
        final item = await c.addFromPreset(preset('gym'));
        await c.updateItem(
          item,
          name: 'Go to the gym',
          schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [
            const Track(
              id: 'main',
              measurement: Measurement(MeasureType.count, step: 1),
              target: Target(Comparator.atLeast, 5),
              inputMethod: InputMethod.increment,
            ),
          ],
        );
        final v = c.items.single.versions;
        expect(v.last.effectiveFrom, LocalDate(2026, 11, 23)); // next Monday
        // This week is still judged by the old target of 3.
        expect(statusLine(c.reads.viewFor(c.items.single)), '0 of 3 this week');
      },
    );

    test(
      'adding slots makes slot reminders, and editing replaces them',
      () async {
        final c = await make();
        final item = (await c.addItem(
          name: 'Meds',
          schedule: const Schedule(
            Weekdays({1, 2, 3, 4, 5, 6, 7}),
            slots: ['morning', 'evening'],
          ),
        ))!;
        // The reminders are in the saved data (exported), one per slot.
        final json = jsonDecode(c.reads.exportJson()) as Map<String, dynamic>;
        expect((json['data'] as Map)['reminders'] as List, hasLength(2));

        await c.updateItem(
          item,
          name: 'Meds',
          schedule: const Schedule(
            Weekdays({1, 2, 3, 4, 5, 6, 7}),
            slots: ['08:00'],
          ),
        );
        final after = jsonDecode(c.reads.exportJson()) as Map<String, dynamic>;
        expect((after['data'] as Map)['reminders'] as List, hasLength(1));
      },
    );
  });

  group('undo (E5)', () {
    test('undo retracts the entry and the item is due again', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      final e = (await c.markDone(c.reads.viewFor(item)))!;
      expect(c.reads.viewFor(item).isDue, isFalse);
      await c.undo(e);
      expect(c.reads.viewFor(item).isDue, isTrue);
      expect(c.data.entries, hasLength(2)); // the void is an entry
      expect(c.data.entries.last.op, EntryOp.void_);
    });

    test('completing an overdue chore then undoing restores it', () async {
      final c = await make(clock: () => DateTime.utc(2026, 11, 17, 9));
      final item = await c.addFromPreset(preset('bedsheets'));
      // Two weeks later it is due, then overdue.
      final later = await make(
        store: MemoryStore(
          TendBackup.of(
            items: c.items,
            entries: c.data.entries,
            reminders: const [],
          ),
        ),
        clock: () => DateTime.utc(2026, 12, 20, 9),
      );
      final v = later.reads.viewFor(later.items.single);
      expect(v.isOverdue, isTrue);
      final e = (await later.markDone(v))!;
      expect(later.reads.viewFor(later.items.single).isOverdue, isFalse);
      await later.undo(e);
      expect(later.reads.viewFor(later.items.single).isOverdue, isTrue);
      expect(item.id, later.items.single.id);
    });
  });

  group('storage and export', () {
    test(
      'QS28 resuming after a failed save keeps the change and saves it',
      () async {
        final store = _Flaky();
        final c = await make(store: store);
        await c.addFromPreset(preset('walk'));
        expect(c.saveFailed, isTrue);

        await c.resumed(); // the disk is still full
        expect(c.items.single.name, 'Walk'); // not thrown away
        expect(c.saveFailed, isTrue); // and the notice is still true

        store.fail = false;
        await c.resumed(); // tried again first, then nothing else to read
        expect(c.saveFailed, isFalse);
        expect((await store.load()).items.single.name, 'Walk');
      },
    );

    test(
      'QS28 Try again after a resume still has the change to send',
      () async {
        final store = _Flaky();
        final c = await make(store: store);
        await c.addFromPreset(preset('walk'));
        await c.resumed();
        store.fail = false;
        await c.retrySave();
        expect((await store.load()).items.single.name, 'Walk');
      },
    );

    test(
      'QS28 resuming reads storage again but keeps unchanged views',
      () async {
        final store = _Loads();
        final c = await make(store: store);
        final item = await c.addFromPreset(preset('walk'));
        final before = c.reads.viewFor(item);
        await c.resumed();
        expect(store.loads, 2); // read again, for a background write
        expect(
          identical(c.reads.viewFor(c.reads.itemById(item.id)!), before),
          isTrue,
        );
      },
    );

    test(
      'QS28 a reload that drops an unsaved change clears its notice',
      () async {
        final store = _Flaky();
        final c = await make(store: store);
        await c.addFromPreset(preset('walk'));
        expect(c.saveFailed, isTrue);
        await c.load();
        expect(c.saveFailed, isFalse);
      },
    );

    test('what one session saves the next loads', () async {
      final store = MemoryStore();
      final c = await make(store: store);
      final item = await c.addFromPreset(preset('water'));
      await c.markDone(c.reads.viewFor(item));
      final again = await make(store: store);
      expect(again.items.single.name, 'Drink water');
      expect(again.data.entries, hasLength(1));
    });

    test('PrefsStore saves as an export and loads it back', () async {
      SharedPreferences.setMockInitialValues({});
      final store = PrefsStore();
      final c = await make(store: store);
      final item = await c.addFromPreset(preset('gym'));
      await c.markDone(c.reads.viewFor(item));

      final again = await make(store: PrefsStore());
      expect(again.items.single.name, 'Go to the gym');
      expect(again.data.entries, hasLength(1));
      expect(
        statusLine(again.reads.viewFor(again.items.single)),
        '1 of 3 this week',
      );
    });

    test('a damaged save is refused rather than half read', () async {
      SharedPreferences.setMockInitialValues({});
      final c = await make(store: PrefsStore());
      await c.addFromPreset(preset('walk'));
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString('tend.data.v2')!;
      await prefs.setString('tend.data.v2', text.replaceFirst('Walk', 'Wxlk'));
      expect(() => PrefsStore().load(), throwsFormatException);
    });

    test('G5 one item exports alone and imports back', () async {
      final c = await make();
      final walk = await c.addFromPreset(preset('walk'));
      await c.addFromPreset(preset('water'));
      await c.markDone(c.reads.viewFor(walk));
      final r = importData(jsonDecode(c.reads.exportItemJson(walk)));
      expect(r.toAdd.items.map((i) => i.name), ['Walk']);
      expect(r.toAdd.entries, hasLength(1));

      // Into an empty app it adds just that item.
      final other = await make();
      final report = await other.importText(c.reads.exportItemJson(walk));
      expect(other.items.map((i) => i.name), ['Walk']);
      expect(report.added['entries'], 1);
    });

    test(
      'G5 N5 Done and Archived lists, and restoring an archived item',
      () async {
        final c = await make();
        final walk = await c.addFromPreset(preset('walk'));
        final once = (await c.addItem(
          name: 'Passport',
          schedule: const Schedule(OneTime()),
        ))!;
        await c.markDone(c.reads.viewFor(once));
        expect(c.reads.everythingDone.map((v) => v.item.name), ['Passport']);
        expect(c.reads.everything.map((v) => v.item.name), ['Walk']);
        await c.archive(walk);
        expect(c.reads.archivedViews.map((v) => v.item.name), ['Walk']);
        await c.unarchive(c.reads.itemById(walk.id)!);
        expect(c.reads.archivedViews, isEmpty);
        expect(c.reads.everything.map((v) => v.item.name), ['Walk']);
      },
    );

    test('U6 loading fills in the behaviour of older versions, once', () async {
      final first = await make();
      final item = await first.addFromPreset(preset('walk'));
      // Strip the stored behaviour, as data saved before U6 looks.
      final data = importData(jsonDecode(first.reads.exportJson())).toAdd;
      final bare = TendBackup(
        items: data.items,
        versions: [
          for (final v in data.versions)
            ItemVersion(
              id: v.id,
              itemId: v.itemId,
              effectiveFrom: v.effectiveFrom,
              tracks: v.tracks,
              schedule: v.schedule,
              createdAt: v.createdAt,
              createdBy: v.createdBy,
            ),
        ],
        reminders: data.reminders,
      );
      expect(bare.versions.single.policy.onMiss, isNull);
      final store = _Counting(bare);
      final c = await make(store: store);
      final v = c.reads.itemById(item.id)!.versions.single;
      expect(v.policy.onMiss, OnMiss.fail); // a daily walk counts as missed
      expect(v.policy.trackStreak, isTrue);
      expect(store.saves, 1); // written back once
      await make(store: store);
      expect(store.saves, 1); // nothing left to fill
    });

    test('N3 a new device zone moves Today', () async {
      // 20:00 UTC on Tue 17 Nov is already Wed 18 Nov in Kolkata.
      final c = await make(clock: () => DateTime.utc(2026, 11, 17, 20));
      expect(c.today, LocalDate(2026, 11, 17));
      var told = 0;
      c.addListener(() => told++);
      c.setTimezone('Asia/Kolkata');
      expect(c.today, LocalDate(2026, 11, 18));
      expect(told, 1);
      c.setTimezone('Asia/Kolkata'); // no change, no rebuild
      expect(told, 1);
    });

    test('N3 a tap with a view from yesterday goes to today', () async {
      var at = DateTime.utc(2026, 11, 17, 23, 59, 30);
      final c = await make(clock: () => at);
      final item = await c.addFromPreset(preset('walk'));
      final stale = c.reads.viewFor(item); // built on the 17th
      at = DateTime.utc(2026, 11, 18, 0, 0, 20); // the day turned
      final e = (await c.markDone(stale))!;
      expect(e.occurredOn, LocalDate(2026, 11, 18));
      expect(e.forPeriod, isNull); // not logged late for the 17th
    });

    test(
      'E8 G3 a double tap on a row writes one entry; a later tap counts',
      () async {
        var at = t0;
        final c = await make(clock: () => at);
        final item = await c.addFromPreset(preset('water'));
        await c.markDone(c.reads.viewFor(item));
        at = at.add(const Duration(milliseconds: 150));
        expect(await c.markDone(c.reads.viewFor(item)), isNull); // the same tap
        expect(c.data.entries, hasLength(1));
        at = at.add(const Duration(milliseconds: 600));
        await c.markDone(c.reads.viewFor(item)); // a second glass
        expect(c.data.entries, hasLength(2));
      },
    );

    test(
      'QS98 the kept key set still refuses a repeat after a reload',
      () async {
        var at = t0;
        final c = await make(clock: () => at);
        final item = await c.addFromPreset(preset('water'));
        await c.markDone(c.reads.viewFor(item));
        await c.load(); // new lists from storage: the key set is built again
        at = at.add(const Duration(milliseconds: 150));
        expect(await c.markDone(c.reads.viewFor(item)), isNull);
        at = at.add(const Duration(milliseconds: 600));
        await c.markDone(c.reads.viewFor(item));
        at = at.add(const Duration(milliseconds: 150));
        // The key added by the last append is known without a rebuild.
        expect(await c.markDone(c.reads.viewFor(item)), isNull);
        expect(c.data.entries, hasLength(2));
      },
    );

    test(
      'T2a changing the week start keeps past weeks and is saved with its date',
      () async {
        final store = MemoryStore();
        final c = await make(store: store); // Tue 17 Nov
        await c.saveSettings(
          c.settings
              .withWeekStart(DateTime.sunday, c.today)
              .copyWith(dayStartHour: 4),
        );
        expect(c.settings.weekStart, DateTime.sunday);
        expect(c.settings.dayStartHour, 4);
        expect(
          c.settings.weekStartChanges.single.from,
          LocalDate(2026, 11, 29),
        );
        expect(c.settings.weekGrid.weekOf(LocalDate(2026, 11, 20)), (
          LocalDate(2026, 11, 16),
          LocalDate(2026, 11, 28),
        ));

        final again = await make(store: store);
        expect(again.settings.weekStartChanges, c.settings.weekStartChanges);
      },
    );

    test('F1 nothing can be written before storage is read', () async {
      final store = MemoryStore();
      final first = await make(store: store);
      await first.addFromPreset(preset('walk'));
      await first.addFromPreset(preset('water'));

      final c = TendController(store: store, timezone: 'UTC', clock: () => t0);
      expect(c.canWrite, isFalse);
      expect(() => c.addFromPreset(preset('read')), throwsStateError);
      await c.load();
      expect(c.items, hasLength(2));
      expect((await store.load()).items, hasLength(2));
    });

    test('F1 a damaged save blocks writes and is never overwritten', () async {
      final store = _Damaged();
      final c = await make(store: store);
      expect(c.loaded, isTrue);
      expect(c.loadFailed, isTrue);
      expect(c.canWrite, isFalse);
      expect(() => c.addFromPreset(preset('walk')), throwsStateError);
      await c.retrySave();
      expect(store.saves, 0);

      store.damaged = false;
      await c.load();
      expect(c.loadFailed, isFalse);
      await c.addFromPreset(preset('walk'));
      expect(store.saves, 1);
    });

    test('a failed save keeps the change on screen until retried', () async {
      final store = _Flaky();
      final c = await make(store: store);
      await c.addFromPreset(preset('walk'));
      expect(c.saveFailed, isTrue);
      expect(c.items, hasLength(1));
      store.fail = false;
      await c.retrySave();
      expect(c.saveFailed, isFalse);
      expect((await store.load()).items, hasLength(1));
    });
  });

  group('day rollover (TX10)', () {
    // testWidgets runs on fake time: tester.pump(d) fires the timers due in
    // d, and the clock below is moved by hand to match.
    testWidgets('the timer picks up the new day at midnight, every night', (
      tester,
    ) async {
      var now = DateTime.utc(2026, 11, 17, 23, 58);
      final c = await make(clock: () => now);
      var notes = 0;
      c.addListener(() => notes++);
      c.startClock();

      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      expect(notes, 0, reason: 'nothing to do before midnight');
      expect(c.today, LocalDate(2026, 11, 17));

      now = DateTime.utc(2026, 11, 18, 0, 0, 1);
      await tester.pump(const Duration(minutes: 1, seconds: 1));
      expect(notes, 1);
      expect(c.today, LocalDate(2026, 11, 18));

      now = now.add(const Duration(days: 1));
      await tester.pump(const Duration(days: 1));
      expect(notes, 2, reason: 'the timer is set again for the next night');
      expect(c.today, LocalDate(2026, 11, 19));
      c.dispose();
    });

    testWidgets('a new zone moves the timer to that zone\'s midnight', (
      tester,
    ) async {
      var now = DateTime.utc(2026, 11, 17, 18);
      final c = await make(clock: () => now);
      c.startClock();
      c.setTimezone('Asia/Kolkata'); // 23:30 there; midnight is 18:30 UTC
      var notes = 0;
      c.addListener(() => notes++);

      now = DateTime.utc(2026, 11, 17, 18, 30, 1);
      await tester.pump(const Duration(minutes: 30, seconds: 1));
      expect(notes, 1);
      expect(c.today, LocalDate(2026, 11, 18));
      c.dispose();
    });

    testWidgets('a later day start moves the timer too', (tester) async {
      var now = DateTime.utc(2026, 11, 17, 18);
      final c = await make(clock: () => now);
      c.startClock();
      await c.saveSettings(c.settings.copyWith(dayStartHour: 4));
      var notes = 0;
      c.addListener(() => notes++);

      now = DateTime.utc(2026, 11, 18, 0, 0, 1);
      await tester.pump(const Duration(hours: 6, seconds: 1));
      expect(notes, 0, reason: 'midnight no longer turns the day');

      now = DateTime.utc(2026, 11, 18, 4, 0, 1);
      await tester.pump(const Duration(hours: 4));
      expect(notes, 1);
      expect(c.today, LocalDate(2026, 11, 18));
      c.dispose();
    });
  });

  group('preview', () {
    test('the next dates of a draft schedule', () async {
      final c = await make();
      final dates = c.reads.previewDates(
        Schedule(Every(1, EveryUnit.week, LocalDate(2026, 11, 17))),
        count: 3,
      );
      expect(dates.map((d) => d.date), [
        LocalDate(2026, 11, 17),
        LocalDate(2026, 11, 24),
        LocalDate(2026, 12, 1),
      ]);
    });

    test('an invalid draft previews nothing', () async {
      final c = await make();
      expect(c.reads.previewDates(const Schedule(Weekdays({}))), isEmpty);
    });
  });
}

/// Counts reads, and like a real store hands back new objects each time.
/// Reads what is stored when asked, then waits for [hold] before answering,
/// as a slow disk would.
class _HeldLoads extends MemoryStore {
  Completer<void>? hold;
  int loads = 0;

  @override
  Future<TendBackup> load() async {
    loads++;
    final now = await super.load();
    await hold?.future;
    return now;
  }
}

class _Loads extends MemoryStore {
  int loads = 0;

  @override
  Future<TendBackup> load() async {
    loads++;
    final json = jsonEncode(exportData(await super.load(), exportedAt: t0));
    return importData(jsonDecode(json)).toAdd;
  }
}

class _Counting extends MemoryStore {
  _Counting(super.data);
  int saves = 0;

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    saves++;
    return super.save(data);
  }
}

class _Damaged extends MemoryStore {
  bool damaged = true;
  int saves = 0;

  @override
  Future<TendBackup> load() async {
    if (damaged) throw const FormatException('integrity check failed');
    return super.load();
  }

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    saves++;
    return super.save(data);
  }
}

class _Flaky extends MemoryStore {
  bool fail = true;

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    if (fail) throw StateError('disk full');
    return super.save(data);
  }
}

/// Records which write path each write took.
class _CountingStore extends MemoryStore {
  final calls = <String>[];
  bool fail = false;

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    calls.add('save');
    if (fail) throw StateError('disk full');
    await super.save(data);
  }

  @override
  Future<void> appendEntries(List<Entry> entries, TendBackup next) async {
    calls.add('append ${entries.length}');
    if (fail) throw StateError('disk full');
    await super.appendEntries(entries, next);
  }
}

void _importOwnerTests() {
  test('SC1a XP1 a backup leaves out the week start of who shared an item '
      'with me', () async {
    final store = MemoryStore();
    final c = await make(store: store);
    await c.saveSettings(c.settings.copyWith(snoozeMinutes: 5));
    await store.save(
      c.data.copyWith(
        settings: [
          ...c.data.settings,
          SettingRow(
            userId: 'sam',
            key: 'weekStart',
            value: DateTime.sunday,
            updatedAt: t0,
          ),
        ],
      ),
    );
    await c.load();
    expect(c.settings.others.keys, ['sam']);
    final file = importData(jsonDecode(c.reads.exportJson())).toAdd;
    expect({for (final r in file.settings) r.userId}, {c.userId});
  });

  test('TX49 XP3 a backup brought in while signed in is the person\'s own, '
      'settings too', () async {
    final before = await make();
    final item = await before.addFromPreset(presets.first);
    await before.markDone(before.reads.viewFor(item));
    final file = before.reads.exportJson();

    final c = await make();
    await c.useAccount('acct');
    await c.importText(file);
    expect(c.data.items.single.createdBy, 'acct');
    expect(c.data.versions.map((v) => v.createdBy).toSet(), {'acct'});
    expect(c.data.entries.single.userId, 'acct');
    expect(
      c.data.settings.map((s) => s.userId).toSet(),
      anyOf({'acct'}, isEmpty),
    );
    expect((await c.importText(file)).added.values.toSet(), {0});
  });
}

void _writePathTests() {
  group('fast writes (tech spec section 1)', () {
    test('a tap writes only its entry; a new item saves everything', () async {
      final store = _CountingStore();
      final c = await make(store: store);
      final item = await c.addFromPreset(presets.first);
      expect(store.calls, ['save']);
      await c.markDone(c.reads.viewFor(item));
      expect(store.calls, ['save', 'append 1']);
      expect((await store.load()).entries, hasLength(1));
    });

    test('after a failed save, the next tap saves everything', () async {
      final store = _CountingStore();
      final c = await make(store: store);
      store.fail = true;
      final item = await c.addFromPreset(presets.first);
      expect(c.saveFailed, isTrue);
      store.fail = false;
      store.calls.clear();
      await c.markDone(c.reads.viewFor(item));
      expect(store.calls, ['save']);
      expect(c.saveFailed, isFalse);
      final saved = await store.load();
      expect(saved.items, hasLength(1));
      expect(saved.entries, hasLength(1));
    });
  });
}

void _viewCacheTests() {
  group('reused item views (TX9)', () {
    test('a tap rebuilds only its item; others are reused', () async {
      final c = await make();
      final a = await c.addFromPreset(preset('water'));
      final b = await c.addFromPreset(preset('read'));
      final before = {for (final v in c.reads.everything) v.item.id: v};
      await c.markDone(c.reads.viewFor(a));
      final after = {for (final v in c.reads.everything) v.item.id: v};
      expect(identical(before[b.id], after[b.id]), isTrue);
      expect(identical(before[a.id], after[a.id]), isFalse);
    });

    test(
      'a cached view matches a fresh one after every kind of change',
      () async {
        var now = t0;
        final c = await make(clock: () => now);
        final a = await c.addFromPreset(preset('water'));
        await c.addFromPreset(preset('read'));
        void same() {
          for (final item in c.reads.activeItems) {
            final fresh = buildItemView(
              item,
              entries: [
                for (final e in c.data.entries)
                  if (e.itemId == item.id) e,
              ],
              today: c.today,
              pauses: c.data.pauses,
              overrides: c.data.overrides,
              settings: c.settings,
            );
            final cached = c.reads.viewFor(item);
            expect(cached.isDue, fresh.isDue);
            expect(cached.done, fresh.done);
            expect(cached.streak.current, fresh.streak.current);
            expect(cached.item.name, fresh.item.name);
          }
        }

        same();
        final e = await c.markDone(c.reads.viewFor(a));
        same();
        await c.undo(e!);
        same();
        await c.pause(a);
        same();
        await c.saveSettings(c.settings.copyWith(dayStartHour: 4));
        same();
        now = now.add(const Duration(days: 1));
        c.refresh();
        same();
      },
    );
  });
}

class _DeviceStore extends MemoryStore {
  _DeviceStore(this.id);
  final String id;

  @override
  Future<String?> deviceId() async => id;
}
