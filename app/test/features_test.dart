import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/platform/files.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart' as fx show pumpApp;
import 'support/fixtures.dart' hide pumpApp;

/// Stands in for the file plugin: records saves and hands back [toPick].
class FakeFiles implements TendFiles {
  final saved = <String, String>{};
  String? toPick;
  bool cancel = false;
  Object? failWith;

  @override
  Future<bool> saveText(String fileName, String text) async {
    // ignore: only_throw_errors, a test throws whatever the case needs
    if (failWith != null) throw failWith!;
    if (cancel) return false;
    saved[fileName] = text;
    return true;
  }

  @override
  Future<String?> pickText() async {
    // ignore: only_throw_errors, a test throws whatever the case needs
    if (failWith != null) throw failWith!;
    return cancel ? null : toPick;
  }
}

Future<TendController> pumpApp(
  WidgetTester tester, {
  DateTime Function()? clock,
  MemoryStore? store,
  TendFiles? files,
}) =>
    fx.pumpApp(tester, clock: clock, store: store, files: files ?? FakeFiles());

Future<void> openYou(WidgetTester tester) async {
  await tester.tap(find.text('You').last);
  await tester.pumpAndSettle();
}

Future<void> openDetail(WidgetTester tester, Item item) async {
  await tester.tap(find.text('Everything').last);
  await tester.pumpAndSettle();
  await tapKey(tester, 'every-${item.id}');
}

void main() {
  group('logging for an earlier day', () {
    test('a missed day becomes done and today is untouched', () async {
      var now = t0;
      final c = await make(clock: () => now);
      final item = await c.addFromPreset(preset('walk'));
      now = DateTime.utc(2026, 11, 18, 9); // the next day
      final view = c.reads.viewFor(item);
      expect(view.isDue, isTrue);
      expect(view.streak.current, 0);

      final e = await c.markDoneOn(view, d('2026-11-17'));
      expect(e, isNotNull);
      expect(e!.occurredOn, d('2026-11-17'));
      expect(e.forPeriod, isNull); // it is inside its own day
      final after = c.reads.viewFor(item);
      expect(after.isDue, isTrue); // today's is still to do
      expect(after.periods.first.result.state, PeriodState.completed);
      expect(after.streak.current, 1);
    });

    test('it can be undone', () async {
      var now = t0;
      final c = await make(clock: () => now);
      final item = await c.addFromPreset(preset('walk'));
      now = DateTime.utc(2026, 11, 18, 9);
      final e = (await c.markDoneOn(c.reads.viewFor(item), d('2026-11-17')))!;
      await c.undo(e);
      expect(
        c.reads.viewFor(item).periods.first.result.state,
        PeriodState.failed,
      );
    });

    test('a counted item logs the amount for that day', () async {
      var now = t0;
      final c = await make(clock: () => now);
      final item = await c.addFromPreset(preset('water'));
      now = DateTime.utc(2026, 11, 18, 9);
      final e = (await c.markDoneOn(
        c.reads.viewFor(item),
        d('2026-11-17'),
        amount: 8,
      ))!;
      expect(e.amount, 8);
      expect(
        c.reads.viewFor(item).periods.first.result.state,
        PeriodState.completed,
      );
    });

    test('an item with no schedule can be logged for an earlier day', () async {
      final c = await make();
      final item = (await c.addItem(
        name: 'Headache',
        schedule: const Schedule(AsNeeded()),
      ))!;
      final e = await c.markDoneOn(c.reads.viewFor(item), d('2026-11-15'));
      expect(e, isNotNull);
      expect(statusLine(c.reads.viewFor(item)), 'Last: 2 days ago');
    });

    test('a day before the item started is refused', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      expect(
        await c.markDoneOn(c.reads.viewFor(item), d('2026-11-10')),
        isNull,
      );
      expect(c.data.entries, isEmpty);
      expect(
        c.reads.whyNotLoggable(c.reads.viewFor(item), d('2026-11-10')),
        NotLoggable.beforeStart,
      );
    });

    test('F18 a day the item was not due says so', () async {
      final c = await make();
      final item = (await c.addItem(
        name: 'Bins',
        schedule: const Schedule(Weekdays({DateTime.monday})),
      ))!;
      // Created Tue 17 Nov, a day it is not due.
      final v = c.reads.viewFor(item);
      expect(await c.markDoneOn(v, d('2026-11-17')), isNull);
      expect(c.reads.whyNotLoggable(v, d('2026-11-17')), NotLoggable.notDue);
    });

    test('a future day is refused', () async {
      final c = await make();
      final item = await c.addFromPreset(preset('walk'));
      expect(
        await c.markDoneOn(c.reads.viewFor(item), d('2026-11-20')),
        isNull,
      );
    });

    test('a chore done late is recorded against its own period', () async {
      var now = t0;
      final c = await make(clock: () => now);
      final item = await c.addFromPreset(preset('plants')); // every 3 days
      now = DateTime.utc(2026, 11, 30, 9);
      final v = c.reads.viewFor(item);
      expect(v.isOverdue, isTrue);
      final e = await c.markDoneOn(v, d('2026-11-25'));
      expect(e, isNotNull);
      // Done on the 25th: the next one is due 28 Nov, so still overdue today,
      // but by fewer days than before.
      expect(c.reads.viewFor(item).overdueSince, d('2026-11-28'));
    });
  });

  group('pausing with an end date', () {
    test(
      'an item is paused through the end date and then comes back',
      () async {
        var now = t0;
        final c = await make(clock: () => now);
        final item = await c.addFromPreset(preset('walk'));
        await c.pause(item, until: d('2026-11-19'));
        expect(c.reads.isPaused(item), isTrue);
        expect(c.reads.coveringPause(item)!.to, d('2026-11-19'));
        expect(dueNow(c), isEmpty);
        expect(c.reads.pausedItems.single.id, item.id);

        now = DateTime.utc(2026, 11, 20, 9);
        expect(c.reads.isPaused(item), isFalse);
        expect(dueNow(c), hasLength(1));
        expect(c.reads.pausedItems, isEmpty);
      },
    );

    test('L4 open and dated pauses both resume, through yesterday', () async {
      var now = t0.subtract(const Duration(days: 3));
      final c = await make(clock: () => now);
      final a = await c.addFromPreset(preset('walk'));
      final b = await c.addFromPreset(preset('read'));
      await c.pause(a);
      await c.pause(b, until: d('2026-11-30'));
      expect(c.reads.coveringPause(a)!.to, isNull);
      now = t0;
      await c.resume(a);
      await c.resume(b);
      final byItem = {for (final p in c.data.pauses) p.itemId: p};
      expect(byItem[a.id]!.to, d('2026-11-16')); // paused through yesterday
      expect(byItem[b.id]!.to, d('2026-11-16')); // ended early (L4)
      expect(c.reads.pausedItems, isEmpty);
      // Resuming again does not move an end later.
      now = t0.add(const Duration(days: 2));
      await c.resume(b);
      expect(
        c.data.pauses.firstWhere((p) => p.itemId == b.id).to,
        d('2026-11-16'),
      );
    });
  });

  group('settings', () {
    test('they persist and replace the old values', () async {
      final store = MemoryStore();
      final c = await make(store: store);
      await c.saveSettings(c.settings.withWeekStart(DateTime.sunday, c.today));
      await c.saveSettings(c.settings.copyWith(dayStartHour: 4));
      final again = await make(store: store);
      expect(again.settings.weekStart, DateTime.sunday);
      expect(again.settings.dayStartHour, 4);
      // One row per setting, not one per save.
      final keys = (await store.load()).settings.map((s) => s.key).toList();
      expect(keys.toSet().length, keys.length);
    });

    test(
      'a week start change keeps every other change saved with it',
      () async {
        final c = await make();
        await c.saveSettings(
          c.settings
              .withWeekStart(DateTime.sunday, c.today)
              .copyWith(
                reminders: false,
                maxCountAmount: 50000,
                defaultReminderTime: '07:45',
              ),
        );
        expect(c.settings.weekStart, DateTime.sunday);
        expect(c.settings.weekStartChanges, isNotEmpty);
        expect(c.settings.reminders, false);
        expect(c.settings.maxCountAmount, 50000);
        expect(c.settings.defaultReminderTime, '07:45');
      },
    );

    test('a later day start moves today back in the small hours', () async {
      final c = await make(clock: () => DateTime.utc(2026, 11, 17, 2));
      expect(c.today, d('2026-11-17'));
      await c.saveSettings(c.settings.copyWith(dayStartHour: 4));
      expect(c.today, d('2026-11-16'));
    });

    test('changing them never re-sorts a day already recorded (T2)', () async {
      final c = await make(clock: () => DateTime.utc(2026, 11, 17, 2));
      final item = await c.addFromPreset(preset('walk'));
      final e = (await c.markDone(c.reads.viewFor(item)))!;
      expect(e.occurredOn, d('2026-11-17'));
      await c.saveSettings(c.settings.copyWith(dayStartHour: 4));
      expect(c.data.entries.single.occurredOn, d('2026-11-17'));
    });
  });

  group('import', () {
    Future<String> sourceExport() async {
      final src = await make();
      final item = await src.addFromPreset(preset('water'));
      await src.markDone(src.reads.viewFor(item));
      return src.reads.exportJson();
    }

    test('adds what is not here, once', () async {
      final text = await sourceExport();
      final c = await make();
      final first = await c.importText(text);
      expect(first.added['items'], 1);
      expect(first.added['entries'], 1);
      expect(c.items.single.name, 'Drink water');
      expect(c.data.entries, hasLength(1));

      final second = await c.importText(text);
      expect(second.totalAdded, 0);
      expect(c.items, hasLength(1));
      expect(c.data.entries, hasLength(1));
    });

    test('importing keeps what is already here', () async {
      final text = await sourceExport();
      final c = await make();
      await c.addFromPreset(preset('walk'));
      await c.importText(text);
      expect(c.items.map((i) => i.name), containsAll(['Walk', 'Drink water']));
    });

    test('the person\'s own settings win over a file\'s', () async {
      final src = await make();
      await src.saveSettings(src.settings.copyWith(dayStartHour: 5));
      final text = src.reads.exportJson();
      final c = await make();
      await c.saveSettings(c.settings.copyWith(dayStartHour: 3));
      await c.importText(text);
      expect(c.settings.dayStartHour, 3);
    });

    test('a damaged file is refused and nothing changes', () async {
      final text = await sourceExport();
      final c = await make();
      await c.addFromPreset(preset('walk'));
      final damaged = text.replaceFirst('Drink water', 'Drink wxter');
      await expectLater(c.importText(damaged), throwsFormatException);
      expect(c.items.single.name, 'Walk');
    });

    test('text that is not JSON, or not Tend, is refused', () async {
      final c = await make();
      await expectLater(c.importText('hello'), throwsFormatException);
      await expectLater(c.importText('{"app":"other"}'), throwsFormatException);
      await expectLater(c.importText(''), throwsFormatException);
    });

    test('an empty export imports as nothing', () async {
      final empty = (await make()).reads.exportJson();
      final c = await make();
      final r = await c.importText(empty);
      expect(r.totalAdded, 0);
      expect(jsonDecode(empty), isA<Map<String, dynamic>>());
    });

    test(
      'L4 a pause ended sooner elsewhere ends sooner here on import',
      () async {
        var now = t0.subtract(const Duration(days: 3));
        final a = await make(clock: () => now);
        final item = await a.addFromPreset(preset('walk'));
        await a.pause(item, until: d('2026-11-30'));
        final b = await make(clock: () => now);
        await b.importText(a.reads.exportJson());

        now = t0;
        await b.resume(b.items.single);
        final r = await a.importText(b.reads.exportJson());
        expect(r.pausesEnded, 1);
        expect(a.data.pauses.single.to, d('2026-11-16'));
        expect(a.reads.isPaused(item), isFalse);
        expect(
          (await a.importText(b.reads.exportJson())).changedAnything,
          isFalse,
        );
      },
    );

    test('imported data survives a reload', () async {
      final text = await sourceExport();
      final store = MemoryStore();
      final c = await make(store: store);
      await c.importText(text);
      final again = await make(store: store);
      expect(again.items.single.name, 'Drink water');
    });
  });

  group('screens', () {
    testWidgets('Settings: week start and day start are saved', (tester) async {
      final c = await pumpApp(tester);
      await openYou(tester);
      await tapKey(tester, 'week-start');
      await tapKey(tester, 'week-7');
      expect(c.settings.weekStart, DateTime.sunday);
      // The answer closes the sheet, and the row says it.
      expect(find.byKey(const ValueKey('week-7')), findsNothing);
      expect(find.text('Sunday'), findsOneWidget);

      await tapKey(tester, 'day-end');
      await tapKey(tester, 'daystart-4');
      expect(c.settings.dayStartHour, 4);

      await tapKey(tester, 'more-settings');
      await tapShown(tester, 'lead-3');
      expect(c.settings.oneOffLeadDays, 3);
    });

    testWidgets('Settings X8: times of day, due soon, snooze and undo', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      await openYou(tester);
      await tapKey(tester, 'more-settings');

      Future<void> tap(String key) async {
        final chip = find.byKey(ValueKey(key));
        await tester.scrollUntilVisible(
          chip,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(chip);
        await tester.pumpAndSettle();
      }

      await tap('duesoon-3');
      expect(c.settings.dueSoonDays, 3);
      await tap('evening-20:00');
      expect(c.settings.eveningTime, '20:00');
      await tap('undo-10');
      expect(c.settings.undoSeconds, 10);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'reminders');
      await tap('snooze-30');
      expect(c.settings.snoozeMinutes, 30);
    });

    testWidgets('QS12 Settings: the 24-hour clock rewords times', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      await openYou(tester);
      await tapKey(tester, 'more-settings');
      final toggle = find.byKey(const ValueKey('clock24-switch'));
      await tester.scrollUntilVisible(toggle, 200);
      expect(find.text('Times show as 8:30 pm.'), findsOneWidget);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(c.settings.clock24, isTrue);
      expect(find.text('Times show as 20:30.'), findsOneWidget);
    });

    testWidgets('Settings: reminders switch off for everything', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      await openYou(tester);
      await tapKey(tester, 'reminders');
      final toggle = find.byKey(const ValueKey('reminders-switch'));
      await tester.scrollUntilVisible(toggle, 200);
      expect(find.textContaining('Each thing sets its own'), findsOneWidget);
      expect(find.byKey(const ValueKey('remind-09:00')), findsOneWidget);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(c.settings.reminders, isFalse);
      expect(find.textContaining('Today still shows'), findsOneWidget);
      // The time only matters while reminders are on.
      expect(find.byKey(const ValueKey('remind-09:00')), findsNothing);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(c.settings.reminders, isTrue);
    });

    testWidgets('DV6 You: the last week in one line, and a look back', (
      tester,
    ) async {
      var now = DateTime.utc(2026, 11, 16, 9);
      final c = await pumpApp(tester, clock: () => now);
      final walk = await c.addFromPreset(preset('walk'));
      await c.addFromPreset(preset('read'));
      await openYou(tester);
      expect(
        find.text('Your first look back is ready on Monday'),
        findsNothing,
      );
      expect(
        find.text('Your first look back is ready on 23 November'),
        findsOneWidget,
      );

      for (var i = 0; i < 8; i++) {
        now = DateTime.utc(2026, 11, 16 + i, 9);
        c.refresh();
        await c.markDone(c.reads.viewFor(walk));
      }
      now = DateTime.utc(2026, 11, 24, 9);
      c.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Walk: first full week'), findsOneWidget);
      await tapKey(tester, 'last-week');
      expect(find.text('16 to 22 November'), findsOneWidget);
      expect(find.text('All 7 days'), findsOneWidget);
      expect(find.text('Quiet last week: Read.'), findsOneWidget);
      await tapKey(tester, 'week-${walk.id}');
      expect(find.text('8 days going'), findsOneWidget);
    });

    testWidgets('Import: paste an export and see what was added', (
      tester,
    ) async {
      final src = await make();
      final item = await src.addFromPreset(preset('gym'));
      await src.markDone(src.reads.viewFor(item));
      final text = src.reads.exportJson();

      final c = await pumpApp(tester);
      await openYou(tester);
      await tapKey(tester, 'import');
      await tester.enterText(find.byKey(const ValueKey('import-field')), text);
      await tester.pumpAndSettle();
      await tapKey(tester, 'import-go');
      expect(find.text('New things'), findsOneWidget);
      expect(find.text('Times done'), findsOneWidget);
      expect(find.text('1'), findsNWidgets(2));
      expect(
        find.textContaining('1 entry'),
        findsNothing,
      ); // UX 7: never "entry"
      expect(c.items.single.name, 'Go to the gym');

      // Again: nothing new.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'import');
      await tester.enterText(find.byKey(const ValueKey('import-field')), text);
      await tester.pumpAndSettle();
      await tapKey(tester, 'import-go');
      expect(find.textContaining('Nothing new'), findsOneWidget);
    });

    testWidgets('Export saves a dated file that imports back', (tester) async {
      final files = FakeFiles();
      final c = await pumpApp(tester, files: files);
      await c.addFromPreset(preset('gym'));
      await openYou(tester);
      await tapKey(tester, 'export');
      expect(files.saved.keys.single, 'tend-backup-2026-11-17.json');
      expect(find.text('Saved tend-backup-2026-11-17.json'), findsOneWidget);

      final other = await make();
      final r = await other.importText(files.saved.values.single);
      expect(r.added['items'], 1);
    });

    testWidgets('Export: cancelling says nothing; a failure says so', (
      tester,
    ) async {
      final files = FakeFiles()..cancel = true;
      await pumpApp(tester, files: files);
      await openYou(tester);
      await tapKey(tester, 'export');
      expect(find.byType(SnackBar), findsNothing);

      files
        ..cancel = false
        ..failWith = Exception('no');
      await tapKey(tester, 'export');
      expect(find.textContaining('Couldn’t save the file'), findsOneWidget);
    });

    testWidgets('Import: choose a file and see what was added', (tester) async {
      final src = await make();
      await src.addFromPreset(preset('gym'));
      final files = FakeFiles()..toPick = src.reads.exportJson();

      final c = await pumpApp(tester, files: files);
      await openYou(tester);
      await tapKey(tester, 'import');
      await tapKey(tester, 'import-file');
      expect(find.text('New things'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(c.items.single.name, 'Go to the gym');

      // See Today goes back to the Today tab.
      await tapKey(tester, 'see-today');
      expect(find.byKey(const ValueKey('last-week')), findsNothing);
      expect(find.text('Go to the gym'), findsOneWidget);
    });

    testWidgets('Import: an unreadable or wrong file changes nothing', (
      tester,
    ) async {
      final files = FakeFiles()..failWith = const FormatException('bad utf8');
      final c = await pumpApp(tester, files: files);
      await openYou(tester);
      await tapKey(tester, 'import');
      await tapKey(tester, 'import-file');
      expect(find.textContaining('could not be read'), findsOneWidget);

      files
        ..failWith = null
        ..toPick = '{"hello": 1}';
      await tapKey(tester, 'import-retry');
      await tapKey(tester, 'import-file');
      expect(find.byKey(const ValueKey('import-result')), findsOneWidget);
      expect(c.items, isEmpty);
    });

    testWidgets('Import: a bad paste says so and changes nothing', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      await openYou(tester);
      await tapKey(tester, 'import');
      await tester.enterText(
        find.byKey(const ValueKey('import-field')),
        'not json',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'import-go');
      expect(find.textContaining('not a Tend export'), findsOneWidget);
      expect(c.items, isEmpty);
    });

    testWidgets('detail: log it for another day', (tester) async {
      var now = t0;
      final c = await pumpApp(tester, clock: () => now);
      final item = await c.addFromPreset(preset('walk'));
      now = DateTime.utc(2026, 11, 18, 9);
      c.refresh();
      await tester.pumpAndSettle();

      await openDetail(tester, item);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-earlier');
      expect(find.text('Pick a day'), findsOneWidget);
      await tapKey(tester, 'log-day-2026-11-17');
      expect(find.textContaining('It counts for yesterday'), findsOneWidget);
      await tapKey(tester, 'log-save');
      expect(c.data.entries.single.occurredOn, d('2026-11-17'));
      expect(find.textContaining('Logged Walk for yesterday'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(c.data.entries.last.op, EntryOp.void_);
    });

    testWidgets('QS74 Log a day does not offer a paused day', (tester) async {
      final semantics = tester.ensureSemantics();
      final first = await make();
      final item = await first.addFromPreset(preset('walk'));
      final store = MemoryStore(
        first.data.copyWith(
          pauses: [
            Pause(
              id: 'p',
              itemId: item.id,
              from: d('2026-11-17'),
              to: d('2026-11-17'),
              createdAt: t0,
              createdBy: 'u1',
            ),
          ],
        ),
      );
      await pumpApp(
        tester,
        store: store,
        clock: () => DateTime.utc(2026, 11, 18, 9),
      );

      await openDetail(tester, item);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-earlier');
      expect(
        tester.getSemantics(find.byKey(const ValueKey('log-day-2026-11-17'))),
        isSemantics(label: '17 November, paused', hasTapAction: false),
      );
      semantics.dispose();
    });

    testWidgets('QS70 a screen reader can tap a missed day on both '
        'calendars', (tester) async {
      final semantics = tester.ensureSemantics();
      var now = t0;
      final c = await pumpApp(tester, clock: () => now);
      final item = await c.addFromPreset(preset('walk'));
      now = DateTime.utc(2026, 11, 18, 9);
      c.refresh();
      await tester.pumpAndSettle();

      await openDetail(tester, item);
      expect(
        tester.getSemantics(find.bySemanticsLabel('17 November, missed')),
        isSemantics(isButton: true, hasTapAction: true),
      );

      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-earlier');
      expect(
        tester.getSemantics(find.byKey(const ValueKey('log-day-2026-11-17'))),
        isSemantics(isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('a partly done day looks it, and a tap adds the rest', (
      tester,
    ) async {
      var now = t0;
      final c = await pumpApp(tester, clock: () => now);
      final item = (await c.addItem(
        name: 'Water',
        schedule: Schedule(Every(1, EveryUnit.day, d('2026-11-17'))),
        tracks: [
          const Track(
            id: 'main',
            measurement: Measurement(MeasureType.count, unit: 'glasses'),
            target: Target(Comparator.atLeast, 8),
          ),
        ],
      ))!;
      await c.markDoneOn(c.reads.viewFor(item), d('2026-11-17'), amount: 6);
      now = DateTime.utc(2026, 11, 18, 9);
      c.refresh();
      await tester.pumpAndSettle();
      await openDetail(tester, item);
      Finder said(String s) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == s,
      );
      final day = find.byKey(const ValueKey('grid-2026-11-17'));
      expect(said('17 November, partly done'), findsOneWidget);
      const key = 'A lighter circle is a day partly done';
      expect(find.text(key), findsOneWidget);

      // The other calendar agrees.
      await tester.tap(find.byKey(const ValueKey('item-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('menu-earlier')));
      await tester.pumpAndSettle();
      expect(said('17 November, partly done'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('log-day-2026-11-17')));
      await tester.pumpAndSettle();
      expect(find.text('Log more for yesterday'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(day);
      await tester.pumpAndSettle();
      await tester.tap(day);
      await tester.pumpAndSettle();
      expect(find.text('How many more glasses?'), findsOneWidget);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(c.reads.entriesOf(item).last.amount, 2);
      expect(c.reads.entriesOf(item).last.occurredOn, d('2026-11-17'));
      expect(said('17 November, done'), findsOneWidget);
      expect(find.text(key), findsNothing);
    });

    testWidgets(
      'the sheet of a row: another day, and the way to its settings',
      (tester) async {
        final c = await pumpApp(tester);
        await c.addFromPreset(preset('walk'));
        await tester.pumpAndSettle();
        await tester.longPress(find.text('Walk'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('action-earlier')), findsOneWidget);
        await tapKey(tester, 'action-open');
        await tapKey(tester, 'item-menu');
        await tapKey(tester, 'menu-edit');
        expect(find.text('Change'), findsWidgets);
        expect(find.byKey(const ValueKey('name-field')), findsOneWidget);
      },
    );

    testWidgets('pause until a day: shown on Today and on the item', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      final item = await c.addFromPreset(preset('walk'));
      await c.addFromPreset(preset('read'));
      await tester.pumpAndSettle();

      await openDetail(tester, item);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-pause');
      await tapKey(tester, 'pause-until');
      await tapKey(tester, 'pause-pick');
      await tester.tap(find.text('OK')); // a week from today
      await tester.pumpAndSettle();
      await tapKey(tester, 'pause-confirm');
      expect(find.textContaining('Paused until'), findsWidgets);
      expect(find.text('Resume'), findsOneWidget); // can end early (L4)
      // QS29: picked as the day it is back (Monday 30 Nov, the chosen
      // date), so the pause covers through the Sunday before, not Monday.
      final pause = c.reads.coveringPause(item)!;
      expect(pause.to, d('2026-11-29'));
      expect(pause.covers(d('2026-11-30')), isFalse);
      expect(c.reads.backOn(item), d('2026-11-30'));

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('paused-line')), findsOneWidget);
      expect(find.textContaining('Paused: Walk'), findsOneWidget);
    });

    testWidgets('QS30 Undo after Resume on Today pauses each item as it was', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      final walk = await c.addFromPreset(preset('walk'));
      final read = await c.addFromPreset(preset('read'));
      await c.addFromPreset(preset('water'));
      await c.pause(walk, until: d('2026-11-24'));
      await c.pause(read);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(c.reads.pausedItems, isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(c.reads.backOn(walk), d('2026-11-25')); // through 24 Nov again
      expect(c.reads.isPaused(read), isTrue);
      expect(c.reads.coveringPause(read)!.to, isNull); // still until resumed
    });

    testWidgets(
      'QS31 each time of day is taken back and done again by itself',
      (tester) async {
        var now = DateTime.utc(2026, 11, 17, 20); // both slots open
        final c = await pumpApp(tester, clock: () => now);
        final item = (await c.addItem(
          name: 'Meds',
          schedule: Schedule(
            Every(1, EveryUnit.day, d('2026-11-17')),
            slots: const ['morning', 'evening'],
          ),
          tracks: [perSlotTrack(2)], // done once per time of day
          policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
        ))!;
        await c.markDone(c.reads.viewFor(item), slot: 'morning');
        now = now.add(const Duration(seconds: 1)); // the evening is the latest
        await c.markDone(c.reads.viewFor(item), slot: 'evening');
        await tester.pumpAndSettle();
        await showFinished(tester);
        final undo = find.bySemanticsLabel('Undo Meds');
        expect(undo, findsNWidgets(2));

        now = now.add(const Duration(seconds: 2)); // past the double-tap window
        await tester.tap(undo.last);
        await tester.pumpAndSettle();
        expect(dueNow(c).single.slot, 'evening'); // open again, the morning not
        now = now.add(const Duration(seconds: 2));
        await tester.tap(find.bySemanticsLabel('Mark done: Meds'));
        await tester.pumpAndSettle();

        expect(dueNow(c), isEmpty);
        expect(c.data.entries.last.slot, 'evening');
      },
    );

    testWidgets('pause until a day: Resume ends it early', (tester) async {
      final c = await pumpApp(tester);
      final item = await c.addFromPreset(preset('walk'));
      await c.pause(item, until: d('2026-11-24'));
      await tester.pumpAndSettle();
      await openDetail(tester, item);
      await tapKey(tester, 'resume');
      expect(c.reads.isPaused(item), isFalse);
      // Started today and ended today: it covers no days at all.
      expect(c.data.pauses.single.covers(d('2026-11-17')), isFalse);
    });

    testWidgets('pause until I resume: resume brings it back', (tester) async {
      final c = await pumpApp(tester);
      final item = await c.addFromPreset(preset('walk'));
      await tester.pumpAndSettle();
      await openDetail(tester, item);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-pause');
      await tapKey(tester, 'pause-open');
      await tapKey(tester, 'pause-confirm');
      expect(c.reads.isPaused(item), isTrue);
      await tapKey(tester, 'resume');
      expect(c.reads.isPaused(item), isFalse);
    });

    testWidgets('everything paused: Today says so instead of all done', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      final item = await c.addFromPreset(preset('walk'));
      await c.pause(item);
      await tester.pumpAndSettle();
      expect(find.text('Nothing due today'), findsOneWidget);
      expect(find.textContaining('Paused: Walk'), findsOneWidget);
    });
  });
}
