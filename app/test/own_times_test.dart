// Times of day that differ by weekday or by line, from the screen to
// reminders and Today (docs/tend-variations.md, group C).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/item_draft.dart';
import 'package:tend/ui/screens/varies_screen.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

Finder key(String k) => find.byKey(ValueKey(k));

/// Gym every day at 7:00, not yet different on any day.
ItemDraft gym(LocalDate today, {List<String> slots = const ['07:00']}) =>
    ItemDraft(today: today, name: 'Gym')
      ..when = When(Every(1, EveryUnit.day, today))
      ..slots = slots;

Future<Item> save(TendController c, ItemDraft d) async => (await c.addItem(
  name: d.name,
  schedule: d.schedule,
  tracks: d.tracks,
  policy: d.policy,
))!;

void main() {
  Future<void> open(
    WidgetTester tester,
    ItemDraft draft, {
    Size size = const Size(400, 1400),
    double text = 1,
  }) async {
    await pumpApp(tester);
    phoneSize(tester, size);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    Navigator.of(
      tester.element(find.byType(Scaffold).first),
    ).push(MaterialPageRoute<void>(builder: (_) => VariesScreen(draft: draft)));
    await tester.pumpAndSettle();
  }

  final tuesday = LocalDate(2026, 11, 17);

  testWidgets('VR9 a day gets its own time, and gives it back', (tester) async {
    final d = gym(tuesday);
    await open(tester, d);
    await tapKey(tester, 'varies-weekday');
    await tapKey(tester, 'day-6');
    expect(find.text('Same time as other days'), findsOneWidget);
    await tapKey(tester, 'day-time');
    // Only the time is asked: the reminder is the item's.
    expect(find.text('Saturday'), findsOneWidget);
    expect(key('remind-switch'), findsNothing);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byTooltip('Remove this time').hitTestable().first);
      await tester.pumpAndSettle();
      if (find.byTooltip('Remove this time').evaluate().isEmpty) break;
    }
    await tapKey(tester, 'part-evening');
    await tapKey(tester, 'use-time');
    expect(d.ownTimes, {
      6: ['evening'],
    });
    expect(d.differs(6), isTrue);
    expect(find.text('Evening'), findsOneWidget);
    await tapKey(tester, 'day-6');
    expect(find.text('Sat: evening'), findsOneWidget);

    await tapKey(tester, 'day-6');
    await tapKey(tester, 'day-time-clear');
    expect(d.schedule.variations, isNull);
  });

  testWidgets('VR9 a line gets its own time; not on "3 times a week"', (
    tester,
  ) async {
    final d = gym(tuesday)..varies = VariesBy.list;
    d.lines[0].name = 'Deep';
    d.lines[1].name = 'Quick';
    await open(tester, d);
    await tapKey(tester, 'line-1-time');
    expect(find.text('Deep'), findsOneWidget);
    await tapKey(tester, 'later-07:00');
    await tapKey(tester, 'use-time');
    expect(d.savedLines[0].slots, ['07:15']);
    expect(d.savedLines[1].slots, isNull);
    d.edit((d) => d.when = const When(PeriodQuota(QuotaPeriod.week), times: 3));
    await tester.pumpAndSettle();
    expect(key('line-1-time'), findsNothing);
    expect(d.schedule.variesTimes, isFalse);
    expect(d.schedule.variations!.lines, hasLength(2));
  });

  testWidgets('fits a small phone at the largest text', (tester) async {
    final d = gym(tuesday)..setTimesOn(6, ['10:00']);
    await open(tester, d, size: const Size(320, 640), text: 2);
    for (final k in ['day-6', 'day-time-clear']) {
      await tester.scrollUntilVisible(
        key(k),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(key(k));
      await tester.pumpAndSettle();
      if (k == 'day-6') await tapKey(tester, k);
    }
    expect(tester.takeException(), isNull);
  });

  group('the draft', () {
    test('VR9 keeps the times through an edit of something else', () async {
      final c = await make();
      final item = await save(c, gym(c.today)..setTimesOn(6, ['10:00']));
      final d = ItemDraft.of(
        item,
        today: c.today,
        reminder: c.reads.reminderChoiceFor(item),
        view: c.reads.viewFor(item),
      );
      expect(d.ownTimes, {
        6: ['10:00'],
      });
      expect(d.variesByDay, isTrue);
      expect(d.schedule, item.versions.single.schedule);
    });

    test('the usual time is no time of its own', () {
      final d = gym(tuesday)..setTimesOn(6, ['07:00']);
      expect(d.schedule.variations, isNull);
      d.setTimesOn(6, ['10:00']);
      d.slots = ['10:00'];
      expect(d.ownTimes, isEmpty);
    });

    test('VR9 twice a day and once on Saturday is ticked per time', () {
      final d = gym(tuesday, slots: ['08:00', '20:00'])
        ..setTimesOn(6, ['10:00']);
      expect(d.tracks.single.target!.value, 2);
      expect(d.tracks.single.target!.dayOverrides, {6: 1});
      expect(d.policy.slotEvaluation, SlotEvaluation.perSlot);
      expect(d.hasAmounts, isFalse);
      // The other way round too.
      final once = gym(tuesday)..setTimesOn(6, ['08:00', '20:00']);
      expect(once.tracks.single.target!.dayOverrides, {6: 2});
      expect(once.policy.slotEvaluation, SlotEvaluation.perSlot);
      expect(gym(tuesday).tracks.single.measurement.type, MeasureType.boolean);
    });
  });

  test('VR10 reminders are made and planned at each day’s time', () async {
    // Friday 20 Nov 2026, 06:00.
    final c = await make(clock: () => DateTime.utc(2026, 11, 20, 6));
    await save(c, gym(c.today)..setTimesOn(6, ['10:00']));
    final plan = planReminders(
      items: c.items,
      entries: const [],
      reminders: c.data.reminders,
      now: c.now,
      horizon: const Duration(days: 2),
      zones: c.zones,
    );
    expect(
      [
        for (final p in plan.notifications)
          reminderLine(p.schedule, clock: p.clock),
      ],
      ['Every day · 7:00 am', 'Every day · 10:00 am'],
    );
  });

  test('VR9 logging a past day does all its times', () async {
    var now = DateTime.utc(2026, 11, 20, 6);
    final c = await make(clock: () => now);
    final item = await save(
      c,
      gym(c.today, slots: ['08:00', '20:00'])..setTimesOn(6, ['10:00']),
    );
    now = DateTime.utc(2026, 11, 21, 12); // Saturday
    await c.load();
    ItemView view() => c.reads.viewFor(c.reads.itemById(item.id)!);
    expect(countedTrack(view()), isNull);
    await c.markDoneOn(view(), LocalDate(2026, 11, 20));
    expect(
      view().periods.first.result.progress,
      view().periods.first.result.target,
    );
    await c.markDone(view());
    expect(view().isDue, isFalse);
  });

  test('the words: days at the same time are said together', () {
    Schedule at(Map<int, List<String>> times, {List<String>? usual}) =>
        Schedule(
          Every(1, EveryUnit.day, tuesday),
          slots: usual ?? ['07:00'],
          variations: Variations.byWeekday(const {}, times: times),
        );
    final weekend = at({
      6: ['10:00'],
      7: ['10:00'],
    });
    expect(timesLine(weekend), '7:00 am, 10:00 am on Sat and Sun');
    expect(changesWord(weekend, null), '10:00 am on Sat and Sun');
    expect(timesLine(weekend, h24: true), '07:00, 10:00 on Sat and Sun');
    expect(timesLine(at({6: []})), '7:00 am, anytime on Sat');
    expect(
      timesLine(
        at({
          1: ['08:00'],
          2: ['09:00'],
          3: ['10:00'],
        }),
      ),
      '7:00 am, different times on some days',
    );
    final list = Schedule(
      Every(1, EveryUnit.day, tuesday),
      slots: const ['18:00'],
      variations: Variations.list(const [
        VariationLine('a', 'Deep', ['09:00']),
        VariationLine('b', 'Quick'),
      ], start: ListStart(tuesday, 'a')),
    );
    expect(timesLine(list), '9:00 am or 6:00 pm');
    expect(changesWord(list, null), 'Deep, then Quick · 9:00 am or 6:00 pm');
  });

  testWidgets('VR9 the item page says the times', (tester) async {
    final c = await pumpApp(tester, clock: () => DateTime.utc(2026, 11, 20, 6));
    final item = await save(c, gym(c.today)..setTimesOn(6, ['10:00']));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'every-${item.id}');
    expect(find.text('Every day · 7:00 am, 10:00 am on Sat'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Coming up'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('10:00 am'), findsWidgets);
  });
}
