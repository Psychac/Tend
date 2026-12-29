import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';
import 'package:tend/data/store.dart';
import 'package:tend/platform/config.dart';
import 'package:tend/social/fake_social.dart';
import 'package:tend/social/social_model.dart';
import 'package:tend/social/social_server.dart';
import 'package:tend/state/controller.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart' show make, preset;

/// The social model (delivery step 18) over the fake: what the People
/// screens read, and inviting, joining and leaving (tech spec 9.10).

final _t0 = DateTime.utc(2026, 12, 10, 9);

class Rig {
  Rig._(this.controller, this.fake, this.prefs, this.social);

  static Future<Rig> start({bool signedIn = true}) async {
    final store = MemoryStore();
    final c = await make(store: store, clock: () => _t0);
    final fake = FakeSocial(me: c.userId, signedIn: signedIn, store: store)
      ..clock = () => _t0;
    final prefs = MemorySocialPrefs();
    final social = SocialModel(
      controller: c,
      source: fake,
      server: fake,
      sync: fake,
      prefs: prefs,
      uploadTries: 2,
      retryWait: Duration.zero,
    );
    await social.load();
    return Rig._(c, fake, prefs, social);
  }

  final TendController controller;
  final FakeSocial fake;
  final MemorySocialPrefs prefs;
  final SocialModel social;

  Future<Item> gym() => controller.addFromPreset(preset('gym'));
}

void main() {
  group('inviting (UX 3.9, 9.10)', () {
    test(
      'SO7 an invite uploads the item first, then starts the pair',
      () async {
        final r = await Rig.start();
        final item = await r.gym();
        r.fake.notUploaded.add(item.id);

        final token = await r.social.invite(item, goal: const PairGoal(20));
        expect(token, isNotEmpty);
        expect(r.fake.calls, ['round', 'create_invite', 'round']);
        final v = r.social.together(item)!;
        expect(v.waiting, isTrue);
        expect(v.goal!.perMonth, 20);
      },
    );

    test('signed out, inviting asks for sign-in and calls nothing', () async {
      final r = await Rig.start(signedIn: false);
      final item = await r.gym();
      await expectLater(
        r.social.invite(item),
        throwsA(_failure(SocialFailure.signedOut)),
      );
      expect(r.fake.calls, isEmpty);
    });

    test('offline, inviting says so once the item could not go up', () async {
      final r = await Rig.start();
      final item = await r.gym();
      r.fake
        ..notUploaded.add(item.id)
        ..offline = true;
      await expectLater(
        r.social.invite(item),
        throwsA(_failure(SocialFailure.offline)),
      );
      expect(r.fake.calls.where((c) => c == 'create_invite'), isEmpty);
    });

    test('SO8 once the partner joins, their copy and sessions show', () async {
      final r = await Rig.start();
      final item = await r.gym();
      await r.social.invite(item, goal: const PairGoal(20));
      final pairing = r.social.together(item)!.pairing.id;

      r.fake.partnerJoins(pairing, item, name: 'Sam');
      r.fake.partnerDid(pairing, LocalDate(2026, 12, 9));
      r.fake.partnerDid(pairing, LocalDate(2026, 12, 10));
      await r.social.load();

      final v = r.social.together(item)!;
      expect(v.partnerName, 'Sam');
      expect(v.partnerItem!.name, item.name);
      expect((v.mine, v.theirs), (0, 2));
      expect(r.social.togetherItems.map((v) => v.item.id), [item.id]);
      expect(r.social.people.map((p) => p.displayName), ['Sam']);
    });
  });

  test(
    'QS99 a Together view is worked out once until something changes',
    () async {
      final r = await Rig.start();
      final item = await r.gym();
      await r.social.invite(item, goal: const PairGoal(20));
      final pairing = r.social.together(item)!.pairing.id;
      r.fake.partnerJoins(pairing, item, name: 'Sam');
      r.fake.partnerDid(pairing, LocalDate(2026, 12, 9));
      await r.social.load();

      final v = r.social.together(item)!;
      expect(identical(r.social.together(item), v), isTrue);
      expect(v.theirs, 1);

      // The partner did more: new social data, a new view.
      r.fake.partnerDid(pairing, LocalDate(2026, 12, 10));
      await r.social.load();
      final after = r.social.together(item)!;
      expect(identical(after, v), isFalse);
      expect(after.theirs, 2);

      // My own tap: new entries, a new view.
      await r.controller.markDone(r.controller.reads.viewFor(item));
      expect(r.social.together(item)!.mine, 1);
    },
  );

  group('an invite, the other person\'s side (UX 3.9)', () {
    test('a link opens as a preview and waits on the People tab', () async {
      final r = await Rig.start();
      final theirs = await r.gym();
      final token = r.fake.inviteFrom('Priya', theirs);

      final (got, p) = await r.social.open('https://tend.example/i/$token');
      expect(got, token);
      expect(p.inviterName, 'Priya');
      expect(p.canJoin, isTrue);
      expect(r.social.waiting.single.token, token);
      expect(r.social.hasNew, isTrue);
      expect(await r.prefs.invites(), {token: null});
    });

    test('Not now drops it and tells the other person nothing', () async {
      final r = await Rig.start();
      final token = r.fake.inviteFrom('Priya', await r.gym());
      await r.social.open(token);
      r.fake.calls.clear();

      await r.social.notNow(token);
      expect(r.social.waiting, isEmpty);
      expect(await r.prefs.invites(), isEmpty);
      expect(r.fake.calls, isEmpty);
    });

    test('a code that is no invite opens nothing', () async {
      final r = await Rig.start();
      final (token, p) = await r.social.open('  ');
      expect((token, p.state), ('', InviteState.unknown));
      final (_, unknown) = await r.social.open('no-such-invite');
      expect(unknown.canJoin, isFalse);
      expect(r.social.waiting, isEmpty);
    });

    test('SO7 joining makes the person\'s own copy and pairs it', () async {
      final r = await Rig.start();
      final source = await r.gym();
      final token = r.fake.inviteFrom(
        'Priya',
        source,
        goal: const PairGoal(24),
      );
      await r.social.open(token);
      final before = r.controller.items.length;

      final copyId = await r.social.join(token);
      expect(r.controller.items, hasLength(before + 1));
      final copy = r.controller.reads.itemById(copyId!)!;
      expect(copy.name, source.name);
      expect(
        copy.versions.last.schedule.toJson(),
        source.versions.last.schedule.toJson(),
      );
      final v = r.social.together(copy)!;
      expect(v.partnerName, 'Priya');
      expect(v.goal!.perMonth, 24);
      expect(r.social.waiting, isEmpty);
      expect(await r.prefs.invites(), isEmpty);
    });

    test('VR2 a joined copy, and a shared item, keep what differs by '
        'weekday', () async {
      final r = await Rig.start();
      final source = (await r.controller.addItem(
        name: 'Run',
        schedule: const Schedule(
          Weekdays({2, 4, 6}),
          variations: Variations.byWeekday({6: 'Long run'}),
        ),
        tracks: [
          amountTrack(5, 'km', byDay: {6: 10}),
        ],
      ))!;
      final sent = source.versions.single;

      final together = r.fake.inviteFrom('Priya', source);
      await r.social.open(together);
      final copyId = await r.social.join(together);
      final shared = r.fake.sharedInviteFrom('Sam', source);
      await r.social.open(shared);
      final before = {for (final i in r.controller.items) i.id};
      await r.social.join(shared);
      final joined = r.controller.items.singleWhere(
        (i) => !before.contains(i.id),
      );

      for (final item in [r.controller.reads.itemById(copyId!)!, joined]) {
        final got = item.versions.last;
        expect(got.schedule.variations!.names, {6: 'Long run'});
        expect(got.tracks.single.target!.dayOverrides, {6: 10});
      }

      // What the server sends before joining is read the same way.
      final preview = InvitePreview.fromJson(
        jsonDecode(
          jsonEncode({
            'state': 'open',
            'kind': 'together',
            'item': {'name': 'Run'},
            'version': {
              'schedule': sent.schedule.toJson(),
              'tracks': [for (final t in sent.tracks) t.toJson()],
            },
          }),
        ),
      );
      expect(preview.schedule!.variations!.names, {6: 'Long run'});
      expect(preview.tracks!.single.target!.dayOverrides, {6: 10});
    });

    test('joining again after a failure never makes a second copy', () async {
      final r = await Rig.start();
      final token = r.fake.inviteFrom('Priya', await r.gym());
      await r.social.open(token);
      final before = r.controller.items.length;

      r.fake.offline = true; // the copy is made, but cannot go up
      await expectLater(
        r.social.join(token),
        throwsA(_failure(SocialFailure.offline)),
      );
      expect(r.controller.items, hasLength(before + 1));

      r.fake.offline = false;
      final copyId = await r.social.join(token);
      expect(r.controller.items, hasLength(before + 1));
      expect(
        r.social.together(r.controller.reads.itemById(copyId!)!),
        isNotNull,
      );
    });

    test('SO5 joining a shared item brings the inviter\'s item, not a copy, '
        'with reminders of my own (TX90)', () async {
      final r = await Rig.start();
      final item = await r.gym();
      final theirs = Reminder(
        id: 'priyas',
        itemId: item.id,
        rule: const AtSlot('07:00', offsetMinutes: -15),
        updatedAt: _t0,
      );
      final token = r.fake.sharedInviteFrom('Priya', item, reminders: [theirs]);
      await r.social.open(token);
      final before = {for (final i in r.controller.items) i.id};

      expect(await r.social.join(token), isNull);
      final joined = r.controller.items.singleWhere(
        (i) => !before.contains(i.id),
      );
      expect((joined.name, joined.mode), (item.name, ItemMode.shared));
      expect(joined.createdBy, isNot(r.controller.userId));
      expect(joined.versions, isNotEmpty);
      final mine = r.controller.data.reminders.singleWhere(
        (x) => x.itemId == joined.id,
      );
      expect(mine.id, isNot('priyas'));
      expect(mine.rule.toJson(), theirs.rule.toJson());
      expect(r.social.waiting, isEmpty);
      expect(await r.prefs.invites(), isEmpty);
    });

    test('a shared invite that could not be accepted offline still waits, '
        'and joins later', () async {
      final r = await Rig.start();
      final token = r.fake.sharedInviteFrom('Priya', await r.gym());
      await r.social.open(token);
      final before = r.controller.items.length;

      r.fake.offline = true;
      await expectLater(
        r.social.join(token),
        throwsA(_failure(SocialFailure.offline)),
      );
      expect(r.social.waiting.single.token, token);
      expect(r.controller.items, hasLength(before));

      r.fake.offline = false;
      await r.social.join(token);
      expect(r.controller.items, hasLength(before + 1));
    });

    test('a used invite cannot be joined', () async {
      final r = await Rig.start();
      final item = await r.gym();
      final token = r.fake.inviteFrom('Priya', item);
      await r.social.open(token);
      await r.social.join(token);
      await expectLater(
        r.social.join(token),
        throwsA(_failure(SocialFailure.inviteClosed)),
      );
    });

    test(
      'invites kept from before are read again, closed ones dropped',
      () async {
        final r = await Rig.start();
        final open = r.fake.inviteFrom('Priya', await r.gym());
        r.prefs.saved = {open: null, 'gone': null};
        await r.social.loadWaiting();
        expect(r.social.waiting.map((w) => w.token), [open]);
        expect(await r.prefs.invites(), {open: null});
      },
    );
  });

  group('leaving and lately', () {
    test('SO10 leaving ends the pair; the item stays the person\'s', () async {
      final r = await Rig.start();
      final item = await r.gym();
      await r.social.invite(item);
      final v = r.social.together(item)!;
      r.fake.partnerJoins(v.pairing.id, item);
      await r.social.load();

      await r.social.leave(r.social.together(item)!);
      expect(r.social.together(item), isNull);
      expect(r.controller.reads.itemById(item.id), isNotNull);
    });

    test('SO10 the partner leaving ends it too, quietly', () async {
      final r = await Rig.start();
      final item = await r.gym();
      await r.social.invite(item);
      final pairing = r.social.together(item)!.pairing.id;
      r.fake.partnerJoins(pairing, item);
      r.fake.partnerLeaves(pairing);
      await r.social.load();
      expect(r.social.together(item), isNull);
    });

    test('what the partner did is new until the tab is looked at', () async {
      final r = await Rig.start();
      final item = await r.gym();
      await r.social.invite(item);
      final pairing = r.social.together(item)!.pairing.id;
      r.fake.partnerJoins(pairing, item, name: 'Sam');
      await r.social.load();
      expect(r.social.hasNew, isFalse);

      r.fake.partnerDid(pairing, LocalDate(2026, 12, 10));
      await r.social.load();
      expect(r.social.lately.single.personName, 'Sam');
      expect(r.social.hasNew, isTrue);
      await r.social.markSeen();
      expect(r.social.hasNew, isFalse);
    });

    test('QS57 lately is built once per change of the data', () async {
      final r = await Rig.start();
      final item = await r.gym();
      await r.social.invite(item);
      final pairing = r.social.together(item)!.pairing.id;
      r.fake.partnerJoins(pairing, item, name: 'Sam');
      r.fake.partnerDid(pairing, LocalDate(2026, 12, 10));
      await r.social.load();
      final first = r.social.lately;
      expect(identical(r.social.lately, first), isTrue);
      r.fake.partnerDid(pairing, LocalDate(2026, 12, 11));
      await r.social.load();
      expect(identical(r.social.lately, first), isFalse);
      expect(r.social.lately, hasLength(2));
    });
  });

  group('the wire (9.10)', () {
    test('an invite token from a code or a link', () {
      expect(parseInviteToken('abc123def'), 'abc123def');
      expect(parseInviteToken(' abc123def\n'), 'abc123def');
      expect(parseInviteToken('https://tend.example/i/abc123def'), 'abc123def');
      // The whole message the app shares, pasted as it is.
      expect(
        parseInviteToken(
          'Do “Gym” with me on Tend: ${TendConfig.defaultInviteSite}/i/abc123def',
        ),
        'abc123def',
      );
      expect(
        parseInviteToken('https://tend.example/?invite=abc123def'),
        'abc123def',
      );
      expect(parseInviteToken('tend://invite/abc123def'), 'abc123def');
      expect(parseInviteToken('hi'), isNull);
      expect(parseInviteToken('not a code at all'), isNull);
    });

    test('invite_preview\'s answer reads into a preview', () {
      final p = InvitePreview.fromJson({
        'state': 'open',
        'kind': 'together',
        'expires_at': '2026-12-17T09:00:00+00:00',
        'inviter': 'Priya',
        'item': {
          'name': 'Gym',
          'colour': 'blue',
          'icon': 'gym',
          'structure': 'simple',
          'timezone': 'Asia/Kolkata',
          'preset_id': 'gym',
        },
        'version': {
          'schedule': Schedule(Every(1, EveryUnit.day, LocalDate(2026, 12, 1)))
              .toJson(),
          'tracks': [Track.check().toJson()],
        },
        'goal': {'perMonth': 24},
      });
      expect(p.canJoin, isTrue);
      expect(
        (p.inviterName, p.itemName, p.goal?.perMonth),
        ('Priya', 'Gym', 24),
      );
      expect(p.expiresAt, DateTime.utc(2026, 12, 17, 9));
      expect(InvitePreview.fromJson({'state': 'used'}).canJoin, isFalse);
      expect(InvitePreview.fromJson('nonsense').state, InviteState.unknown);
      expect(
        InvitePreview.fromJson({
          'state': 'open',
          'kind': 'together',
          'item': {'name': 'Gym'},
          'version': {
            'schedule': {'kind': 'from the future'},
          },
        }).canJoin,
        isFalse,
      );
    });

    test('calls send what the functions take', () async {
      final sent = <(String, Map<String, Object?>)>[];
      final server = SupabaseSocialServer.withRpc((fn, params) async {
        sent.add((fn, params));
        return fn == 'create_invite' ? 'tok123' : null;
      });
      expect(
        await server.createInvite(
          'i1',
          InviteKind.together,
          goal: const PairGoal(20),
        ),
        'tok123',
      );
      await server.acceptInvite('tok123', copyItemId: 'i2');
      await server.leavePairing('p1');
      await server.leaveItem('i3');
      expect(
        [
          for (final (fn, params) in sent) [fn, params],
        ],
        [
          [
            'create_invite',
            {
              'p_item_id': 'i1',
              'p_kind': 'together',
              'p_goal': {'perMonth': 20},
            },
          ],
          [
            'accept_invite',
            {'p_token': 'tok123', 'p_item_id': 'i2'},
          ],
          [
            'leave_pairing',
            {'p_pairing_id': 'p1'},
          ],
          [
            'leave_item',
            {'p_item_id': 'i3'},
          ],
        ],
      );
    });

    test('refusals become what a screen can say', () {
      SocialFailure of(String code, String message) =>
          SupabaseSocialServer.errorOf(
            PostgrestException(message: message, code: code),
          ).failure;
      expect(of('P0002', 'unknown invite'), SocialFailure.inviteClosed);
      expect(
        of('23514', 'this invite has been used'),
        SocialFailure.inviteClosed,
      );
      expect(
        of('23514', 'this invite has expired'),
        SocialFailure.inviteClosed,
      );
      expect(
        of('23514', 'this is your own invite'),
        SocialFailure.inviteClosed,
      );
      expect(
        of('23514', 'the inviter is no longer doing this item'),
        SocialFailure.notAvailable,
      );
      expect(
        of('23514', 'your copy is already kept together with someone'),
        SocialFailure.notAvailable,
      );
      expect(of('42501', 'sign in first'), SocialFailure.signedOut);
      expect(of('PGRST301', 'JWT expired'), SocialFailure.signedOut);
      expect(of('503', 'unavailable'), SocialFailure.offline);
      expect(of('40001', 'serialization'), SocialFailure.offline);
      expect(
        of('42501', 'only the item\'s creator may invite'),
        SocialFailure.refused,
      );
      expect(
        of('23503', 'upload your own copy of the item first'),
        SocialFailure.refused,
      );
    });
  });
}

Matcher _failure(SocialFailure f) =>
    isA<SocialError>().having((e) => e.failure, 'failure', f);
