// Take turns in the app (UX 3.9, SO3, SO3a): Add someone, Today, the item's
// page, People, the widget and reminders.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/platform/today_widget.dart';
import 'package:tend/social/social_server.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend/ui/kit/kit.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'people_screens_test.dart' show Rig, Sharing, openTab, tapKey;
import 'reminders_test.dart' show FakePort, times;

final _today = LocalDate(2026, 12, 10);

void main() {
  /// Moves on with each look, as time does.
  late DateTime now;
  DateTime clock() => now = now.add(const Duration(seconds: 1));
  setUp(() => now = DateTime.utc(2026, 12, 10, 7));

  /// The app with [preset] taken in turns with Sam, mine first.
  Future<(Rig, Item, String)> pump(
    WidgetTester tester, {
    String preset = 'vitamins',
    bool turns = true,
    Future<void> Function(Rig r, Item item, String sam)? then,
  }) async {
    late Item item;
    late String sam;
    final rig = await Rig.pump(
      tester,
      clock: clock,
      setup: (r) async {
        item = await r.add(preset);
        await r.social.invite(item, kind: InviteKind.shared, turns: turns);
        sam = r.fake.memberJoins(item.id);
        await r.sync();
        await then?.call(r, item, sam);
      },
    );
    return (rig, item, sam);
  }

  Finder tile(Item item) =>
      find.byWidgetPredicate((w) => w is ItemTile && w.name == item.name);
  ItemTile tileOf(WidgetTester tester, Item item) => tester.widget(tile(item));

  Future<void> openPage(WidgetTester tester, Item item) async {
    await openTab(tester, 'Everything');
    await tester.tap(find.text(item.name).first);
    await tester.pumpAndSettle();
  }

  String? turnNow(Rig rig, Item item) {
    final reads = rig.controller.reads;
    return reads.turnsOf(reads.viewFor(reads.itemById(item.id)!))?.now;
  }

  group('Add someone', () {
    Future<(Rig, Item)> toWho(WidgetTester tester) async {
      late Item item;
      final rig = await Rig.pump(
        tester,
        clock: clock,
        setup: (r) async => item = await r.add('vitamins'),
      );
      await openTab(tester, 'People');
      await tapKey(tester, 'invite-someone');
      await tapKey(tester, 'share-${item.id}');
      await tapKey(tester, 'mode-one');
      await tapKey(tester, 'add-someone-next');
      return (rig, item);
    }

    testWidgets('SO3a Take turns can be chosen, and the one who invites goes '
        'first', (tester) async {
      final (rig, item) = await toWho(tester);
      expect(find.textContaining('You go first'), findsOneWidget);
      await tapKey(tester, 'who-turns');
      await tapKey(tester, 'add-someone-next');
      final start = turnStartOf(rig.controller.reads.itemById(item.id)!)!;
      expect(start.first, rig.controller.userId);
    });

    testWidgets('left at Anyone, nothing is written on it', (tester) async {
      final (rig, item) = await toWho(tester);
      await tapKey(tester, 'add-someone-next');
      final after = rig.controller.reads.itemById(item.id)!;
      expect(after.versions, hasLength(1));
      expect(takesTurns(after), isFalse);
    });

    testWidgets('a one-off has no turns to take', (tester) async {
      late Item item;
      await Rig.pump(
        tester,
        clock: clock,
        setup: (r) async => item = (await r.controller.addItem(
          name: 'Fix the tap',
          schedule: Schedule(OneTime(_today)),
        ))!,
      );
      await openTab(tester, 'People');
      await tapKey(tester, 'invite-someone');
      await tapKey(tester, 'share-${item.id}');
      await tapKey(tester, 'mode-one');
      await tapKey(tester, 'add-someone-next');
      expect(find.byKey(const ValueKey('who-anyone')), findsOneWidget);
      expect(find.byKey(const ValueKey('who-turns')), findsNothing);
    });
  });

  group('the invite', () {
    Future<void> look(WidgetTester tester, {required bool turns}) async {
      await Rig.pump(
        tester,
        clock: clock,
        setup: (r) async => r.social.open(
          r.fake.sharedInviteFrom('Sam', await r.add('walk'), turns: turns),
        ),
      );
      await openTab(tester, 'People');
      await tester.tap(find.text('Look'));
      await tester.pumpAndSettle();
    }

    testWidgets('SO3a says they take turns', (tester) async {
      await look(tester, turns: true);
      expect(find.text('You take turns'), findsOneWidget);
      expect(find.text('Only when it’s your turn'), findsOneWidget);
      expect(find.text('Anyone'), findsNothing);
    });

    test('a server that does not say is not guessed for', () {
      InvitePreview read(Object? turns) => InvitePreview.fromJson({
        'state': 'open',
        'kind': 'shared',
        'item': {'name': 'Walk'},
        'turns': ?turns,
      });
      expect(read(null).turns, isNull);
      expect(read(true).turns, isTrue);
      expect(read(false).turns, isFalse);
    });
  });

  group('Today', () {
    testWidgets('SO3 my turn, done, and Sam is next', (tester) async {
      final (rig, item, sam) = await pump(tester);
      expect(tileOf(tester, item).meta, 'Your turn');
      await tester.tap(tile(item));
      await tester.pumpAndSettle();
      expect(find.text('Done. Sam’s turn next.'), findsOneWidget);
      expect(turnNow(rig, item), sam);
    });

    testWidgets('SO3 Sam\'s turn: said so, and mine to do anyway', (
      tester,
    ) async {
      final (rig, item, sam) = await pump(
        tester,
        then: (r, item, sam) => r.controller.setTurns(item, first: sam),
      );
      expect(tileOf(tester, item).meta, 'Sam’s turn');
      await tester.tap(tile(item));
      await tester.pumpAndSettle();
      expect(find.text('You did Sam’s turn. Sam’s turn next.'), findsOneWidget);
      await tester.tap(find.textContaining('done · Show'));
      await tester.pumpAndSettle();
      expect(tileOf(tester, item).meta, 'You did Sam’s turn');
      expect(turnNow(rig, item), sam);
    });

    testWidgets('SO3 Sam did my turn: said so, and it is still mine', (
      tester,
    ) async {
      final (rig, item, _) = await pump(
        tester,
        then: (r, item, sam) async {
          r.fake.memberDid(sam, item.id, _today);
          await r.sync();
        },
      );
      await tester.tap(find.textContaining('done · Show'));
      await tester.pumpAndSettle();
      expect(tileOf(tester, item).meta, 'Sam did your turn');
      expect(turnNow(rig, item), rig.controller.userId);
    });
  });

  group('the item\'s page', () {
    testWidgets('SO3 whose turn it is, and what comes after Done', (
      tester,
    ) async {
      final (_, item, sam) = await pump(tester);
      await openPage(tester, item);
      expect(find.text('Shared with Sam · take turns'), findsOneWidget);
      expect(find.byKey(const ValueKey('turns-card')), findsOneWidget);
      expect(find.text('Your turn'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.byKey(ValueKey('give-turn-$sam')), findsOneWidget);
      await tapKey(tester, 'item-done');
      expect(find.text('Done · Sam’s turn next · undo'), findsOneWidget);
      expect(find.text('Their turn next'), findsOneWidget);
      expect(find.text('Did it last'), findsOneWidget);
    });

    testWidgets('SO3a the turn can be given to Sam, and taken back', (
      tester,
    ) async {
      final (rig, item, sam) = await pump(tester);
      await openPage(tester, item);
      await tapKey(tester, 'give-turn-$sam');
      expect(find.text('It’s Sam’s turn now'), findsOneWidget);
      expect(turnNow(rig, item), sam);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(turnNow(rig, item), rig.controller.userId);
    });

    testWidgets('SO3a Anyone becomes Take turns and back from the menu', (
      tester,
    ) async {
      final (rig, item, _) = await pump(
        tester,
        turns: false,
        then: (r, item, sam) async {
          // I did it last, so Sam goes first.
          await r.controller.markDone(r.controller.reads.viewFor(item));
        },
      );
      await openPage(tester, item);
      expect(find.byKey(const ValueKey('turns-card')), findsNothing);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-whoDoesIt');
      await tapKey(tester, 'who-turns');
      expect(
        find.text('You take turns now. Sam’s turn first.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('turns-card')), findsOneWidget);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-whoDoesIt');
      await tapKey(tester, 'who-anyone');
      expect(turnNow(rig, item), isNull);
      expect(find.text('Shared with Sam · anyone'), findsOneWidget);
    });

    testWidgets('SO3 the history says who did whose turn', (tester) async {
      final (_, item, _) = await pump(
        tester,
        then: (r, item, sam) async {
          r.fake.memberDid(sam, item.id, _today);
          await r.sync();
        },
      );
      await openPage(tester, item);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('who-did-it')),
          matching: find.text('Sam did your turn'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('editing the item keeps the turns', (tester) async {
      final (rig, item, sam) = await pump(
        tester,
        then: (r, item, sam) => r.controller.setTurns(item, first: sam),
      );
      await openPage(tester, item);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-edit');
      await tester.enterText(
        find.byKey(const ValueKey('name-field')),
        'Take vitamins',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'save');
      expect(rig.controller.reads.itemById(item.id)!.name, 'Take vitamins');
      expect(turnNow(rig, item), sam);
    });
  });

  testWidgets('SO3 the People tab says whose turn it is', (tester) async {
    final (rig, item, sam) = await pump(tester);
    await openTab(tester, 'People');
    expect(find.text('With Sam · take turns'), findsOneWidget);
    expect(find.text('Your turn'), findsOneWidget);
    await rig.controller.setTurns(item, first: sam);
    await tester.pumpAndSettle();
    expect(find.text('Sam’s turn'), findsOneWidget);
  });

  testWidgets('SO3 the widget says whether it is my turn', (tester) async {
    final (rig, item, sam) = await pump(tester);
    String meta() =>
        ((todayWidgetData(rig.controller)['rows']! as List).single
                as Map)['meta']
            as String;
    expect(meta(), startsWith('Your turn · '));
    await rig.controller.setTurns(item, first: sam);
    expect(meta(), startsWith('Not your turn · '));
  });

  testWidgets('SO3 reminders come every other day, and stop for a turn given '
      'away', (tester) async {
    final (rig, item, sam) = await pump(tester);
    final c = rig.controller;
    await c.updateItem(
      item,
      name: item.name,
      schedule: const Schedule(
        Weekdays({1, 2, 3, 4, 5, 6, 7}),
        slots: ['08:00'],
      ),
      reminder: const ReminderChoice(),
      extra: c.reads.itemById(item.id)!.versions.last.extra,
    );
    final port = FakePort();
    await replan(c, port);
    expect(times(port).take(2), [
      DateTime.utc(2026, 12, 10, 8),
      DateTime.utc(2026, 12, 12, 8),
    ]);
    await c.setTurns(c.reads.itemById(item.id)!, first: sam);
    await replan(c, port);
    expect(times(port).first, DateTime.utc(2026, 12, 11, 8));
  });

  test('a reminder says it is your turn', () {
    const daily = Schedule(Weekdays({1, 2, 3, 4, 5, 6, 7}));
    expect(
      reminderLine(daily, clock: '08:00', myTurn: true),
      'Your turn · ${reminderLine(daily, clock: '08:00')}',
    );
  });
}
