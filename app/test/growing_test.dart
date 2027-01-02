// Offers to change a target on the item page (domain spec DV4a and DV4c, UX
// spec 3.4).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/item_draft.dart';
import 'package:tend/ui/screens/item_detail_screen.dart';
import 'package:tend/ui/screens/settings_screen.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'limits_test.dart' show Stage, key, tapText;
import 'support/fixtures.dart';

/// A run every day, done in full on the 21 days up to 17 Nov.
Future<Item> addRun(Stage s, WidgetTester tester, {Track? track}) async {
  final item = (await s.c.addItem(
    name: 'Run',
    schedule: Schedule(Every(1, EveryUnit.day, s.c.today)),
    tracks: [track ?? amountTrack(5, 'km')],
  ))!;
  await s.today(tester);
  for (var i = 20; i >= 0; i--) {
    await s.c.markDoneOn(
      s.c.reads.viewFor(item),
      s.c.today.addDays(-i),
      amount: 10,
    );
  }
  await tester.pumpAndSettle();
  return item;
}

Future<void> openPage(WidgetTester tester, Widget page) async {
  Navigator.of(tester.element(find.text('You')))
      .push(MaterialPageRoute<void>(builder: (_) => page));
  await tester.pumpAndSettle();
}

/// Water every day, 8 glasses; mostly 6 of them on the 5 days up to 16 Nov
/// and 6 so far today.
Future<Item> addWater(Stage s, WidgetTester tester) async {
  final item = (await s.c.addItem(
    name: 'Water',
    schedule: Schedule(Every(1, EveryUnit.day, s.c.today)),
    tracks: [countTrack(8, unit: 'glasses')],
  ))!;
  await s.today(tester);
  for (final (i, n) in [6, 6, 8, 6, 8, 6].indexed) {
    await s.c.markDoneOn(
      s.c.reads.viewFor(item),
      s.c.today.addDays(i - 5),
      amount: n,
    );
  }
  await tester.pumpAndSettle();
  return item;
}

num targetOf(TendController c, Item item) {
  final it = c.reads.itemById(item.id)!;
  return mainTrack(editedVersion(it, c.today))!.target!.value;
}

void main() {
  testWidgets('DV4a Go up, from tomorrow, with Undo', (tester) async {
    final s = Stage();
    await s.start(tester, ago: 20);
    final item = await addRun(s, tester);
    await openPage(tester, ItemDetailScreen(itemId: item.id));
    expect(find.text('21 in a row. Go up a little?'), findsOneWidget);
    expect(find.text('5 km → 6 km'), findsOneWidget);
    await tapKey(tester, 'target-yes');
    expect(key('target-card'), findsNothing);
    expect(key('waiting-line'), findsOneWidget);
    expect(find.text('From tomorrow: 6 km'), findsNWidgets(2));
    expect(targetOf(s.c, item), 6);
    // Today stays done.
    expect(s.c.reads.viewFor(s.c.reads.itemById(item.id)!).isDue, isFalse);

    await tapText(tester, 'Undo');
    expect(targetOf(s.c, item), 5);
    expect(key('waiting-line'), findsNothing);
    expect(key('target-card'), findsOneWidget);
  });

  testWidgets('DV4a Not now puts it away, with Undo', (tester) async {
    final s = Stage();
    await s.start(tester, ago: 20);
    final item = await addRun(s, tester);
    await openPage(tester, ItemDetailScreen(itemId: item.id));
    await tapKey(tester, 'target-not-now');
    expect(key('target-card'), findsNothing);
    expect(targetOf(s.c, item), 5);
    await tapText(tester, 'Undo');
    expect(key('target-card'), findsOneWidget);
  });

  testWidgets('DV4a Adjust: each day’s own, and "Don’t ask again"', (
    tester,
  ) async {
    final s = Stage();
    await s.start(tester, ago: 20);
    final item = await addRun(
      s,
      tester,
      track: amountTrack(5, 'km', byDay: {DateTime.saturday: 10}),
    );
    await openPage(tester, ItemDetailScreen(itemId: item.id));
    expect(find.text('Other days: 5 km → 6 km'), findsOneWidget);
    expect(find.text('Saturday: 10 km → 11 km'), findsOneWidget);
    await tapKey(tester, 'target-adjust');
    expect(find.text('Now 10 km'), findsOneWidget);
    await tapKey(tester, 'target-1-more');
    await tapKey(tester, 'target-0-less');
    await tapKey(tester, 'target-save');
    final now = mainTrack(
      editedVersion(s.c.reads.itemById(item.id)!, s.c.today),
    )!.target!;
    expect(now.value, 5);
    expect(now.dayOverrides, {DateTime.saturday: 12});

    await tapText(tester, 'Undo');
    await tapKey(tester, 'target-adjust');
    await tapKey(tester, 'target-never');
    expect(key('target-card'), findsNothing);
    expect(s.c.settings.raiseNotNow[item.id], UserSettings.neverAsk);
  });

  testWidgets('DV4c an easier target, from today, with Undo', (tester) async {
    final s = Stage();
    await s.start(tester, ago: 5);
    final item = await addWater(s, tester);
    await openPage(tester, ItemDetailScreen(itemId: item.id));
    expect(find.text('Make this a little easier?'), findsOneWidget);
    expect(find.text('8 glasses → 6 glasses'), findsOneWidget);
    await tapKey(tester, 'target-yes');
    expect(key('target-card'), findsNothing);
    expect(find.text('From today: 6 glasses'), findsOneWidget);
    expect(targetOf(s.c, item), 6);
    // Six today is enough now.
    expect(s.c.reads.viewFor(s.c.reads.itemById(item.id)!).isDue, isFalse);

    await tapText(tester, 'Undo');
    expect(targetOf(s.c, item), 8);
    expect(key('target-card'), findsOneWidget);
  });

  testWidgets('DV4c Not now, and "Don’t ask again", leave going up alone', (
    tester,
  ) async {
    final s = Stage();
    await s.start(tester, ago: 5);
    final item = await addWater(s, tester);
    await openPage(tester, ItemDetailScreen(itemId: item.id));
    await tapKey(tester, 'target-not-now');
    expect(key('target-card'), findsNothing);
    expect(targetOf(s.c, item), 8);
    await tapText(tester, 'Undo');
    await tapKey(tester, 'target-adjust');
    await tapKey(tester, 'target-never');
    expect(key('target-card'), findsNothing);
    expect(s.c.settings.shrinkNotNow[item.id], UserSettings.neverAsk);
    expect(s.c.settings.raiseNotNow, isEmpty);
  });

  testWidgets('DV4b Never in Settings', (tester) async {
    final s = Stage();
    await s.start(tester, ago: 20);
    final item = await addRun(s, tester);
    await openPage(tester, const MoreSettingsScreen());
    await tester.scrollUntilVisible(
      key('raise-0'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(key('raise-0'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'raise-0');
    expect(s.c.settings.suggestRaiseAfter, 0);
    Navigator.of(tester.element(find.byType(MoreSettingsScreen))).pop();
    await tester.pumpAndSettle();
    await openPage(tester, ItemDetailScreen(itemId: item.id));
    expect(key('target-card'), findsNothing);
  });

  test(
    'V3 an edit while a change waits shows it, and can take it back',
    () async {
      var now = t0;
      final c = await make(
        clock: () => now = now.add(const Duration(seconds: 1)),
      );
      final item = (await c.addItem(
        name: 'Gym',
        schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [quotaTrack(3)],
      ))!;
      Future<void> times(int n) => c.updateItem(
        c.reads.itemById(item.id)!,
        name: 'Gym',
        schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [quotaTrack(n)],
      );
      await times(4); // from next week
      final it = c.reads.itemById(item.id)!;
      expect(ItemDraft.of(it, today: c.today, reminder: null).when.times, 4);
      expect(waitingLine(c.reads.viewFor(it)), 'From Mon: 4 times a week');
      await times(3);
      expect(targetOf(c, item), 3);
      expect(waitingLine(c.reads.viewFor(c.reads.itemById(item.id)!)), isNull);
    },
  );

  test('words', () {
    const week = Schedule(PeriodQuota(QuotaPeriod.week));
    RaiseOffer up(int n) => RaiseOffer(
      inARow: n,
      from: quotaTrack(3),
      to: quotaTrack(4),
      startsOn: d('2026-11-23'),
    );
    expect(
      offerQuestion(up(6), week.rule),
      '6 weeks in a row. Go up a little?',
    );
    expect(
      offerQuestion(up(21), const Weekdays({1, 3})),
      '21 in a row. Go up a little?',
    );
    expect(offerLines(quotaTrack(3), quotaTrack(4), week), [
      '3 times a week → 4 times a week',
    ]);
    final day = Schedule(Every(1, EveryUnit.day, d('2026-11-01')));
    expect(offerLines(minutesTrack(20), minutesTrack(25), day), [
      '20 min → 25 min',
    ]);
  });
}
