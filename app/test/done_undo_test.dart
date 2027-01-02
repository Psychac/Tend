// A tap is never lost, counted twice or left without its Undo, however slow
// the phone's storage is (RV3 to RV6 in the fix list).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

/// A store that takes a while, as a phone's does.
class SlowStore extends MemoryStore {
  Duration write = Duration.zero;
  Duration others_ = Duration.zero;

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    if (write > Duration.zero) await Future<void>.delayed(write);
    await super.save(data, base: base);
  }

  @override
  Future<void> appendEntries(List<Entry> entries, TendBackup next) async {
    if (write > Duration.zero) await Future<void>.delayed(write);
    await super.appendEntries(entries, next);
  }

  @override
  Future<List<Entry>> othersEntries() async {
    if (others_ > Duration.zero) await Future<void>.delayed(others_);
    return super.othersEntries();
  }
}

/// The app with "Read" and "Walk", its writes taking 60 ms from here on.
Future<TendController> slowApp(WidgetTester tester) async {
  final store = SlowStore();
  final before = await make(store: store);
  await before.addFromPreset(preset('read'));
  await before.addFromPreset(preset('walk'));
  final c = await pumpApp(tester, store: store);
  store.write = const Duration(milliseconds: 60);
  return c;
}

/// Frames, as on a phone, until a 60 ms write is long over.
Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('RV4 a Done shows, and can go, however long the save takes', () {
    testWidgets('after Done', (tester) async {
      final c = await slowApp(tester);
      await tester.tap(circleOf('Walk'));
      await frames(tester);
      expect(c.data.entries, hasLength(1));
      expect(find.bySemanticsLabel('Undo Walk'), findsOneWidget);
    });

    testWidgets('after taking a Done back', (tester) async {
      final c = await slowApp(tester);
      await tester.tap(circleOf('Walk'));
      await frames(tester);
      await tester.tap(circleOf('Walk'));
      await frames(tester);
      expect(c.data.entries, hasLength(2));
      expect(find.bySemanticsLabel('Mark done: Walk'), findsOneWidget);
    });

    testWidgets('after Skip and Pause', (tester) async {
      await slowApp(tester);
      for (final (name, action) in [('Walk', 'skip'), ('Read', 'pause')]) {
        await tester.longPress(find.text(name).first);
        await tester.pumpAndSettle();
        if (action == 'pause') {
          await tester.tap(find.byKey(const ValueKey('action-open')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('item-menu')));
          await tester.pumpAndSettle();
        }
        final row = find.byKey(
          ValueKey(action == 'pause' ? 'menu-pause' : 'action-$action'),
        );
        await tester.ensureVisible(row);
        await tester.tap(row);
        if (action == 'pause') {
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('pause-confirm')));
        }
        await frames(tester);
        expect(find.text('Undo'), findsOneWidget, reason: action);
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
            .clearSnackBars();
        await tester.pumpAndSettle();
      }
    });
  });

  test('RV5 QS67 a tap while the data is read again stays', () async {
    final store = SlowStore();
    final c = await make(store: store);
    final item = await c.addFromPreset(preset('water'));
    store.others_ = const Duration(milliseconds: 20);
    final loading = c.load();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await c.markDone(c.reads.viewFor(item));
    await loading;
    expect(c.data.entries, hasLength(1));
    expect((await store.load()).entries, hasLength(1));
  });

  group('RV6 taking back an earlier day, then Undo', () {
    test('E5 AV7 it is on that day again, not today', () async {
      var now = t0.subtract(const Duration(days: 20));
      final c = await make(
        clock: () => now = now.add(const Duration(seconds: 1)),
      );
      final item = (await c.addItem(
        name: 'Smoking',
        schedule: Schedule(Every(1, EveryUnit.day, c.today)),
        tracks: [stopTrack()],
        policy: const Policy(behaviour: Behaviour.avoidLimit),
      ))!;
      now = t0;
      c.refresh();
      ItemView view() => c.reads.viewFor(c.reads.itemById(item.id)!);
      final day = c.today.addDays(-3);
      final slip = (await c.markDoneOn(view(), day))!;
      await c.undo(slip);
      expect(useDays(view()), isEmpty);
      await c.redo(slip);
      expect(useDays(view()), {day});
    });

    test('E12 with its amount and note', () async {
      final c = await make(clock: () => t0);
      final item = await c.addFromPreset(preset('water'));
      ItemView view() => c.reads.viewFor(c.reads.itemById(item.id)!);
      final entry = (await c.markDone(view(), amount: 3, note: 'x'))!;
      await c.undo(entry);
      final again = (await c.redo(entry))!;
      expect((again.amount, again.note), (3, 'x'));
    });
  });

  group('RV3 E8 TX32 a reminder or widget Done counts once', () {
    late TendController c;
    late Item item;
    ItemView view() => c.reads.viewFor(c.reads.itemById(item.id)!);
    ReminderPayload at(String? slot) => ReminderPayload(
      itemId: item.id,
      occurrence: c.today,
      reminderId: 'r',
      slot: slot,
    );

    Future<void> meds(List<String> slots) async {
      var now = t0;
      c = await make(clock: () => now = now.add(const Duration(seconds: 5)));
      item = (await c.addItem(
        name: 'Meds',
        schedule: Schedule(Every(1, EveryUnit.day, c.today), slots: slots),
        tracks: slots.length < 2 ? null : [perSlotTrack(slots.length)],
      ))!;
    }

    test('the same time of day twice leaves the other to do', () async {
      await meds(['08:00', '20:00']);
      expect(await recordDone(c, at('08:00')), isTrue);
      expect(await recordDone(c, at('08:00')), isFalse);
      expect(view().openSlots, ['20:00']);
      expect(await recordDone(c, at('20:00')), isTrue);
      expect(view().isDue, isFalse);
    });

    test('Done, Undo, Done again works', () async {
      await meds(['08:00', '20:00']);
      await recordDone(c, at('08:00'));
      await c.undo(c.data.entries.single);
      expect(await recordDone(c, at('08:00')), isTrue);
      expect(view().openSlots, ['20:00']);
    });

    test('once a day is done once', () async {
      await meds([]);
      expect(await recordDone(c, at(null)), isTrue);
      expect(await recordDone(c, at(null)), isFalse);
    });
  });
}
