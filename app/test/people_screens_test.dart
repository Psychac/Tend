import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/main.dart';
import 'package:tend/social/account_controls.dart';
import 'package:tend/social/fake_social.dart';
import 'package:tend/social/social_model.dart';
import 'package:tend/social/social_server.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/kit/kit.dart';
import 'package:tend/ui/kit/tokens.dart';
import 'package:tend/ui/screens/people/sign_in_screen.dart';
import 'package:tend/ui/screens/settings_screen.dart';
import 'package:tend/ui/shell.dart';
import 'package:tend_data/tend_data.dart' show OutboxChange, OutboxOp;
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart' show make, phoneSize;
import 'support/fixtures.dart' as fx show preset;

/// The People screens (delivery step 19, UX 3.9) over the fake server: the
/// People tab, the Together item page, Add someone, an invite, the Today
/// tile, and the account card in Settings.

/// Thursday 10 Dec 2026, 09:00 UTC.
final _t0 = DateTime.utc(2026, 12, 10, 9);

class Rig {
  Rig._(this.controller, this.fake, this.controls, this.social);

  final TendController controller;
  final FakeSocial fake;
  final FakeAccountControls controls;
  final SocialModel social;

  /// The app with people, after [setup] has added things.
  static Future<Rig> pump(
    WidgetTester tester, {
    bool signedIn = true,
    DateTime Function()? clock,
    SocialPrefs? prefs,
    Future<void> Function(Rig r)? setup,
  }) async {
    phoneSize(tester);
    final store = MemoryStore();
    final c = await make(store: store, clock: clock ?? () => _t0);
    final fake = FakeSocial(me: c.userId, signedIn: signedIn, store: store)
      ..clock = clock ?? () => _t0;
    final controls = FakeAccountControls(fake);
    final social = SocialModel(
      controller: c,
      source: fake,
      server: fake,
      sync: fake,
      prefs: prefs ?? MemorySocialPrefs(),
      controls: controls,
      uploadTries: 2,
      retryWait: Duration.zero,
    );
    addTearDown(social.dispose);
    await social.load();
    final r = Rig._(c, fake, controls, social);
    await setup?.call(r);
    await tester.pumpWidget(TendApp(controller: c, social: social));
    await tester.pumpAndSettle();
    return r;
  }

  Future<Item> add(String preset) =>
      controller.addFromPreset(fx.preset(preset));

  /// [item] done together with Sam, who has joined; the goal is [goal].
  Future<TogetherView> pairWithSam(Item item, {int goal = 20}) async {
    await social.invite(item, goal: PairGoal(goal));
    final pairing = social.together(item)!.pairing.id;
    fake.partnerJoins(pairing, item);
    await social.load();
    return social.together(item)!;
  }
}

/// Sharing, on a [Rig].
extension Sharing on Rig {
  /// [item] shared with Sam, who has joined. Returns Sam's id.
  Future<String> shareWithSam(Item item) async {
    await social.invite(item, kind: InviteKind.shared);
    final sam = fake.memberJoins(item.id);
    await sync();
    return sam;
  }

  /// A sync round, and what the app does after it.
  Future<void> sync() async {
    await fake.round();
    await controller.load();
    await social.load();
  }
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  group('the People tab', () {
    testWidgets('sits between Everything and You, with a way in', (
      tester,
    ) async {
      await Rig.pump(tester, setup: (r) => r.add('gym'));
      expect(find.text('People'), findsOneWidget);
      await openTab(tester, 'People');
      expect(find.byKey(const ValueKey('invite-someone')), findsOneWidget);
      expect(find.byKey(const ValueKey('have-invite')), findsOneWidget);
      expect(find.text('Your people'), findsOneWidget);
    });

    testWidgets('without a social model the app keeps three tabs', (
      tester,
    ) async {
      final c = await make(clock: () => _t0);
      await tester.pumpWidget(TendApp(controller: c));
      await tester.pumpAndSettle();
      expect(find.text('People'), findsNothing);
      expect(find.text('You'), findsOneWidget);
    });

    testWidgets('a dot shows what is new, and looking clears it', (
      tester,
    ) async {
      late Rig rig;
      rig = await Rig.pump(
        tester,
        setup: (r) async {
          final gym = await r.add('gym');
          final v = await r.pairWithSam(gym);
          r.fake.partnerDid(v.pairing.id, LocalDate(2026, 12, 9));
          await r.social.load();
        },
      );
      expect(find.byKey(const ValueKey('tab-dot-2')), findsOneWidget);
      await openTab(tester, 'People');
      expect(find.byKey(const ValueKey('tab-dot-2')), findsNothing);
      expect(rig.social.hasNew, isFalse);
      expect(find.textContaining('Sam did'), findsOneWidget);
    });

    testWidgets('shows a Together item with both counts', (tester) async {
      late Item gym;
      await Rig.pump(
        tester,
        setup: (r) async {
          gym = await r.add('gym');
          final v = await r.pairWithSam(gym, goal: 24);
          r.fake.partnerDid(v.pairing.id, LocalDate(2026, 12, 9));
          await r.social.load();
        },
      );
      await openTab(tester, 'People');
      expect(find.text('${gym.name} with Sam'), findsOneWidget);
      expect(find.text('1 of 24 between you · December'), findsOneWidget);
      await tapKey(tester, 'together-${gym.id}');
      expect(find.byKey(const ValueKey('together-chip')), findsOneWidget);
    });

    testWidgets('Invite picks an item, then Add someone makes the code', (
      tester,
    ) async {
      late Item gym;
      await Rig.pump(tester, setup: (r) async => gym = await r.add('gym'));
      await openTab(tester, 'People');
      await tapKey(tester, 'invite-someone');
      await tapKey(tester, 'share-${gym.id}');
      await tapKey(tester, 'mode-each');
      await tapKey(tester, 'add-someone-next');
      expect(find.byKey(const ValueKey('goal-stepper')), findsOneWidget);
      await tapKey(tester, 'add-someone-next');
      expect(find.byKey(const ValueKey('invite-code')), findsOneWidget);
      expect(find.byKey(const ValueKey('copy-invite')), findsOneWidget);
    });

    testWidgets('SO5 One of us does it asks Who does it?, Both of us still '
        'to come, and makes a shared invite', (tester) async {
      late Item bins;
      late Rig rig;
      rig = await Rig.pump(
        tester,
        setup: (r) async => bins = await r.add('walk'),
      );
      await openTab(tester, 'People');
      await tapKey(tester, 'invite-someone');
      await tapKey(tester, 'share-${bins.id}');
      await tapKey(tester, 'mode-one');
      await tapKey(tester, 'add-someone-next');

      expect(find.text('Who does it?'), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-stepper')), findsNothing);
      expect(find.byKey(const ValueKey('who-anyone')), findsOneWidget);
      expect(find.text('Coming later'), findsOneWidget);
      // Both of us is shown but does nothing when tapped.
      await tester.tap(
        find.byKey(const ValueKey('who-both')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('Who does it?'), findsOneWidget);

      await tapKey(tester, 'add-someone-next');
      final code = tester
          .widget<SelectableText>(find.byKey(const ValueKey('invite-code')))
          .data!;
      expect(rig.fake.kindOfInvite(code), InviteKind.shared);
      expect(
        find.text('Invite someone to share ${bins.name} with you'),
        findsOneWidget,
      );
    });

    testWidgets('We each do it still makes a Together invite', (tester) async {
      late Item gym;
      late Rig rig;
      rig = await Rig.pump(
        tester,
        setup: (r) async => gym = await r.add('gym'),
      );
      await openTab(tester, 'People');
      await tapKey(tester, 'invite-someone');
      await tapKey(tester, 'share-${gym.id}');
      await tapKey(tester, 'mode-one');
      await tapKey(tester, 'mode-each'); // changed their mind
      await tapKey(tester, 'add-someone-next');
      expect(find.byKey(const ValueKey('goal-stepper')), findsOneWidget);
      await tapKey(tester, 'add-someone-next');
      final code = tester
          .widget<SelectableText>(find.byKey(const ValueKey('invite-code')))
          .data!;
      expect(rig.fake.kindOfInvite(code), InviteKind.together);
    });

    testWidgets('an invite code opens the invite, and Join pairs', (
      tester,
    ) async {
      late Rig rig;
      late String token;
      rig = await Rig.pump(
        tester,
        setup: (r) async {
          final walk = await r.add('walk');
          token = r.fake.inviteFrom('Sam', walk, goal: const PairGoal(16));
        },
      );
      await openTab(tester, 'People');
      await tapKey(tester, 'have-invite');
      await tester.enterText(
        find.byKey(const ValueKey('invite-code-field')),
        token,
      );
      await tapKey(tester, 'open-invite');
      expect(find.byKey(const ValueKey('join')), findsOneWidget);
      await tapKey(tester, 'join');
      expect(find.byKey(const ValueKey('see-today')), findsOneWidget);
      await tapKey(tester, 'see-today');
      expect(rig.social.togetherItems, hasLength(1));
      expect(find.textContaining('with Sam'), findsWidgets);
    });

    testWidgets('a shared invite says one of us does it, and Join brings the '
        'item', (tester) async {
      late Rig rig;
      late String token;
      rig = await Rig.pump(
        tester,
        setup: (r) async {
          token = r.fake.sharedInviteFrom('Sam', await r.add('walk'));
          await r.social.open(token);
        },
      );
      final before = rig.controller.items.length;
      await openTab(tester, 'People');
      expect(find.textContaining('one of us does it'), findsOneWidget);
      expect(find.textContaining('we each do it'), findsNothing);
      await tester.tap(find.text('Look'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Sam wants to share'), findsOneWidget);
      expect(find.text('Anyone'), findsOneWidget);
      expect(find.text('Both of you, until one is done'), findsOneWidget);
      expect(find.textContaining('You each do it'), findsNothing);
      expect(find.text('Your own copy'), findsNothing);
      expect(find.textContaining('your count'), findsNothing);

      await tapKey(tester, 'join');
      expect(find.text('You and Sam share it now'), findsOneWidget);
      await tapKey(tester, 'see-today');
      expect(rig.controller.items, hasLength(before + 1));
      expect(rig.controller.items.last.mode, ItemMode.shared);
      expect(rig.social.togetherItems, isEmpty);
      expect(rig.social.waiting, isEmpty);
    });

    testWidgets('a closed invite says so in plain words', (tester) async {
      await Rig.pump(tester, setup: (r) => r.add('gym'));
      await openTab(tester, 'People');
      await tapKey(tester, 'have-invite');
      await tester.enterText(
        find.byKey(const ValueKey('invite-code-field')),
        'no-such-invite',
      );
      await tapKey(tester, 'open-invite');
      expect(find.byKey(const ValueKey('join')), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  group('the item page', () {
    testWidgets('an item done alone offers + Add someone', (tester) async {
      late Item gym;
      await Rig.pump(tester, setup: (r) async => gym = await r.add('gym'));
      await openTab(tester, 'Everything');
      await tester.tap(find.text(gym.name).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('add-someone')), findsOneWidget);
      expect(find.byKey(const ValueKey('together-chip')), findsNothing);
    });

    testWidgets('a Together item shows the month, the week and the note', (
      tester,
    ) async {
      late Item gym;
      late Rig rig;
      rig = await Rig.pump(
        tester,
        setup: (r) async {
          gym = await r.add('gym');
          final v = await r.pairWithSam(gym, goal: 24);
          r.fake.partnerDid(v.pairing.id, LocalDate(2026, 12, 8));
          r.fake.partnerDid(v.pairing.id, LocalDate(2026, 12, 9));
          await r.social.load();
        },
      );
      await openTab(tester, 'Everything');
      await tester.tap(find.text(gym.name).first);
      await tester.pumpAndSettle();
      expect(find.text('Together with Sam'), findsOneWidget);
      expect(find.text('2 of 24 sessions'), findsOneWidget);
      expect(find.text('December, together'), findsOneWidget);
      expect(find.text('22 days left'), findsOneWidget);
      expect(find.byKey(const ValueKey('together-week')), findsOneWidget);
      expect(find.textContaining('never your notes'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-someone')), findsNothing);

      // Leave, from the ⋯ menu: the item is the person's own again.
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-leave');
      await tapKey(tester, 'leave-confirm');
      expect(rig.social.together(gym), isNull);
      expect(find.byKey(const ValueKey('together-chip')), findsNothing);
      expect(find.byKey(const ValueKey('add-someone')), findsOneWidget);
    });
  });

  group('the People tab: Shared (UX 3.9)', () {
    final today = LocalDate(2026, 12, 10);

    /// What the row of [item] says, as read aloud.
    String? rowOf(WidgetTester tester, Item item) => tester
        .widget<CardRow>(find.byKey(ValueKey('shared-${item.id}')))
        .semanticLabel;

    testWidgets('how each stands, by who did it, and Lately says it too', (
      tester,
    ) async {
      late Item item;
      late String sam;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          item = await r.add('vitamins');
          sam = await r.shareWithSam(item);
        },
      );
      await openTab(tester, 'People');
      expect(find.text('one of us does it'), findsOneWidget);
      expect(find.text('Doing it together'), findsNothing);
      expect(find.text('Lately'), findsNothing);
      expect(rowOf(tester, item), '${item.name}. With Sam · anyone. To do');
      // The state ends at the row's right padding.
      final row = tester.getRect(find.byKey(ValueKey('shared-${item.id}')));
      expect(
        tester.getRect(find.text('To do')).right,
        moreOrLessEquals(row.right - Space.x16, epsilon: 1),
      );

      rig.fake.memberDid(sam, item.id, today);
      await rig.sync();
      await tester.pumpAndSettle();
      expect(
        rowOf(tester, item),
        '${item.name}. With Sam · anyone. Done by Sam',
      );
      expect(find.text('Sam did ${item.name}'), findsOneWidget);

      await tapKey(tester, 'shared-${item.id}');
      expect(find.byKey(const ValueKey('shared-chip')), findsOneWidget);
    });

    testWidgets('SY2 done by me', (tester) async {
      late Item item;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          item = await r.add('vitamins');
          await r.shareWithSam(item);
        },
      );
      final c = rig.controller;
      await openTab(tester, 'People');
      await c.markDone(c.reads.viewFor(item));
      await tester.pumpAndSettle();
      expect(rowOf(tester, item), endsWith('Done by you'));
      // One's own is no news.
      expect(find.text('Lately'), findsNothing);
    });

    testWidgets('waiting for someone; a just-me item is not listed', (
      tester,
    ) async {
      late Item item, own;
      await Rig.pump(
        tester,
        setup: (r) async {
          own = await r.add('gym');
          item = await r.add('vitamins');
          await r.social.invite(item, kind: InviteKind.shared);
          await r.sync();
        },
      );
      await openTab(tester, 'People');
      expect(rowOf(tester, item), contains('Waiting for them to join'));
      expect(find.byKey(ValueKey('shared-${own.id}')), findsNothing);
    });

    testWidgets('a finished one-off stays for the day, then goes', (
      tester,
    ) async {
      var now = _t0;
      late Item item;
      final rig = await Rig.pump(
        tester,
        clock: () => now,
        setup: (r) async {
          item = (await r.controller.addItem(
            name: 'Fix the tap',
            schedule: Schedule(OneTime(today)),
          ))!;
          final sam = await r.shareWithSam(item);
          r.fake.memberDid(sam, item.id, today);
          await r.sync();
        },
      );
      await openTab(tester, 'People');
      expect(rowOf(tester, item), endsWith('Done by Sam'));

      now = _t0.add(const Duration(days: 1));
      await rig.sync();
      await tester.pumpAndSettle();
      expect(rig.controller.reads.viewFor(item).done, isTrue);
      expect(find.byKey(ValueKey('shared-${item.id}')), findsNothing);
      expect(find.text('Sam did Fix the tap'), findsOneWidget);
    });

    testWidgets('an archived one goes from the list', (tester) async {
      late Item item;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          item = await r.add('vitamins');
          await r.shareWithSam(item);
        },
      );
      await openTab(tester, 'People');
      await rig.controller.archive(item);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('shared-${item.id}')), findsNothing);
    });
  });

  group('a shared item\'s page (UX 3.9)', () {
    final today = LocalDate(2026, 12, 10);

    Future<void> openPage(WidgetTester tester, Item item) async {
      await openTab(tester, 'Everything');
      await tester.tap(find.text(item.name).first);
      await tester.pumpAndSettle();
    }

    /// [preset], shared with Sam, on its page.
    Future<(Rig, Item, String)> mine(
      WidgetTester tester, {
      String preset = 'vitamins',
      Future<void> Function(Rig r, Item item, String sam)? then,
    }) async {
      late Item item;
      late String sam;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          item = await r.add(preset);
          sam = await r.shareWithSam(item);
          await then?.call(r, item, sam);
        },
      );
      await openPage(tester, item);
      return (rig, item, sam);
    }

    /// An item Sam made and I joined, on its page.
    Future<(Rig, Item)> sams(WidgetTester tester) async {
      late Item item;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          final source = await r.add('vitamins');
          final token = r.fake.sharedInviteFrom('Sam', source);
          await r.controller.purge(source);
          await r.social.join(token);
          item = r.controller.items.single;
        },
      );
      await openPage(tester, item);
      return (rig, item);
    }

    testWidgets('SO6 says who it is shared with, who did it, and the split', (
      tester,
    ) async {
      await mine(
        tester,
        then: (r, item, sam) async {
          r.fake.memberDid(sam, item.id, today);
          await r.sync();
        },
      );
      expect(find.text('Shared with Sam · anyone'), findsOneWidget);
      expect(find.byKey(const ValueKey('add-someone')), findsNothing);
      expect(find.text('You 0 · Sam 1, last 3 months'), findsOneWidget);
      expect(find.byKey(const ValueKey('shared-note')), findsOneWidget);
      // Sam did it: said on the button, which has nothing to undo (SY3).
      expect(find.text('Done by Sam'), findsOneWidget);
      expect(find.text('Nothing due today'), findsNothing);
    });

    testWidgets('done by me from the page, then undone', (tester) async {
      final (rig, item, _) = await mine(tester);
      await tapKey(tester, 'item-done');
      expect(find.text('Done today · tap to undo'), findsOneWidget);
      expect(find.text('You 1, last 3 months'), findsOneWidget);
      await tapKey(tester, 'item-done');
      expect(rig.controller.reads.viewFor(item).isDue, isTrue);
    });

    testWidgets('a chore\'s card says who did it, not Done before', (
      tester,
    ) async {
      await mine(
        tester,
        preset: 'plants',
        then: (r, item, sam) async {
          r.fake.memberDid(sam, item.id, today);
          await r.sync();
        },
      );
      expect(find.text('Done before'), findsNothing);
      expect(find.byKey(const ValueKey('who-did-it')), findsOneWidget);
      expect(find.text('Done by Sam'), findsWidgets);
    });

    testWidgets('L2c a pause says it is for both', (tester) async {
      final (rig, item, _) = await mine(tester);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-pause');
      expect(find.textContaining('paused for Sam too'), findsOneWidget);
      await tapKey(tester, 'pause-open');
      await tapKey(tester, 'pause-confirm');
      expect(find.text('${item.name} paused for both'), findsOneWidget);
      expect(rig.controller.reads.isPaused(item), isTrue);
    });

    testWidgets('L3 the creator deletes it for both, after being asked', (
      tester,
    ) async {
      final (rig, item, _) = await mine(tester);
      await tapKey(tester, 'item-menu');
      expect(find.byKey(const ValueKey('menu-leave')), findsNothing);
      expect(find.text('Archive for both'), findsOneWidget);
      await tapKey(tester, 'menu-delete');
      expect(find.textContaining('can’t be undone'), findsOneWidget);
      expect(rig.controller.reads.itemById(item.id), isNotNull);
      await tapKey(tester, 'delete-confirm');
      expect(rig.controller.reads.itemById(item.id), isNull);
      expect(find.text('Deleted “${item.name}”.'), findsOneWidget);
      expect(find.text('Not found'), findsNothing);
    });

    testWidgets('SO2 a member leaves instead: it goes from their phone', (
      tester,
    ) async {
      final (rig, item) = await sams(tester);
      expect(find.text('Shared with Sam · anyone'), findsOneWidget);
      await tapKey(tester, 'item-menu');
      expect(find.byKey(const ValueKey('menu-delete')), findsNothing);
      await tapKey(tester, 'menu-leave');
      await tapKey(tester, 'leave-confirm');
      expect(rig.fake.calls, contains('leave_item'));
      expect(rig.controller.reads.itemById(item.id), isNull);
      expect(find.text('You left “${item.name}”.'), findsOneWidget);
    });

    testWidgets('SO2 leaving takes a while: it says so, and Back meanwhile '
        'closes only this page', (tester) async {
      final (rig, item) = await sams(tester);
      final hold = rig.fake.hold = Completer<void>();
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-leave');
      await tapKey(tester, 'leave-confirm');
      expect(find.text('Leaving “${item.name}”…'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      hold.complete();
      await tester.pumpAndSettle();
      expect(rig.controller.reads.itemById(item.id), isNull);
      expect(find.text('You left “${item.name}”.'), findsOneWidget);
      // The app is still there, on the page it was opened from.
      expect(find.byType(Shell), findsOneWidget);
    });

    testWidgets('SO2 leaving offline says so and changes nothing', (
      tester,
    ) async {
      final (rig, item) = await sams(tester);
      rig.fake.offline = true;
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-leave');
      await tapKey(tester, 'leave-confirm');
      expect(find.textContaining('No connection'), findsOneWidget);
      expect(rig.controller.reads.itemById(item.id), isNotNull);
    });

    testWidgets('SY4 a member may edit it, told it changes for Sam too', (
      tester,
    ) async {
      final (rig, item) = await sams(tester);
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-edit');
      expect(find.textContaining('changes for Sam too'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('name-field')),
        'Take vitamins',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'save');
      final edited = rig.controller.reads.itemById(item.id)!;
      expect(edited.name, 'Take vitamins');
      expect(edited.createdBy, item.createdBy);
      expect(edited.mode, ItemMode.shared);
    });

    testWidgets('SO1 nobody joined: the invite can be made again, as Shared', (
      tester,
    ) async {
      late Item item;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          item = await r.add('vitamins');
          await r.social.invite(item, kind: InviteKind.shared);
        },
      );
      await openPage(tester, item);
      expect(find.byKey(const ValueKey('shared-waiting')), findsOneWidget);
      await tapKey(tester, 'add-someone');
      expect(find.byKey(const ValueKey('mode-each')), findsNothing);
      expect(find.byKey(const ValueKey('who-anyone')), findsOneWidget);
      await tapKey(tester, 'add-someone-next');
      final code = tester
          .widget<SelectableText>(find.byKey(const ValueKey('invite-code')))
          .data!;
      expect(rig.fake.kindOfInvite(code), InviteKind.shared);
    });
  });

  group('cheers (SO11)', () {
    testWidgets('SO11 Cheer beside Done sends one, once a day, into Lately', (
      tester,
    ) async {
      late Item gym;
      late Rig rig;
      rig = await Rig.pump(
        tester,
        setup: (r) async {
          gym = await r.add('gym');
          await r.pairWithSam(gym);
        },
      );
      await openTab(tester, 'Everything');
      await tester.tap(find.text(gym.name).first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Cheer Sam on'), findsOneWidget);

      await tapKey(tester, 'cheer');
      expect(find.text('Cheer sent to Sam'), findsOneWidget);
      expect(rig.fake.calls.where((c) => c == 'addCheer'), hasLength(1));
      expect(find.bySemanticsLabel('You cheered Sam on today'), findsOneWidget);

      // A second tap the same day sends nothing.
      await tapKey(tester, 'cheer');
      expect(rig.fake.calls.where((c) => c == 'addCheer'), hasLength(1));
      // Nor does it count: the pair's total is unchanged.
      expect(rig.social.together(gym)!.total, 0);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await openTab(tester, 'People');
      expect(find.text('You cheered Sam on ${gym.name}'), findsOneWidget);
      // One's own cheer is not news.
      expect(rig.social.hasNew, isFalse);
    });

    testWidgets('SO11 a cheer from the partner shows in Lately, as news', (
      tester,
    ) async {
      late Item gym;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          gym = await r.add('gym');
          final v = await r.pairWithSam(gym);
          r.fake.partnerCheers(v.pairing.id);
          await r.social.load();
        },
      );
      expect(rig.social.hasNew, isTrue);
      await openTab(tester, 'People');
      expect(find.text('Sam cheered you on ${gym.name}'), findsOneWidget);
    });

    testWidgets('no Cheer while the invite waits', (tester) async {
      late Item gym;
      await Rig.pump(
        tester,
        setup: (r) async {
          gym = await r.add('gym');
          await r.social.invite(gym, goal: const PairGoal(20));
        },
      );
      await openTab(tester, 'Everything');
      await tester.tap(find.text(gym.name).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('together-waiting')), findsOneWidget);
      expect(find.byKey(const ValueKey('cheer')), findsNothing);
    });
  });

  group('Today', () {
    testWidgets('a Together tile shows Sam and the pair’s count', (
      tester,
    ) async {
      late Item gym;
      await Rig.pump(
        tester,
        setup: (r) async {
          gym = await r.add('gym');
          final v = await r.pairWithSam(gym, goal: 24);
          r.fake.partnerDid(v.pairing.id, LocalDate(2026, 12, 9));
          await r.social.load();
        },
      );
      final tile = find.ancestor(
        of: find.text('1 of 24 with Sam'),
        matching: find.byType(ItemTile),
      );
      expect(tile, findsOneWidget);
      expect(tester.widget<ItemTile>(tile).name, gym.name);
      expect(
        find.descendant(of: tile, matching: find.text('SA')),
        findsOneWidget,
      );
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('Done. Sam will see 2 of 24.'), findsOneWidget);
    });

    final today = LocalDate(2026, 12, 10);

    /// The app with "Vitamins" (every day) shared with Sam, and its tile.
    Future<(Rig, Item, String, Finder)> pumpShared(WidgetTester tester) async {
      late Item item;
      late String sam;
      final rig = await Rig.pump(
        tester,
        setup: (r) async {
          item = await r.add('vitamins');
          sam = await r.shareWithSam(item);
        },
      );
      return (
        rig,
        item,
        sam,
        find.byWidgetPredicate((w) => w is ItemTile && w.name == item.name),
      );
    }

    ItemTile tileOf(WidgetTester tester, Finder f) => tester.widget(f);

    /// A done group folds: opens it again.
    Future<void> unfold(WidgetTester tester) async {
      await tester.tap(find.textContaining('done · Show'));
      await tester.pumpAndSettle();
    }

    testWidgets('a shared tile shows Sam; Done says it is done for both', (
      tester,
    ) async {
      final (rig, item, _, tile) = await pumpShared(tester);
      expect(tileOf(tester, tile).meta, 'With Sam · anyone');
      expect(
        find.descendant(of: tile, matching: find.text('SA')),
        findsOneWidget,
      );
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('Done for you both. Sam will see it.'), findsOneWidget);
      await unfold(tester);
      expect(tileOf(tester, tile).meta, 'Done for you both');

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('${item.name} not done'), findsOneWidget);
      expect(rig.controller.reads.viewFor(item).isDue, isTrue);
    });

    testWidgets('SY3 done by Sam: the tile says so, and a tap undoes nothing', (
      tester,
    ) async {
      final (rig, item, sam, tile) = await pumpShared(tester);
      rig.fake.memberDid(sam, item.id, today);
      await rig.sync();
      await tester.pumpAndSettle();
      await unfold(tester);
      expect(tileOf(tester, tile).meta, 'Done by Sam');
      expect(tileOf(tester, tile).semanticLabel, '${item.name}. Done by Sam');
      final before = rig.controller.data.entries.length;
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('Only Sam can undo this.'), findsOneWidget);
      expect(rig.controller.data.entries, hasLength(before));
      expect(tileOf(tester, tile).done, isTrue);
    });

    testWidgets('SY2 both did it: Sam was first, and undoing mine leaves it '
        'done', (tester) async {
      final (rig, item, sam, tile) = await pumpShared(tester);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      rig.fake.memberDid(
        sam,
        item.id,
        today,
        recordedAt: _t0.subtract(const Duration(hours: 1)),
      );
      await rig.sync();
      await tester.pumpAndSettle();
      await unfold(tester);
      expect(tileOf(tester, tile).meta, 'Done by Sam');

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('Still done: Sam did it too'), findsOneWidget);
      expect(tileOf(tester, tile).done, isTrue);
      expect(rig.controller.reads.doneToday(item), isNull);
    });

    testWidgets('shared but nobody joined yet: an ordinary tile', (
      tester,
    ) async {
      late Item item;
      await Rig.pump(
        tester,
        setup: (r) async {
          item = await r.add('vitamins');
          await r.social.invite(item, kind: InviteKind.shared);
        },
      );
      final tile = find.byWidgetPredicate(
        (w) => w is ItemTile && w.name == item.name,
      );
      expect(tileOf(tester, tile).badge, isNull);
      expect(tileOf(tester, tile).meta, isNot(contains('With')));
    });
  });

  group('Settings: the account', () {
    Future<void> openSettings(WidgetTester tester) async {
      await openTab(tester, 'You');
      await tapKey(tester, 'settings');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('account-card')),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('QS83 another account\'s data here: erase, then sign in', (
      tester,
    ) async {
      final r = await Rig.pump(tester, signedIn: false);
      r.controls.otherAccountHere = true;
      await openSettings(tester);
      await tapKey(tester, 'sign-in');
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-name')),
        'Alex',
      );
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-email')),
        'alex@example.com',
      );
      await tapKey(tester, 'send-code');
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-code')),
        '12345678',
      );
      await tapKey(tester, 'verify-code');
      expect(r.social.signedIn, isFalse);
      await tapKey(tester, 'erase-phone');
      expect(find.text('Erase this phone’s data?'), findsOneWidget);
      await tapKey(tester, 'erase-confirm');
      expect(r.controls.erased, 1);
      expect(find.byKey(const ValueKey('erase-phone')), findsNothing);

      // Back to the start: a new code signs in.
      await tapKey(tester, 'send-code');
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-code')),
        '12345678',
      );
      await tapKey(tester, 'verify-code');
      expect(r.social.signedIn, isTrue);
    });

    testWidgets('signed out: sign in with an emailed code', (tester) async {
      final r = await Rig.pump(tester, signedIn: false);
      await openSettings(tester);
      expect(find.textContaining('Not signed in'), findsOneWidget);
      await tapKey(tester, 'sign-in');

      await tester.enterText(
        find.byKey(const ValueKey('sign-in-name')),
        'Alex',
      );
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-email')),
        'alex@example.com',
      );
      await tapKey(tester, 'send-code');
      expect(r.controls.sentTo, ['alex@example.com']);

      await tester.enterText(
        find.byKey(const ValueKey('sign-in-code')),
        FakeAccountControls.wrongCode,
      );
      await tapKey(tester, 'verify-code');
      expect(find.byKey(const ValueKey('sign-in-error')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('sign-in-code')),
        '12345678', // Supabase's default length is now 8 (22 Dec 2026)
      );
      await tapKey(tester, 'verify-code');
      expect(r.social.signedIn, isTrue);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('account-card')),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Up to date'), findsOneWidget);
      expect(find.byKey(const ValueKey('sign-out')), findsOneWidget);
    });

    Future<void> askForCode(WidgetTester tester) async {
      await openSettings(tester);
      await tapKey(tester, 'sign-in');
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-name')),
        'Alex',
      );
      await tester.enterText(
        find.byKey(const ValueKey('sign-in-email')),
        'alex@example.com',
      );
      await tapKey(tester, 'send-code');
    }

    /// The app started again on the same phone, as `main` does it.
    Future<Rig> restart(
      WidgetTester tester,
      SocialPrefs prefs, {
      Duration later = Duration.zero,
    }) async {
      await tester.pumpWidget(const SizedBox());
      final r = await Rig.pump(
        tester,
        signedIn: false,
        prefs: prefs,
        clock: () => _t0.add(later),
      );
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      unawaited(resumeSignIn(nav, r.social));
      await tester.pumpAndSettle();
      return r;
    }

    final codeField = find.byKey(const ValueKey('sign-in-code'));

    testWidgets('Android closes Tend while the person is in their email: '
        'it opens on the code again', (tester) async {
      final prefs = MemorySocialPrefs();
      await Rig.pump(tester, signedIn: false, prefs: prefs);
      await askForCode(tester);

      final r = await restart(tester, prefs, later: const Duration(minutes: 5));
      expect(find.textContaining('alex@example.com'), findsOneWidget);
      expect(r.controls.sentTo, isEmpty, reason: 'the first code still works');
      await tester.enterText(codeField, '12345678');
      await tapKey(tester, 'verify-code');
      expect(r.social.signedIn, isTrue);
      expect(prefs.pending, isNull);
    });

    testWidgets('closed while it signs in: only that screen closes', (
      tester,
    ) async {
      final r = await Rig.pump(tester, signedIn: false);
      await askForCode(tester);
      final hold = r.controls.hold = Completer<void>();
      await tester.enterText(codeField, '12345678');
      await tapKey(tester, 'verify-code');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      hold.complete();
      await tester.pumpAndSettle();
      expect(r.social.signedIn, isTrue);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('the name not taken: signed in, and sent at the next start', (
      tester,
    ) async {
      final prefs = MemorySocialPrefs();
      final r = await Rig.pump(tester, signedIn: false, prefs: prefs);
      r.controls.nameFails = true;
      await askForCode(tester);
      await tester.enterText(codeField, '12345678');
      await tapKey(tester, 'verify-code');
      expect(r.social.signedIn, isTrue);
      expect(prefs.pending?.name, 'Alex');

      await tester.pumpWidget(const SizedBox());
      final next = await Rig.pump(tester, prefs: prefs);
      expect(next.social.pendingSignIn, isNull, reason: 'no code to ask for');
      await next.social.finishSignIn();
      expect(next.controls.names, ['Alex']);
      expect(prefs.pending, isNull);
    });

    testWidgets('a code that has run out is forgotten', (tester) async {
      final prefs = MemorySocialPrefs();
      await Rig.pump(tester, signedIn: false, prefs: prefs);
      await askForCode(tester);
      await restart(tester, prefs, later: const Duration(hours: 1));
      expect(codeField, findsNothing);
      expect(prefs.pending, isNull);
    });

    testWidgets('closed by the person: not opened at the next start, but '
        'the code is still asked for', (tester) async {
      final prefs = MemorySocialPrefs();
      await Rig.pump(tester, signedIn: false, prefs: prefs);
      await askForCode(tester);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await restart(tester, prefs);
      expect(codeField, findsNothing);
      await openSettings(tester);
      await tapKey(tester, 'sign-in');
      expect(codeField, findsOneWidget);

      await tapKey(tester, 'other-email');
      expect(find.byKey(const ValueKey('sign-in-email')), findsOneWidget);
      expect(prefs.pending, isNull);
    });

    testWidgets('asked again too soon: says how long, and takes the code '
        'already sent', (tester) async {
      final r = await Rig.pump(tester, signedIn: false);
      r.controls.tooSoon = const Duration(seconds: 18);
      await askForCode(tester);
      expect(find.textContaining('in 18 seconds'), findsOneWidget);
      await tester.enterText(codeField, '12345678');
      await tapKey(tester, 'verify-code');
      expect(r.social.signedIn, isTrue);
    });

    testWidgets('refused changes: keep them on this phone', (tester) async {
      final r = await Rig.pump(tester);
      r.controls.refusedChanges = [
        OutboxChange(
          seq: 1,
          txId: 'tx',
          table: 'entries',
          rowId: 'row',
          op: OutboxOp.values.first,
          data: const {},
          itemId: null,
          createdAt: _t0,
        ),
      ];
      await openSettings(tester);
      expect(find.text('Some changes couldn’t be shared'), findsOneWidget);
      await tapKey(tester, 'keep-here');
      expect(find.text('Up to date'), findsOneWidget);
      expect(r.controls.refusedChanges, isEmpty);
    });

    testWidgets('sign out asks first, then stops sharing', (tester) async {
      final r = await Rig.pump(tester);
      await openSettings(tester);
      await tapKey(tester, 'sign-out');
      await tapKey(tester, 'sign-out-confirm');
      expect(r.social.signedIn, isFalse);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('account-card')),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sign-in')), findsOneWidget);
    });
  });
}
