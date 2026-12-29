// Small wins on the screens (domain spec DV4): the message after Done, the
// item page and the week on You.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/screens/item_detail_screen.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

/// The app on the last of [marks]' days, with a daily "Walk" done on each day
/// marked 'x'. The last day is today, Sunday 22 Nov 2026 unless [last] says
/// otherwise.
Future<(TendController, Item)> walk(
  WidgetTester tester,
  String marks, {
  List<Track>? tracks,
}) async {
  final last = DateTime.utc(2026, 11, 22, 9);
  var now = last.subtract(Duration(days: marks.length - 1));
  final c = await pumpApp(tester, clock: () => now);
  final item = (await c.addItem(
    name: 'Walk',
    schedule: Schedule(Every(1, EveryUnit.day, c.today)),
    tracks: tracks ?? [Track.check()],
    policy: const Policy(),
  ))!;
  for (final (i, m) in marks.split('').indexed) {
    if (i > 0) now = now.add(const Duration(days: 1));
    if (m == 'x') await c.markDone(c.reads.viewFor(item));
  }
  c.refresh();
  await tester.pumpAndSettle();
  return (c, item);
}

void main() {
  testWidgets('DV4 the message after Done says it, and undo takes it back', (
    tester,
  ) async {
    final (c, item) = await walk(tester, 'xxxxxx.');
    await tester.tap(find.text('Walk'));
    await tester.pumpAndSettle();
    expect(find.text('Done: Walk. That’s the first full week'), findsOneWidget);
    expect(smallWinsOf(c.reads.viewFor(item)), hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(smallWinsOf(c.reads.viewFor(item)), isEmpty);
  });

  testWidgets('DV4 an ordinary Done says nothing more', (tester) async {
    await walk(tester, 'xxx.');
    await tester.tap(find.text('Walk'));
    await tester.pumpAndSettle();
    expect(find.text('Done: Walk'), findsOneWidget);
  });

  testWidgets('DV4 the item page lists them once there is one', (tester) async {
    final (_, item) = await walk(tester, 'xxxxxxxxxx');
    final context = tester.element(find.text('You'));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailScreen(itemId: item.id),
      ),
    );
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('small-wins'));
    expect(card, findsOneWidget);
    for (final word in ['First full week', 'Done 10 times']) {
      expect(
        find.descendant(of: card, matching: find.text(word)),
        findsOneWidget,
      );
    }
    expect(find.text('Best streak beaten'), findsNothing);
  });

  testWidgets('DV4 You says this week’s, for a Done made off the screen', (
    tester,
  ) async {
    await walk(tester, 'xxxxxxx');
    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    expect(find.text('Walk: first full week'), findsOneWidget);
  });

  test('DV4 the words', () {
    SmallWin win(SmallWinKind k, int n) =>
        SmallWin(k, on: d('2026-11-17'), count: n);
    String say(SmallWinKind k, int n, [EveryUnit? u = EveryUnit.day]) =>
        winSentence(win(k, n), u);
    expect(say(SmallWinKind.bestStreak, 8), 'Best streak yet: 8 days');
    expect(
      say(SmallWinKind.bestStreak, 4, EveryUnit.week),
      'Best streak yet: 4 weeks',
    );
    expect(
      say(SmallWinKind.bestStreak, 4, null),
      'Best streak yet: 4 in a row',
    );
    expect(say(SmallWinKind.tenth, 10), 'That’s 10 times now');
    // One full stop, whether or not the message had its own.
    expect(andThen('Sam will see it.', 'Next'), 'Sam will see it. Next');
    expect(andThen('Done: Walk', 'Next'), 'Done: Walk. Next');
  });
}
