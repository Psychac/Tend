import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/data/sqlite_store.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend/sync/push.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:tend_domain/tend_domain.dart';

import 'reminders_test.dart' show FakePort, times, week;

/// A push with the app closed (v0.3 step 11, TX45), between two phones: each
/// with the app's own database and the real sync engine, over the in-memory
/// server. Only Firebase and Android's notifications are stood in for.

/// Tuesday 17 Nov 2026, 07:00 UTC: today's 08:00 reminder is still ahead.
final _t0 = DateTime.utc(2026, 11, 17, 7);
var _now = _t0;

const _me = 'u1';
const _sam = 'u2';

class Phone {
  Phone._(this.user, this.store, this.engine);

  final String user;
  final SqliteStore store;
  final SyncEngine engine;
  final port = FakePort();
  final shown = <String>[];

  /// Fails to show a line, as Android may.
  bool showFails = false;

  static Future<Phone> open(FakeSyncServer server, String user) async {
    final dir = await Directory.systemTemp.createTemp('tend_push_');
    final store = await SqliteStore.open(folder: dir.path, clock: () => _now);
    await store.moveToAccount(user);
    final engine = SyncEngine(
      store.database,
      server.as(user),
      owner: 'phone-$user',
      clock: () => _now,
    );
    addTearDown(() async {
      await engine.dispose();
      await store.close();
      await dir.delete(recursive: true);
    });
    return Phone._(user, store, engine);
  }

  /// The app starting afresh over the phone's database.
  Future<TendController> start() async {
    final c = TendController(
      store: store,
      timezone: 'UTC',
      clock: () => _now,
      userId: user,
    );
    await c.load();
    return c;
  }

  /// A push arriving with the app closed.
  Future<void> push() async => pushRound(
    await start(),
    me: user,
    loadSocial: store.loadSocial,
    sync: engine.sync,
    port: port,
    show: (_, text) async {
      if (showFails) throw StateError('cannot show');
      shown.add(text);
    },
    trace: (_) {},
  );
}

void main() {
  late FakeSyncServer server;
  late Phone mine;
  late Phone sams;

  setUp(() async {
    _now = _t0;
    server = FakeSyncServer(clock: () => _now)
      ..setProfile(_me, 'Asha')
      ..setProfile(_sam, 'Sam');
    mine = await Phone.open(server, _me);
    sams = await Phone.open(server, _sam);
  });

  Future<Item> morning(TendController c, String name) async => (await c.addItem(
    name: name,
    schedule: const Schedule(Weekdays({1, 2, 3, 4, 5, 6, 7}), slots: ['08:00']),
  ))!;

  /// "Bins" at 08:00 every day, shared with Sam, on both phones, with my
  /// reminders for the week set.
  Future<Item> shareBins() async {
    final c = await mine.start();
    final bins = await morning(c, 'Bins');
    await mine.engine.sync();
    server.acceptInvite(_sam, server.createInvite(_me, bins.id, 'shared'));
    await mine.engine.sync();
    await sams.engine.sync();
    await replan(await mine.start(), mine.port);
    expect(times(mine.port), week());
    return bins;
  }

  /// Sam marks [item] done and it uploads.
  Future<(TendController, Entry)> samDoes(Item item) async {
    final c = await sams.start();
    final e = await c.markDone(c.reads.viewFor(c.reads.itemById(item.id)!));
    await sams.engine.sync();
    return (c, e!);
  }

  test('RM2 TX45 Sam\'s done on a Shared item clears my reminder for today, '
      'and says nothing', () async {
    final bins = await shareBins();
    await samDoes(bins);
    await mine.push();
    // Tomorrow's and the rest stay.
    expect(times(mine.port), week(from: 18));
    expect(mine.shown, isEmpty);
  });

  test('RM6 with my reminders already on the phone, Sam\'s done takes away '
      'that one only', () async {
    final bins = await shareBins();
    final c = await mine.start();
    await morning(c, 'Meds');
    await replan(c, mine.port);
    _now = _t0.add(const Duration(minutes: 80)); // 08:20, both have appeared
    await samDoes(bins);
    await mine.push();
    final today = [
      for (final n in mine.port.scheduled.values)
        if (n.scheduledFor.day == 17) n.title,
    ];
    expect(today, ['Meds']);
  });

  test('L2c TX45 Sam pausing a Shared item stops my reminders, and I can '
      'resume it for both', () async {
    final bins = await shareBins();
    final sam = await sams.start();
    await sam.pause(sam.reads.itemById(bins.id)!);
    await sams.engine.sync();
    await mine.push();
    expect(times(mine.port), isEmpty);
    expect(mine.shown, isEmpty);

    final c = await mine.start();
    expect(c.reads.isPaused(c.reads.itemById(bins.id)!), isTrue);
    await c.resume(c.reads.itemById(bins.id)!);
    await mine.engine.sync();
    await replan(await mine.start(), mine.port);
    expect(times(mine.port), week());
    await sams.push();
    final after = await sams.start();
    expect(after.reads.isPaused(after.reads.itemById(bins.id)!), isFalse);
    expect(times(sams.port), week());
  });

  test('Sam undoing it brings my reminder back', () async {
    final bins = await shareBins();
    final (c, e) = await samDoes(bins);
    await mine.push();
    await c.undo(e);
    await sams.engine.sync();
    await mine.push();
    expect(times(mine.port), week());
    expect(mine.shown, isEmpty);
  });

  /// "Gym" done together with Sam, each with their own copy.
  Future<Item> pairGym() async {
    final my = await morning(await mine.start(), 'Gym');
    final his = await morning(await sams.start(), 'Gym');
    await mine.engine.sync();
    await sams.engine.sync();
    server.acceptInvite(
      _sam,
      server.createInvite(_me, my.id, 'together'),
      itemId: his.id,
    );
    await mine.engine.sync();
    await sams.engine.sync();
    await replan(await mine.start(), mine.port);
    return his;
  }

  test('TX45 a Together partner\'s done is still said, and my own reminder '
      'stays', () async {
    final his = await pairGym();
    await samDoes(his);
    await mine.push();
    expect(mine.shown, ['Sam did Gym']);
    expect(times(mine.port), week());
  });

  test('a line that cannot be shown leaves no reminder behind', () async {
    final bins = await shareBins();
    final his = await pairGym();
    expect(mine.port.scheduled, hasLength(14));
    mine.showFails = true;
    await samDoes(bins);
    await samDoes(his);
    await expectLater(mine.push(), throwsStateError);
    expect(mine.port.scheduled, hasLength(13));
  });
}
