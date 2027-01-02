// Notes on a completion (domain spec E12): the ways in, and keeping what was
// typed.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/screens/item_detail_screen.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

Finder key(String k) => find.byKey(ValueKey(k));

/// The app with a daily "Walk" from Sunday 15 Nov, done on Monday; today is
/// Tuesday the 17th.
Future<(TendController, Item)> walk(
  WidgetTester tester, {
  bool chore = false,
}) async {
  // Each look at the clock is a second on, so no two taps are one (E8).
  var now = t0.subtract(const Duration(days: 2));
  final c = await pumpApp(
    tester,
    clock: () => now = now.add(const Duration(seconds: 1)),
  );
  final item = (await c.addItem(
    name: 'Walk',
    schedule: Schedule(
      chore
          ? const AfterCompletion(1, EveryUnit.day)
          : Every(1, EveryUnit.day, c.today),
    ),
    tracks: [Track.check()],
    policy: chore ? const Policy(onMiss: OnMiss.overdue) : const Policy(),
  ))!;
  now = t0.subtract(const Duration(days: 1));
  await c.markDone(c.reads.viewFor(item));
  now = t0;
  c.refresh();
  await tester.pumpAndSettle();
  return (c, item);
}

List<String?> notes(TendController c, Item item) => [
  for (final e in notesOf(c.reads.viewFor(item), c.userId)) e.note,
];

Future<void> open(WidgetTester tester, Item item) async {
  Navigator.of(tester.element(find.text('You'))).push(
    MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(itemId: item.id)),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('E12 done with a note, from a row’s sheet', (tester) async {
    final (c, item) = await walk(tester);
    await tester.longPress(find.text('Walk'));
    await tester.pumpAndSettle();
    expect(key('action-note'), findsNothing); // nothing to note yet
    await tapKey(tester, 'action-done');
    await tester.longPress(find.text('Walk'));
    await tester.pumpAndSettle();
    expect(find.text('Add a note'), findsOneWidget);
    await tapKey(tester, 'action-note');
    await tester.enterText(key('note-text'), 'Muddy');
    await tapKey(tester, 'note-save');
    expect(find.text('Note saved'), findsOneWidget);
    expect(notes(c, item), ['Muddy']);
    expect(c.reads.viewFor(item).isDue, isFalse);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(notes(c, item), isEmpty);
    expect(c.reads.viewFor(item).isDue, isFalse); // still done
  });

  testWidgets('E12 a tap beside the sheet keeps what was typed', (
    tester,
  ) async {
    final (c, item) = await walk(tester);
    await c.markDone(c.reads.viewFor(item));
    await open(tester, item);
    await tap(tester, key('note-add'));
    await tester.enterText(key('note-text'), 'Muddy');
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(key('note-text'), findsNothing);
    expect(notes(c, item), ['Muddy']);
    expect(key('note-add'), findsNothing);
    expect(
      find.descendant(of: key('notes'), matching: find.text('Muddy')),
      findsOneWidget,
    );
  });

  testWidgets('E12 closing it unchanged writes nothing', (tester) async {
    final (c, item) = await walk(tester);
    await c.markDone(c.reads.viewFor(item));
    await open(tester, item);
    final before = c.reads.entriesOf(item).length;
    await tap(tester, key('note-add'));
    await tapKey(tester, 'note-save');
    expect(c.reads.entriesOf(item), hasLength(before));
    expect(find.text('Note saved'), findsNothing);
  });

  testWidgets('E12 a done day on the calendar opens its note', (tester) async {
    final (c, item) = await walk(tester);
    await open(tester, item);
    expect(key('notes'), findsNothing); // nothing to add to today yet
    await tap(tester, key('grid-2026-11-16'));
    await tester.enterText(key('note-text'), 'Monday');
    await tapKey(tester, 'note-save');
    expect(notes(c, item), ['Monday']);
    expect(find.bySemanticsLabel('16 November, done, has a note'), findsOne);
  });

  testWidgets('E12 a chore’s Done before rows open the note', (tester) async {
    final (c, item) = await walk(tester, chore: true);
    await open(tester, item);
    await tap(tester, find.text('first time'));
    await tester.enterText(key('note-text'), 'Filter B12');
    await tapKey(tester, 'note-save');
    expect(notes(c, item), ['Filter B12']);
  });

  testWidgets('E12 undoing a noted Done can be taken back, note and all', (
    tester,
  ) async {
    final (c, item) = await walk(tester);
    await c.markDone(c.reads.viewFor(item), note: 'Muddy');
    await open(tester, item);
    await tapKey(tester, 'item-done');
    expect(notes(c, item), isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(notes(c, item), ['Muddy']);
  });

  testWidgets('E12 the page shows three notes, then all', (tester) async {
    var now = t0.subtract(const Duration(days: 4));
    final c = await pumpApp(tester, clock: () => now);
    final item = await c.addFromPreset(preset('walk'));
    for (var i = 0; i < 5; i++) {
      if (i > 0) now = now.add(const Duration(days: 1));
      await c.markDone(c.reads.viewFor(item), note: 'Note $i');
    }
    c.refresh();
    await tester.pumpAndSettle();
    await open(tester, item);
    expect(find.text('Note 4'), findsOneWidget);
    expect(find.text('Note 1'), findsNothing);
    await tap(tester, key('notes-all'));
    expect(find.text('Note 0'), findsOneWidget);
  });

  test('a long note is cut to one line in a row', () {
    expect(oneLine('One\n two'), 'One two');
    expect(oneLine('abcdefgh', 5), 'abcd…');
  });
}
