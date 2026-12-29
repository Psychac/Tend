// "It alternates": a list from the add screen through to Today, reminders,
// Everything and the item page (docs/tend-variations.md).

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/item_draft.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend/ui/screens/item_detail_screen.dart';
import 'package:tend/ui/screens/today_screen.dart';
import 'package:tend/ui/screens/varies_screen.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

Finder key(String k) => find.byKey(ValueKey(k));

ItemDraft draftOf(
  LocalDate today,
  List<(String, num)> lines, {
  ScheduleRule? rule,
  bool counted = false,
}) {
  final d = ItemDraft(today: today, name: 'Clean')
    ..when = When(
      rule ?? Every(1, EveryUnit.day, today),
      times: rule is PeriodQuota ? 3 : null,
    );
  if (counted) {
    d
      ..countBy(HowCounted.amount)
      ..unit = 'km';
  }
  d.varies = VariesBy.list;
  while (d.lines.length < lines.length) {
    d.addLine();
  }
  for (final (i, (name, amount)) in lines.indexed) {
    d.lines[i]
      ..name = name
      ..amount = amount;
  }
  return d;
}

const cleans = [('Deep clean', 0), ('Quick clean', 0)];

Future<Item> save(TendController c, ItemDraft d) async => (await c.addItem(
  name: d.name,
  schedule: d.schedule,
  tracks: d.tracks,
  policy: d.policy,
))!;

Future<bool> update(TendController c, Item item, ItemDraft d) => c.updateItem(
  item,
  name: d.name,
  schedule: d.schedule,
  tracks: d.tracks,
  policy: d.policy,
);

ItemView viewOf(TendController c, Item item) =>
    c.reads.viewFor(c.reads.itemById(item.id)!);

ItemDraft reopen(TendController c, Item item) {
  final now = c.reads.itemById(item.id)!;
  return ItemDraft.of(
    now,
    today: c.today,
    reminder: null,
    view: c.reads.viewFor(now),
  );
}

String? upNow(TendController c, Item item) {
  final v = viewOf(c, item);
  final next = nextLineOf(v);
  return next == null ? null : lineWordOf(v, next);
}

void main() {
  /// Opens the "Does it change?" screen on [draft].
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

  ItemDraft plain({ScheduleRule? rule}) {
    final today = LocalDate(2026, 11, 17);
    return ItemDraft(today: today, name: 'Clean')
      ..when = When(rule ?? Every(1, EveryUnit.day, today));
  }

  group('the screen', () {
    testWidgets('VR4 a list is named, added to, moved and cut', (tester) async {
      final d = plain();
      await open(tester, d);
      await tapKey(tester, 'varies-list');
      expect(key('list-hint'), findsOneWidget);
      expect(key('line-remove-1'), findsNothing);
      // Not filled in yet: Done waits, and nothing half made is saved.
      expect(d.schedule.variations, isNull);
      await tapKey(tester, 'varies-done');
      expect(find.byType(VariesScreen), findsOneWidget);

      await tester.enterText(key('line-name-1'), 'Deep');
      await tester.enterText(key('line-name-2'), 'Quick');
      await tester.pumpAndSettle();
      expect(key('list-hint'), findsNothing);
      await tapKey(tester, 'line-add');
      await tester.enterText(key('line-name-3'), 'Windows');
      await tester.pumpAndSettle();
      expect(
        [for (final l in d.savedLines) l.name],
        ['Deep', 'Quick', 'Windows'],
      );

      final from = tester.getCenter(key('line-drag-3'));
      final drag = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 10; i++) {
        await drag.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(d.savedLines.first.name, 'Windows');
      // Each keeps its own text where it went.
      expect(
        tester.widget<TextField>(key('line-name-1')).controller!.text,
        'Windows',
      );

      await tapKey(tester, 'line-remove-1');
      expect([for (final l in d.savedLines) l.name], ['Deep', 'Quick']);
      await tapKey(tester, 'varies-done');
      expect(find.byType(VariesScreen), findsNothing);
    });

    testWidgets('VR8 next up is picked from the list', (tester) async {
      final d = draftOf(LocalDate(2026, 11, 17), cleans);
      await open(tester, d);
      await tapKey(tester, 'next-up');
      await tester.tap(find.text('Quick clean').last);
      await tester.pumpAndSettle();
      expect(d.schedule.variations!.start!.lineId, d.lines[1].id);
    });

    testWidgets('G3c a counted item gives each line an amount', (tester) async {
      final d = draftOf(LocalDate(2026, 11, 17), [
        ('', 5),
        ('', 5),
      ], counted: true);
      await open(tester, d);
      expect(key('list-hint'), findsOneWidget);
      await tapKey(tester, 'line-amount-2-more');
      expect(key('list-hint'), findsNothing);
      expect(d.lineAmounts.values, [5, 6]);
      expect(d.tracks.single.target!.value, 5);
      expect(changesWord(d.schedule, d.tracks.first), '5 km, then 6 km');
    });

    testWidgets('VR6 after a missed one shows only where one can be missed', (
      tester,
    ) async {
      final d = draftOf(LocalDate(2026, 11, 17), cleans)..miss = OnMiss.fail;
      await open(tester, d);
      await tapKey(tester, 'missed-carry-on');
      expect(d.schedule.variations!.onMissed, OnMissedLine.carryOn);
      d.edit((d) => d.miss = OnMiss.overdue);
      await tester.pumpAndSettle();
      expect(key('missed-carry-on'), findsNothing);
      expect(d.schedule.variations!.onMissed, OnMissedLine.again);
    });

    testWidgets('VR4 only the choices that fit the schedule', (tester) async {
      await open(tester, plain(rule: const PeriodQuota(QuotaPeriod.week)));
      expect(key('varies-list'), findsOneWidget);
      expect(key('varies-weekday'), findsNothing);
      expect(plain(rule: const AsNeeded()).canVary, isFalse);
    });

    testWidgets('fits a small phone at the largest text', (tester) async {
      final d = draftOf(LocalDate(2026, 11, 17), [
        ('Long run', 10),
        ('Easy run', 5),
        ('Hills', 7),
      ], counted: true);
      await open(tester, d, size: const Size(320, 568), text: 2);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        key('next-up'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the draft', () {
    test('VR8 an edit of something else leaves the list as it was', () async {
      var now = t0;
      final c = await make(clock: () => now);
      final item = await save(c, draftOf(c.today, cleans));
      await c.markDone(viewOf(c, item));
      now = now.add(const Duration(days: 1));
      await c.load();
      final before = c.data.versions.length;
      expect(await update(c, item, reopen(c, item)..name = 'Tidy'), isTrue);
      expect(c.data.versions.length, before);
      expect(upNow(c, item), 'Quick clean');
    });

    test('VR8 adding a line does not change what is up', () async {
      var now = t0;
      final c = await make(clock: () => now);
      final item = await save(c, draftOf(c.today, cleans));
      await c.markDone(viewOf(c, item));
      now = now.add(const Duration(days: 1));
      await c.load();
      final d = reopen(c, item)..addLine();
      d.lines.last.name = 'Windows';
      d.moveLine(2, 0);
      expect(await update(c, item, d), isTrue);
      expect(upNow(c, item), 'Quick clean');
      expect(viewOf(c, item).current!.occurrence.name, 'Quick clean');
    });

    test('VR8 taking away the one that is up makes the one after it', () async {
      final c = await make();
      final item = await save(
        c,
        draftOf(c.today, [('A', 0), ('B', 0), ('C', 0)]),
      );
      final d = reopen(c, item);
      d.removeLine(d.lines.first.id);
      expect(d.savedLines.firstWhere((l) => l.id == d.nextUp).name, 'B');
    });

    test('another schedule that cannot alternate drops the list', () {
      final d = draftOf(LocalDate(2026, 11, 17), cleans)
        ..when = const When(AsNeeded());
      expect(d.schedule.variations, isNull);
      d.when = const When(PeriodQuota(QuotaPeriod.week), times: 3);
      expect(d.schedule.variations!.lines, hasLength(2));
    });
  });

  group('VR8a a list given to a weekly item', () {
    final weekly = Every(1, EveryUnit.week, LocalDate(2026, 11, 16));
    // Wednesday, in a week that began on Monday.
    Future<(TendController, Item, void Function(Duration))> start() async {
      var now = DateTime.utc(2026, 11, 16, 9);
      final c = await make(clock: () => now);
      final item = await save(
        c,
        ItemDraft(today: c.today, name: 'Clean')..when = When(weekly),
      );
      now = DateTime.utc(2026, 11, 18, 9);
      await c.load();
      return (c, item, (Duration by) => now = now.add(by));
    }

    ItemDraft listed(TendController c, Item item) {
      final d = reopen(c, item)..varies = VariesBy.list;
      d.lines[0].name = 'Deep clean';
      d.lines[1].name = 'Quick clean';
      return d;
    }

    test('shows this week, not next', () async {
      final (c, item, _) = await start();
      expect(await update(c, item, listed(c, item)), isTrue);
      expect(viewOf(c, item).current!.occurrence.name, 'Deep clean');
      expect(reopen(c, item).varies, VariesBy.list);
    });

    test('already done this week: kept, and the list starts next', () async {
      final (c, item, _) = await start();
      await c.markDone(viewOf(c, item));
      expect(await update(c, item, listed(c, item)), isTrue);
      final v = viewOf(c, item);
      expect(v.isDue, isFalse);
      expect(v.periods.single.occurrence.name, isNull);
      expect(upNow(c, item), 'Deep clean');
      expect(reopen(c, item).varies, VariesBy.list);
    });

    test('next up changes this week too', () async {
      final (c, item, later) = await start();
      await update(c, item, listed(c, item));
      later(const Duration(minutes: 1));
      final quick = reopen(c, item).lines[1].id;
      expect(await c.setNextUp(item, quick), isTrue);
      expect(viewOf(c, item).current!.occurrence.name, 'Quick clean');
      expect(await c.setNextUp(item, quick), isTrue);
    });
  });

  group('doing it', () {
    testWidgets('VR7 a long press offers a different one', (tester) async {
      final c = await pumpApp(tester);
      final item = await save(c, draftOf(c.today, cleans));
      await tester.pumpAndSettle();
      expect(find.textContaining('Deep clean'), findsOneWidget);
      await tester.longPress(find.text('Clean'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'action-different');
      // The one that is up is not a different one.
      await tester.tap(find.text('Quick clean'));
      await tester.pumpAndSettle();
      expect(find.text('Done: Quick clean. Next: Deep clean'), findsOneWidget);
      expect(doneLine(viewOf(c, item)), 'Quick clean · Done');
      expect(upNow(c, item), 'Deep clean');
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(viewOf(c, item).isDue, isTrue);
      expect(upNow(c, item), 'Deep clean');
    });

    testWidgets('nothing about a different one without a list', (tester) async {
      final c = await pumpApp(tester);
      final item = await save(
        c,
        ItemDraft(today: c.today, name: 'Clean')
          ..when = When(Every(1, EveryUnit.day, c.today)),
      );
      await tester.pumpAndSettle();
      unawaited(
        showActions(tester.element(find.text('Clean')), viewOf(c, item)),
      );
      await tester.pumpAndSettle();
      expect(key('action-skip'), findsOneWidget);
      expect(key('action-different'), findsNothing);
    });

    test('G3c a different one logs what is left of it', () async {
      // Of two entries the later one counts, so the clock moves.
      var now = t0;
      final c = await make(
        clock: () => now = now.add(const Duration(seconds: 1)),
      );
      final d = draftOf(c.today, [('Long', 10), ('Easy', 5)], counted: true);
      final item = await save(c, d);
      await c.markDone(viewOf(c, item), amount: 2);
      final easy = d.lines[1].id;
      expect(leftForLine(viewOf(c, item), easy), 3);
      await c.markDone(viewOf(c, item), lineId: easy, amount: 3);
      expect(viewOf(c, item).isDue, isFalse);
      expect(upNow(c, item), 'Long');
      expect(doneLineWord(viewOf(c, item), c.today), 'Easy');
    });

    test('G3c one that is already enough is done with nothing more', () async {
      // Of two entries the later one counts, so the clock moves.
      var now = t0;
      final c = await make(
        clock: () => now = now.add(const Duration(seconds: 1)),
      );
      final d = draftOf(c.today, [('Long', 10), ('Easy', 5)], counted: true);
      final item = await save(c, d);
      await c.markDone(viewOf(c, item), amount: 6);
      final easy = d.lines[1].id;
      await c.markDone(
        viewOf(c, item),
        lineId: easy,
        amount: leftForLine(viewOf(c, item), easy),
      );
      expect(viewOf(c, item).isDue, isFalse);
      expect(viewOf(c, item).periods.last.result.progress, 6);
      expect(doneLineWord(viewOf(c, item), c.today), 'Easy');
    });

    test('VR5 "3 times a week" says what was done, and what is next', () async {
      final c = await make();
      final item = await save(
        c,
        draftOf(c.today, [
          ('Push', 0),
          ('Pull', 0),
        ], rule: const PeriodQuota(QuotaPeriod.week)),
      );
      await c.markDone(viewOf(c, item));
      final v = viewOf(c, item);
      expect(doneLine(v), 'Push · Done');
      expect(statusLine(v), 'Pull · 1 of 3 this week');
      expect(itemSentence(v), '3 times a week · Next: Pull');
    });

    test('VR7 a reminder’s Done records the line it named', () async {
      final c = await make();
      final d = draftOf(c.today, cleans);
      final item = await save(c, d);
      final sent = ReminderPayload.decode(
        ReminderPayload(
          itemId: item.id,
          occurrence: c.today,
          lineId: d.lines[0].id,
        ).encode(),
      )!;
      // Next up changed after it was shown.
      await c.setNextUp(item, d.lines[1].id);
      expect(await recordDone(c, sent), isTrue);
      expect(c.data.entries.single.lineId, d.lines[0].id);
      expect(upNow(c, item), 'Quick clean');
    });
  });

  testWidgets('VR8 the item page: next up, coming up and what was done', (
    tester,
  ) async {
    var now = t0;
    final c = await pumpApp(tester, clock: () => now);
    final item = await save(c, draftOf(c.today, cleans));
    await c.markDone(viewOf(c, item));
    now = now.add(const Duration(days: 1));
    await c.load();
    await tester.pumpAndSettle();
    unawaited(openItem(tester.element(find.byType(Scaffold).first), item.id));
    await tester.pumpAndSettle();
    expect(find.text('Every day · Deep clean, then Quick clean'), findsOne);
    expect(
      find.descendant(of: key('next-up'), matching: find.text('Quick clean')),
      findsOneWidget,
    );
    await tapKey(tester, 'next-up');
    await tester.tap(find.text('Deep clean').last);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: key('next-up'), matching: find.text('Deep clean')),
      findsOneWidget,
    );
    expect(upNow(c, item), 'Deep clean');
    expect(find.text('Done before'), findsOneWidget);
    final next = c.reads.nextDatesOf(viewOf(c, item), count: 3);
    expect(
      [for (final n in next) n.name],
      ['Deep clean', 'Quick clean', 'Deep clean'],
    );
  });
}
