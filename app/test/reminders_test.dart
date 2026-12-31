import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tend/data/sqlite_store.dart';
import 'package:tend/data/store.dart';
import 'package:tend/platform/notifications.dart';
import 'package:tend/platform/zones.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart' show make;

/// Tuesday 17 Nov 2026, 07:00 UTC: today's 08:00 reminder is still ahead.
final _t0 = DateTime.utc(2026, 11, 17, 7);

class FakePort implements ReminderPort {
  FakePort({this.allowed = true});

  bool allowed;
  int asked = 0;
  final scheduled = <int, PlannedNotification>{};

  @override
  Future<bool> ensurePermission() async {
    asked++;
    return allowed;
  }

  @override
  Future<void> schedule(
    PlannedNotification n, {
    required String body,
    required String? snooze,
  }) async {
    scheduled[n.id] = n;
    bodies[n.id] = body;
    snoozeLabels[n.id] = snooze;
  }

  final snoozeLabels = <int, String?>{};
  final bodies = <int, String>{};

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
}

Future<(TendController, MemoryStore)> setUp([
  DateTime Function()? clock,
]) async {
  final store = MemoryStore();
  return (await make(store: store, clock: clock ?? () => _t0), store);
}

Future<Item> addMorningItem(TendController c) async => (await c.addItem(
  name: 'Meds',
  schedule: const Schedule(Weekdays({1, 2, 3, 4, 5, 6, 7}), slots: ['08:00']),
))!;

Future<PlanDiff> run(TendController c, TendStore s, ReminderPort p) =>
    reconcileReminders(
      store: s,
      port: p,
      data: c.data,
      now: _t0,
      zones: const DeviceZones(),
    );

/// Every time the port has scheduled, earliest first.
List<DateTime> times(FakePort p) =>
    [for (final n in p.scheduled.values) n.scheduledFor]..sort();

/// 08:00 (or [minute] past) on each of the 7 days from 17 Nov.
List<DateTime> week({int minute = 0, int from = 17}) => [
  for (var day = from; day < 17 + 7; day++)
    DateTime.utc(2026, 11, day, 8, minute),
];

void main() {
  test('QS81 replan plans what the controller holds', () async {
    final (c, _) = await setUp();
    await addMorningItem(c);
    final port = FakePort();
    await replan(c, port);
    expect(times(port), week());
  });

  test('QS81 only the reminders file calls reconcileReminders', () {
    final callers = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('reminders.dart') &&
            f.readAsStringSync().contains('reconcileReminders('))
          f.path,
    ];
    expect(callers, isEmpty);
  });

  group('what Android has dropped, or still holds (TX40, TX41)', () {
    test(
      'TX41 at app start every reminder is set again, then only changes',
      () async {
        final (c, _) = await setUp();
        await addMorningItem(c);
        await replan(c, FakePort());

        // A force stop: Android forgot them, Tend's record did not.
        final port = FakePort();
        final plan = replanner(c, port);
        await plan();
        expect(times(port), week());
        expect(port.asked, 0, reason: 'nothing new, so nothing to ask for');

        port.scheduled.clear();
        await plan();
        expect(port.scheduled, isEmpty);
      },
    );

    test(
      'TX41 not allowed: nothing is set, and it is asked for once',
      () async {
        final (c, _) = await setUp();
        await addMorningItem(c);
        final port = FakePort(allowed: false);
        await replanner(c, port)();
        expect(port.scheduled, isEmpty);
        expect(port.asked, 1);
      },
    );

    for (final erase in [false, true]) {
      test('TX40 ${erase ? 'erasing the phone' : 'deleting an item'} cancels '
          'its reminders', () async {
        final dir = await Directory.systemTemp.createTemp('tend_rem_');
        final store = await SqliteStore.open(folder: dir.path);
        addTearDown(() async {
          await store.close();
          await dir.delete(recursive: true);
        });
        final c = await make(store: store, clock: () => _t0);
        final item = await addMorningItem(c);
        final port = FakePort();
        await replan(c, port);
        expect(port.scheduled, isNotEmpty);

        if (erase) {
          await store.erase();
          await c.load();
        } else {
          await c.purge(item);
        }
        await replan(c, port);
        expect(port.scheduled, isEmpty);
        expect(await store.scheduled(), isEmpty);
      });
    }
  });

  group('reconciling reminders with the OS (TX40, TX42)', () {
    test('schedules what is planned and remembers it', () async {
      final (c, store) = await setUp();
      await addMorningItem(c);
      final port = FakePort();

      final diff = await run(c, store, port);

      // A week ahead (TX41), so reminders keep coming if nothing tops up.
      expect(diff.toSchedule, hasLength(7));
      expect(times(port), week());
      final saved = await store.scheduled();
      expect({for (final s in saved) s.id}, port.scheduled.keys.toSet());
    });

    test('running it again changes nothing', () async {
      final (c, store) = await setUp();
      await addMorningItem(c);
      final port = FakePort();
      await run(c, store, port);

      final again = await run(c, store, port);

      expect(again.toSchedule, isEmpty);
      expect(again.toCancel, isEmpty);
      expect(again.unchanged, 7);
      expect(port.asked, 1); // not asked again when there is nothing to add
    });

    test(
      'QS34 a rename or a wording setting reschedules what was planned',
      () async {
        final (c, store) = await setUp();
        final item = await addMorningItem(c);
        final port = FakePort();
        await run(c, store, port);

        await c.updateItem(
          item,
          name: 'Pills',
          schedule: item.versions.single.schedule,
        );
        final renamed = await run(c, store, port);
        expect(renamed.toSchedule, hasLength(7));
        expect(port.scheduled.values.map((n) => n.title).toSet(), {'Pills'});

        final before = port.bodies.values.toSet();
        await c.saveSettings(c.settings.copyWith(clock24: !c.settings.clock24));
        final reworded = await run(c, store, port);
        expect(reworded.toSchedule, hasLength(7));
        expect(port.bodies.values.toSet(), isNot(before));

        await c.saveSettings(c.settings.copyWith(snoozeMinutes: 30));
        expect((await run(c, store, port)).toSchedule, hasLength(7));
        expect((await run(c, store, port)).unchanged, 7); // and then settles
      },
    );

    test('doing it before the time cancels that one (RM2, TX43)', () async {
      final (c, store) = await setUp();
      final item = await addMorningItem(c);
      final port = FakePort();
      await run(c, store, port);
      final today = port.scheduled.values.firstWhere(
        (n) => n.scheduledFor == DateTime.utc(2026, 11, 17, 8),
      );

      await c.markDone(c.reads.viewFor(item));
      final diff = await run(c, store, port);

      // Only today's is cancelled; the rest of the week stays as it was.
      expect(diff.toCancel.single.key, today.key);
      expect(diff.toSchedule, isEmpty);
      expect(port.scheduled.containsKey(today.id), isFalse);
      expect(times(port), week(from: 18));
    });

    test(
      'without permission nothing is scheduled, then it is once allowed',
      () async {
        final (c, store) = await setUp();
        await addMorningItem(c);
        final port = FakePort(allowed: false);

        await run(c, store, port);
        expect(port.scheduled, isEmpty);
        expect(await store.scheduled(), isEmpty);

        port.allowed = true;
        await run(c, store, port);
        expect(port.scheduled, hasLength(7));
        expect(await store.scheduled(), hasLength(7));
      },
    );

    test(
      'RM6 SH3 a reminder that has appeared stays until it is done',
      () async {
        var now = _t0;
        final (c, _) = await setUp(() => now);
        final item = await addMorningItem(c);
        final port = FakePort();
        await replan(c, port);
        final eight = DateTime.utc(2026, 11, 17, 8);

        now = DateTime.utc(2026, 11, 17, 8, 20);
        await c.addItem(
          name: 'Something else',
          schedule: item.versions.single.schedule,
        );
        final diff = await replan(c, port);
        expect(diff.toCancel, isEmpty);
        expect(times(port).first, eight);

        await c.markDone(c.reads.viewFor(item));
        await replan(c, port);
        expect(times(port).first, DateTime.utc(2026, 11, 18, 8));
      },
    );

    test('an archived item has its reminder cancelled', () async {
      final (c, store) = await setUp();
      final item = await addMorningItem(c);
      final port = FakePort();
      await run(c, store, port);

      await c.archive(item);
      await run(c, store, port);

      expect(port.scheduled, isEmpty);
      expect(await store.scheduled(), isEmpty);
    });
  });

  group('the Done payload (TX44)', () {
    test('survives a round trip, with or without a slot', () {
      final a = ReminderPayload(
        itemId: 'i1',
        occurrence: LocalDate(2026, 11, 17),
      );
      final b = ReminderPayload(
        itemId: 'i2',
        occurrence: LocalDate(2026, 12, 1),
        slot: 'morning',
      );
      for (final p in [a, b]) {
        final back = ReminderPayload.decode(p.encode())!;
        expect(back.itemId, p.itemId);
        expect(back.occurrence, p.occurrence);
        expect(back.slot, p.slot);
      }
    });

    test('text that is not ours reads as nothing', () {
      expect(ReminderPayload.decode(null), isNull);
      expect(ReminderPayload.decode('hello'), isNull);
      expect(ReminderPayload.decode('{"item":1}'), isNull);
    });
  });

  group('Done from a reminder (TX44)', () {
    test('writes the same entry a tap on Today would', () async {
      final (c, _) = await setUp();
      final item = await addMorningItem(c);
      final payload = ReminderPayload(
        itemId: item.id,
        occurrence: LocalDate(2026, 11, 17),
        slot: '08:00',
      );

      expect(await recordDone(c, payload), isTrue);

      expect(c.data.entries, hasLength(1));
      expect(c.data.entries.single.itemId, item.id);
      expect(c.reads.viewFor(item).isDue, isFalse);
    });

    test(
      'QS32 a reminder pressed the next morning does the day it was for',
      () async {
        var clock = DateTime.utc(2026, 11, 16, 7);
        final (c, _) = await setUp(() => clock);
        final item = await addMorningItem(c);
        clock = DateTime.utc(2026, 11, 17, 7); // Tuesday, before 08:00
        final monday = ReminderPayload(
          itemId: item.id,
          occurrence: LocalDate(2026, 11, 16),
          slot: '08:00',
        );

        expect(await recordDone(c, monday), isTrue);

        expect(c.data.entries.single.forPeriod, LocalDate(2026, 11, 16));
        expect(
          c.reads.viewFor(c.reads.itemById(item.id)!).isDue,
          isTrue,
        ); // Tuesday waits
      },
    );

    test(
      'QS32 an occurrence the item no longer has falls back to today',
      () async {
        final (c, _) = await setUp();
        final item = await addMorningItem(c);
        final old = ReminderPayload(
          itemId: item.id,
          occurrence: LocalDate(2026, 1, 1), // long gone
          slot: '08:00',
        );
        expect(await recordDone(c, old), isTrue);
        expect(c.reads.viewFor(c.reads.itemById(item.id)!).isDue, isFalse);
      },
    );

    test('an item that is gone writes nothing', () async {
      final (c, _) = await setUp();
      final payload = ReminderPayload(
        itemId: 'nope',
        occurrence: LocalDate(2026, 11, 17),
      );
      expect(await recordDone(c, payload), isFalse);
      expect(c.data.entries, isEmpty);
    });
  });

  group('after changes to an item that was already done today', () {
    test('Done then undo plans today\'s reminder again (E5)', () async {
      final (c, store) = await setUp();
      final item = await addMorningItem(c);
      final port = FakePort();
      final e = (await c.markDone(c.reads.viewFor(item)))!;
      await run(c, store, port);
      expect(times(port), week(from: 18));
      await c.undo(e);
      await run(c, store, port);

      expect(times(port), week());
    });

    test('moving the time keeps today\'s reminder at the new time', () async {
      // The edit comes a moment after the item was made, as it would on a
      // phone. With a frozen clock the two versions would tie on time and the
      // random id would pick the winner (versionInEffect).
      var clock = _t0;
      final (c, store) = await setUp(() => clock);
      final item = await addMorningItem(c);
      clock = _t0.add(const Duration(seconds: 5));
      final port = FakePort();
      await run(c, store, port);

      await c.updateItem(
        item,
        name: 'Meds',
        schedule: const Schedule(
          Weekdays({1, 2, 3, 4, 5, 6, 7}),
          slots: ['08:30'],
        ),
      );
      await run(c, store, port);

      // Every day moves to the new time, today's included.
      expect(times(port), week(minute: 30));
    });
  });

  group('editing an item whose reminder is showing (RM6)', () {
    const again = ReminderRepeat(everyMinutes: 30, times: 2);
    const days = Weekdays({1, 2, 3, 4, 5, 6, 7});
    late DateTime clock;
    late TendController c;
    late FakePort port;
    late Item item;

    /// 08:05: the 08:00 reminder has appeared, and repeats at 08:30 and 09:00.
    Future<void> showing() async {
      clock = _t0;
      (c, _) = await setUp(() => clock);
      port = FakePort();
      item = (await c.addItem(
        name: 'Meds',
        schedule: const Schedule(days, slots: ['08:00']),
        reminder: const ReminderChoice(repeat: again),
      ))!;
      await replan(c, port);
      clock = DateTime.utc(2026, 11, 17, 8, 5);
    }

    /// What is on the phone for today, the one showing included.
    List<DateTime> today() => [
      for (final n in port.scheduled.values)
        if (n.occurrenceKey == LocalDate(2026, 11, 17)) n.scheduledFor,
    ]..sort();

    final all = [
      DateTime.utc(2026, 11, 17, 8),
      DateTime.utc(2026, 11, 17, 8, 30),
      DateTime.utc(2026, 11, 17, 9),
    ];

    test('RM6 a change to something else keeps it and its repeats', () async {
      await showing();
      final rows = c.data.reminders;
      await c.updateItem(
        item,
        name: 'Meds',
        schedule: const Schedule(days, slots: ['08:00']),
        tracks: [
          const Track(
            id: 'main',
            measurement: Measurement(MeasureType.count),
            target: Target(Comparator.atLeast, 2),
            inputMethod: InputMethod.increment,
          ),
        ],
      );
      expect(c.data.versions, hasLength(2), reason: 'a new version');
      await replan(c, port);
      expect(today(), all);
      expect(c.data.reminders.single.id, rows.single.id);
      expect(c.data.reminders.single.updatedAt, rows.single.updatedAt);
    });

    test('RM6 a time added keeps the one that was there', () async {
      await showing();
      await c.updateItem(
        item,
        name: 'Meds',
        schedule: const Schedule(days, slots: ['08:00', '20:00']),
      );
      await replan(c, port);
      expect(today(), containsAll(all));
      expect(today(), contains(DateTime.utc(2026, 11, 17, 20)));
    });

    test('RM6 turning the reminder off still takes it away', () async {
      await showing();
      await c.updateItem(
        item,
        name: 'Meds',
        schedule: const Schedule(days, slots: ['08:00']),
        reminder: ReminderChoice.off,
      );
      await replan(c, port);
      expect(port.scheduled, isEmpty);
    });

    test('RM6 another repeat replaces it', () async {
      await showing();
      const hourly = ReminderRepeat(everyMinutes: 60, times: 1);
      await c.updateItem(
        item,
        name: 'Meds',
        schedule: const Schedule(days, slots: ['08:00']),
        reminder: const ReminderChoice(repeat: hourly),
      );
      expect(c.data.reminders.single.repeat, hourly);
    });
  });

  group('In 1 hour (RM3)', () {
    test('holds the reminder that just fired for an hour', () async {
      // 08:01: the 08:00 reminder has just fired.
      final at = DateTime.utc(2026, 11, 17, 8, 1);
      final (c, store) = await setUp(() => at);
      final item = await addMorningItem(c);
      final payload = ReminderPayload(
        itemId: item.id,
        occurrence: LocalDate(2026, 11, 17),
        slot: '08:00',
      );

      expect(await recordSnooze(c, payload), isTrue);
      final port = FakePort();
      await reconcileReminders(
        store: store,
        port: port,
        data: c.data,
        now: at,
        zones: const DeviceZones(),
      );

      // Back at 09:01 today, still not done, and tomorrow is untouched.
      expect(times(port).first, DateTime.utc(2026, 11, 17, 9, 1));
      expect(times(port)[1], DateTime.utc(2026, 11, 18, 8));
      expect(c.reads.viewFor(item).isDue, isTrue);
    });

    test(
      'X8 holds it for the snooze length in Settings, and says so',
      () async {
        final at = DateTime.utc(2026, 11, 17, 8, 1);
        final (c, store) = await setUp(() => at);
        await c.saveSettings(c.settings.copyWith(snoozeMinutes: 30));
        final item = await addMorningItem(c);
        final payload = ReminderPayload(
          itemId: item.id,
          occurrence: LocalDate(2026, 11, 17),
          slot: '08:00',
        );

        expect(await recordSnooze(c, payload), isTrue);
        final port = FakePort();
        await reconcileReminders(
          store: store,
          port: port,
          data: c.data,
          now: at,
          zones: const DeviceZones(),
        );
        expect(times(port).first, DateTime.utc(2026, 11, 17, 8, 31));
        expect(port.snoozeLabels.values.toSet(), {'In 30 min'});
      },
    );

    test('QS54 a reminder\'s own snooze wins over the setting', () async {
      final at = DateTime.utc(2026, 11, 17, 8, 1);
      final (c, store) = await setUp(() => at);
      final item = await addMorningItem(c);
      final r = c.data.reminders.single;
      final own = Reminder(
        id: r.id,
        itemId: r.itemId,
        rule: r.rule,
        repeat: r.repeat,
        snooze: const ReminderSnooze(minutes: 45),
        updatedAt: r.updatedAt,
      );
      await store.save(c.data.copyWith(reminders: [own]));
      await c.load();

      final payload = ReminderPayload(
        itemId: item.id,
        occurrence: LocalDate(2026, 11, 17),
        slot: '08:00',
        reminderId: r.id,
      );
      expect(ReminderPayload.decode(payload.encode())!.reminderId, r.id);
      expect(await recordSnooze(c, payload), isTrue);
      final port = FakePort();
      await reconcileReminders(
        store: store,
        port: port,
        data: c.data,
        now: at,
        zones: const DeviceZones(),
      );
      expect(times(port).first, DateTime.utc(2026, 11, 17, 8, 46));
      expect(port.snoozeLabels.values.toSet(), {'In 45 min'});
    });
  });

  group('responses while the app is open', () {
    NotificationResponse response(String? action, Item item) =>
        NotificationResponse(
          notificationResponseType: action == null
              ? NotificationResponseType.selectedNotification
              : NotificationResponseType.selectedNotificationAction,
          actionId: action,
          payload: ReminderPayload(
            itemId: item.id,
            occurrence: LocalDate(2026, 11, 17),
            slot: '08:00',
          ).encode(),
        );

    test('a tap on the reminder opens its item', () async {
      final (c, _) = await setUp();
      final item = await addMorningItem(c);
      final opened = <String>[];
      await handleResponseInApp(c, response(null, item), openItem: opened.add);
      expect(opened, [item.id]);
      expect(c.data.entries, isEmpty);
    });

    test('Done records it and opens nothing', () async {
      final (c, _) = await setUp();
      final item = await addMorningItem(c);
      final opened = <String>[];
      await handleResponseInApp(
        c,
        response(doneActionId, item),
        openItem: opened.add,
      );
      expect(opened, isEmpty);
      expect(c.data.entries.single.op, EntryOp.complete);
    });

    test('In 1 hour writes a snooze, which changes no result', () async {
      final (c, _) = await setUp();
      final item = await addMorningItem(c);
      await handleResponseInApp(
        c,
        response(snoozeActionId, item),
        openItem: (_) {},
      );
      expect(c.data.entries.single.op, EntryOp.snooze);
      expect(c.reads.viewFor(item).isDue, isTrue);
    });
  });
}
