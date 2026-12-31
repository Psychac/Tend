import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/data/sqlite_store.dart';
import 'package:tend/platform/background.dart';
import 'package:tend/platform/isolates.dart';
import 'package:tend/platform/notifications.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend_domain/tend_domain.dart';

import 'reminders_test.dart' show FakePort;
import 'support/fixtures.dart';

/// Buttons pressed on reminders, each handled as Android does it: by a
/// controller of its own over the phone's database.

/// Tuesday 17 Nov 2026, 08:05 UTC: the 08:00 reminders have just appeared.
final _now = DateTime.utc(2026, 11, 17, 8, 5);

/// Another isolate that holds the job's name and never lets go.
Future<void> _holdForever(SendPort ready) async {
  IsolateNameServer.registerPortWithName(
    ReceivePort().sendPort,
    'tend/background-job',
  );
  ready.send(null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late TendController app;
  late FakePort port;

  Future<TendController> open() async {
    final store = await SqliteStore.open(folder: dir.path);
    addTearDown(store.close);
    return make(store: store, clock: () => _now);
  }

  Future<Item> add(String name) async => (await app.addItem(
    name: name,
    schedule: Schedule(
      Every(1, EveryUnit.day, LocalDate(2026, 11, 17)),
      slots: const ['08:00'],
    ),
    reminder: const ReminderChoice(
      repeat: ReminderRepeat(everyMinutes: 30, times: 2),
    ),
  ))!;

  ReminderPayload payloadOf(Item item) => ReminderPayload(
    itemId: item.id,
    occurrence: LocalDate(2026, 11, 17),
    slot: '08:00',
    reminderId: app.data.reminders.firstWhere((r) => r.itemId == item.id).id,
  );

  /// What is still to come today for [item], as Android has it.
  List<DateTime> today(Item item) => [
    for (final n in port.scheduled.values)
      if (n.itemId == item.id && n.occurrenceKey == LocalDate(2026, 11, 17))
        n.scheduledFor,
  ]..sort();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tend_jobs_');
    addTearDown(() => dir.delete(recursive: true));
    port = FakePort();
    app = await open();
  });

  group('two buttons pressed close together (RM2, RM3)', () {
    for (final doneFirst in [true, false]) {
      test('RM2 RM3 Done on one and snooze on another both hold, '
          '${doneFirst ? 'Done' : 'the snooze'} first', () async {
        final meds = await add('Meds');
        final walk = await add('Walk');
        // Both read the database before either has written.
        final (a, b) = (await open(), await open());
        await replan(app, port);

        Future<void> done() =>
            recordPress(a, doneActionId, payloadOf(meds), port: port);
        Future<void> snooze() =>
            recordPress(b, snoozeActionId, payloadOf(walk), port: port);
        // The second still holds what it read before the first wrote.
        for (final press in doneFirst ? [done, snooze] : [snooze, done]) {
          await press();
        }

        expect(today(meds), isEmpty, reason: 'done, so no repeats');
        expect(
          today(walk).first,
          _now.add(const Duration(hours: 1)),
          reason: 'snoozed for an hour',
        );
      });
    }

    test('RM2 the same Done pressed on a reminder and its repeat counts '
        'once', () async {
      final meds = await add('Meds');
      final (a, b) = (await open(), await open());
      await Future.wait([
        for (final c in [a, b])
          recordPress(c, doneActionId, payloadOf(meds), port: port),
      ]);
      await app.load();
      expect(app.data.entries, hasLength(1));
    });
  });

  test('a database that could not be read cancels no reminder', () async {
    await add('Meds');
    await replan(app, port);
    final before = {...port.scheduled};
    final broken = TendController(
      store: _Unreadable(app.store as SqliteStore),
      timezone: 'UTC',
      clock: () => _now,
    );
    await replanAndRepublish(broken, port: port);
    expect(port.scheduled, before);
  });

  group('one background job at a time (RV14)', () {
    test('jobs never overlap, and one that fails lets the next run', () async {
      var running = 0;
      Future<void> job({bool fails = false}) => oneAtATime(() async {
        expect(++running, 1);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        running--;
        if (fails) throw StateError('no');
      });
      final failing = expectLater(job(fails: true), throwsStateError);
      await Future.wait([failing, job(), job()]);
    });

    test('a holder in an isolate that was ended is not waited for '
        'forever', () async {
      final ready = ReceivePort();
      final isolate = await Isolate.spawn(_holdForever, ready.sendPort);
      await ready.first;
      isolate.kill(priority: Isolate.immediate);

      final ran = await oneAtATime(
        () async => true,
        patience: const Duration(milliseconds: 100),
      );
      expect(ran, isTrue);
      expect(IsolateNameServer.lookupPortByName('tend/background-job'), isNull);
    });
  });

  test('TX44 Done on a reminder shows in the open app at once', () async {
    final meds = await add('Meds');
    expect(app.reads.viewFor(meds).isDue, isTrue);
    final reread = <Future<void>>[];
    final stop = hearBackgroundJobs(() => reread.add(app.resumed()));
    addTearDown(stop);

    await recordPress(await open(), doneActionId, payloadOf(meds), port: port);
    // What runInBackground does last.
    tellOpenApp();
    await pumpEventQueue();
    await Future.wait(reread);

    expect(reread, hasLength(1));
    expect(app.reads.viewFor(meds).isDue, isFalse);
  });

  test('TX44 with the app closed there is nobody to tell', () async {
    var heard = 0;
    hearBackgroundJobs(() => heard++)();
    tellOpenApp();
    await pumpEventQueue();
    expect(heard, 0);
  });

  test('TX44 every background job tells the open app when it ends', () async {
    // It cannot open the phone's database here; it says so even then.
    var heard = 0;
    final stop = hearBackgroundJobs(() => heard++);
    addTearDown(stop);
    await runInBackground('test', (_, _, _) async {});
    await pumpEventQueue();
    expect(heard, 1);
  });
}

/// The phone's database when reading it fails, its reminder record intact.
class _Unreadable implements SqliteStore {
  _Unreadable(this._store);
  final SqliteStore _store;

  @override
  Future<TendBackup> load() async => throw StateError('unreadable');

  @override
  Future<List<ScheduledNotification>> scheduled() => _store.scheduled();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
