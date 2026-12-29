import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart' show count, d, daily, en, itemOn, ver;

/// Together (domain spec 12.3) and what others did lately, over the rows a
/// phone receives (tech spec 9.4).

final t0 = DateTime.utc(2026, 12, 1, 8);

Item gym(String id, String by) => Item(
  id: id,
  name: 'Gym',
  timezone: 'UTC',
  mode: ItemMode.together,
  createdBy: by,
  createdAt: t0,
  presetId: 'gym',
  versions: [
    ItemVersion(
      id: 'v-$id',
      itemId: id,
      effectiveFrom: d('2026-12-01'),
      tracks: [Track.check()],
      schedule: Schedule(Every(1, EveryUnit.day, d('2026-12-01'))),
      createdAt: t0,
      createdBy: by,
    ),
  ],
);

int _n = 0;
Entry done(
  String itemId,
  String by,
  String day, {
  EntryOp op = EntryOp.complete,
  num? amount,
  String? voids,
  int minutes = 0,
}) => Entry(
  id: 'e${++_n}',
  userId: by,
  deviceId: 'd',
  itemId: itemId,
  op: op,
  amount: amount,
  occurredOn: d(day),
  recordedAt: DateTime.parse('${day}T09:00:00Z')
      .add(Duration(minutes: minutes)),
  tz: 'UTC',
  idempotencyKey: 'k$_n',
  voids: voids,
);

/// Me (u1, item i1) and Sam (u2, copy i2), paired in p1 with a goal of 20.
SocialData pair({
  List<Entry> theirs = const [],
  bool samJoined = true,
  bool samLeft = false,
  Object? goal = const {'perMonth': 20},
  List<Cheer> cheers = const [],
}) => SocialData(
  people: const [
    Person(id: 'u1', displayName: 'Asha'),
    Person(id: 'u2', displayName: 'Sam'),
  ],
  pairings: [
    Pairing.fromRow({
      'id': 'p1',
      'style': 'collaborate',
      'goal': goal is Map ? '{"perMonth": ${goal['perMonth']}}' : goal,
      'created_at': '2026-12-01T08:00:00Z',
    }),
  ],
  pairingMembers: [
    PairingMember(
      id: 'pm1',
      pairingId: 'p1',
      userId: 'u1',
      itemId: 'i1',
      joinedAt: t0,
    ),
    if (samJoined)
      PairingMember(
        id: 'pm2',
        pairingId: 'p1',
        userId: 'u2',
        itemId: 'i2',
        joinedAt: t0,
        leftAt: samLeft ? t0 : null,
      ),
  ],
  partnerItems: [if (samJoined) gym('i2', 'u2')],
  sharedEntries: theirs,
  cheers: cheers,
);

Cheer cheer(String id, String from, String to, String at) => Cheer(
  id: id,
  pairingId: 'p1',
  fromUserId: from,
  toUserId: to,
  sentAt: DateTime.parse(at),
);

/// My gym item [id], as Together with [social], or null if it is not.
TogetherView? together(
  SocialData social, {
  String id = 'i1',
  List<Entry> mine = const [],
}) => togetherView(
  me: 'u1',
  item: gym(id, 'u1'),
  entries: mine,
  social: social,
  today: d('2026-12-10'),
);

TogetherView view(SocialData social, {List<Entry> mine = const []}) =>
    together(social, mine: mine)!;

void main() {
  test('QS99 shared entries are grouped by person and item', () {
    final a = en(EntryOp.complete, on: '2026-11-16', itemId: 'x', user: 'sam');
    final b = en(EntryOp.complete, on: '2026-11-17', itemId: 'y', user: 'sam');
    final c = en(EntryOp.complete, on: '2026-11-18', itemId: 'x', user: 'sam');
    final social = SocialData(sharedEntries: [a, b, c]);
    expect(social.sharedEntriesOf('sam', 'x'), [a, c]);
    expect(social.sharedEntriesOf('sam', 'y'), [b]);
    expect(social.sharedEntriesOf('kim', 'x'), isEmpty);
    expect(
      identical(
        social.sharedEntriesOf('sam', 'x'),
        social.sharedEntriesOf('sam', 'x'),
      ),
      isTrue,
    );
  });

  group('Together (12.3)', () {
    test('SO7 each person keeps their own copy, linked by the pairing', () {
      final v = view(pair());
      expect(v.item.id, 'i1');
      expect(v.partnerItem!.id, 'i2');
      expect(v.partnerItem!.createdBy, 'u2');
      expect(v.partnerName, 'Sam');
      expect(v.pairing.id, 'p1');
    });

    test('SO7 an item in no pairing is not a Together item', () {
      expect(together(pair(), id: 'i9'), isNull);
    });

    test('SO8 the goal counts both people\'s sessions this month', () {
      final v = view(
        pair(
          theirs: [
            done('i2', 'u2', '2026-12-02'),
            done('i2', 'u2', '2026-12-03'),
            done('i2', 'u2', '2026-11-30'), // last month
          ],
        ),
        mine: [
          done('i1', 'u1', '2026-12-01'),
          done('i1', 'u1', '2026-12-02'),
          done('i1', 'u1', '2026-12-05'),
        ],
      );
      expect((v.mine, v.theirs, v.total), (3, 2, 5));
      expect(v.goal!.perMonth, 20);
    });

    test('SO8 a day counts once per person, and an undone one not at all', () {
      final twice = done('i1', 'u1', '2026-12-01');
      final undone = done('i1', 'u1', '2026-12-02');
      final v = view(
        pair(
          theirs: [
            done('i2', 'u2', '2026-12-01', op: EntryOp.add, amount: 1),
            done('i2', 'u2', '2026-12-01', op: EntryOp.add, amount: 1),
            done('i2', 'u2', '2026-12-03', op: EntryOp.skip),
          ],
        ),
        mine: [
          twice,
          done('i1', 'u1', '2026-12-01', minutes: 5),
          undone,
          done('i1', 'u1', '2026-12-02', op: EntryOp.void_, voids: undone.id),
        ],
      );
      expect((v.mine, v.theirs), (1, 1));
    });

    test('SO8 the pace compares the total with an even month', () {
      // 20 in 31 days: by the 10th, about 6.5.
      List<Entry> days(String item, String by, int n) => [
        for (var i = 1; i <= n; i++)
          done(item, by, '2026-12-${i.toString().padLeft(2, '0')}'),
      ];
      PairPace? pace(int each) => view(
        pair(theirs: days('i2', 'u2', each)),
        mine: days('i1', 'u1', each),
      ).pace;
      expect(pace(5), PairPace.ahead); // 10
      expect(pace(3), PairPace.onPace); // 6
      expect(pace(2), PairPace.behind); // 4
      final v = view(pair());
      expect(v.daysLeft, 22); // 10th to 31st
      expect(v.daysInMonth, 31);
    });

    test('SO8 a pair without a goal still counts, with no pace', () {
      final v = view(pair(goal: null), mine: [done('i1', 'u1', '2026-12-01')]);
      expect(v.goal, isNull);
      expect(v.pace, isNull);
      expect(v.total, 1);
      expect(PairGoal.fromJson('not json'), isNull);
      expect(PairGoal.fromJson({'perMonth': 0}), isNull);
      expect(PairGoal.fromJson(const PairGoal(24).toJson())!.perMonth, 24);
    });

    test('SO7 before the partner joins, the item waits for them', () {
      final v = view(pair(samJoined: false));
      expect(v.waiting, isTrue);
      expect(v.partnerName, isNull);
      expect(v.theirs, 0);
    });

    test('SO10 once the pair has ended it is no longer Together', () {
      final ended = SocialData(
        people: pair().people,
        pairings: pair().pairings,
        pairingMembers: [
          for (final m in pair(samLeft: true).pairingMembers)
            PairingMember(
              id: m.id,
              pairingId: m.pairingId,
              userId: m.userId,
              itemId: m.itemId,
              joinedAt: m.joinedAt,
              leftAt: t0,
            ),
        ],
      );
      expect(together(ended), isNull);
    });

    test('PV2 only the partner\'s entries on their copy count for them', () {
      final v = view(
        pair(
          theirs: [
            done('i2', 'u2', '2026-12-01'),
            done('i7', 'u2', '2026-12-02'), // another item of theirs
            done('i2', 'u3', '2026-12-03'), // someone else
          ],
        ),
      );
      expect(v.theirs, 1);
    });
  });

  group('the suggested goal (UX 3.9)', () {
    ItemVersion v(ScheduleRule rule, [Track? track]) => ver(
      Schedule(rule),
      from: '2026-12-01',
      tracks: [track ?? Track.check()],
    );

    test('SO8 from how often the person does it, for two', () {
      expect(
        suggestedPairGoal(v(const PeriodQuota(QuotaPeriod.week), count(3)))
            .perMonth,
        24,
      );
      expect(
        sessionsPerMonth(v(const PeriodQuota(QuotaPeriod.month), count(5))),
        5,
      );
      expect(sessionsPerMonth(v(Every(1, EveryUnit.day, d('2026-12-01')))), 30);
      expect(sessionsPerMonth(v(const Weekdays({1, 3, 5}))), 15);
      expect(sessionsPerMonth(v(Every(1, EveryUnit.year, d('2026-12-01')))), 1);
    });
  });

  test('QS75 the goal reads the main track, not the first one', () {
    final version = ver(
      const Schedule(PeriodQuota(QuotaPeriod.week)),
      from: '2026-12-01',
      tracks: [
        count(1, id: 'extra', required: false),
        count(3),
      ],
    );
    expect(sessionsPerMonth(version), 12);
  });

  group('received rows', () {
    test('QS52 a member row reads its role as an enum', () {
      Map<String, Object?> row(String role) => {
        'id': 'm1',
        'item_id': 'i1',
        'user_id': 'u2',
        'role': role,
        'joined_at': '2026-11-01T00:00:00.000Z',
      };
      expect(ItemMember.fromRow(row('creator')).role, MemberRole.creator);
      expect(ItemMember.fromRow(row('member')).role, MemberRole.member);
      expect(() => ItemMember.fromRow(row('boss')), throwsFormatException);
    });

    test('PV2 a partner\'s copy reads without notes, policy or extra', () {
      final item = partnerItemFromRows(
        {
          'id': 'i2',
          'structure': 'simple',
          'name': 'Gym',
          'colour': null,
          'icon': null,
          'timezone': 'UTC',
          'mode': 'together',
          'created_by': 'u2',
          'created_at': '2026-12-01T08:00:00Z',
          'preset_id': 'gym',
        },
        [gym('i2', 'u2').versions.single.toRow()..remove('policy')],
      );
      expect(item.notes, isNull);
      expect(item.versions.single.policy.toJson(), const Policy().toJson());
      expect(item.colour, isNotEmpty); // the fallback (AP3)
    });

    test('PV2 a shared entry reads with only its shared columns', () {
      final e = sharedEntryFromRow({
        'id': 's1',
        'item_id': 'i2',
        'user_id': 'u2',
        'track_id': null,
        'op': 'complete',
        'amount': null,
        'occurred_on': '2026-12-01',
        'occurred_at': null,
        'recorded_at': '2026-12-01T09:00:00Z',
        'for_period': null,
        'level': null,
        'slot': null,
        'voids': null,
        'supersedes': null,
      });
      expect(e.note, isNull);
      expect(e.visibility, EntryVisibility.shared);
      expect(e.idempotencyKey, 'shared:s1');
    });
  });

  group('Lately (UX 3.9)', () {
    test('others\' sessions, newest first, once a day per item', () {
      final undone = done('i2', 'u2', '2026-12-04', minutes: 30);
      final lines = lately(
        social: pair(
          theirs: [
            done('i2', 'u2', '2026-12-02'),
            done('i2', 'u2', '2026-12-03'),
            done('i2', 'u2', '2026-12-03', minutes: 10),
            undone,
            done('i2', 'u2', '2026-12-04', op: EntryOp.void_, voids: undone.id),
            done('i5', 'u2', '2026-12-05'), // an item the phone cannot name
          ],
        ),
        myItems: [gym('i1', 'u1')],
      );
      expect(
        [for (final l in lines) (l.personName, l.itemName, '${l.on}')],
        [('Sam', 'Gym', '2026-12-03'), ('Sam', 'Gym', '2026-12-02')],
      );
    });

    test('AV5 a slip is never news', () {
      final smoking = itemOn(
        daily('2026-12-01'),
        id: 'i2',
        tracks: [count(0, c: Comparator.atMost)],
        policy: const Policy(behaviour: Behaviour.avoidLimit),
        from: '2026-12-01',
      );
      final lines = lately(
        social: pair(theirs: [done('i2', 'u2', '2026-12-02')]),
        myItems: [smoking],
      );
      expect(lines, isEmpty);
    });

    test('at most the limit', () {
      final lines = lately(
        social: pair(
          theirs: [
            for (var i = 1; i <= 9; i++) done('i2', 'u2', '2026-12-0$i'),
          ],
        ),
        myItems: const [],
        limit: 3,
      );
      expect(lines, hasLength(3));
      expect('${lines.first.on}', '2026-12-09');
    });
  });

  group('Cheers (SO11)', () {
    test('SO11 cheers sent and received show in Lately, by the own copy', () {
      final lines = lately(
        social: pair(
          theirs: [done('i2', 'u2', '2026-12-02')],
          cheers: [
            cheer('c1', 'u2', 'u1', '2026-12-03T10:00:00Z'),
            cheer('c2', 'u1', 'u2', '2026-12-04T10:00:00Z'),
          ],
        ),
        myItems: [gym('i1', 'u1')],
        me: 'u1',
      );
      expect(
        [
          for (final l in lines)
            (l.personName, l.isCheer ? l.cheeredName : null, '${l.on}'),
        ],
        [
          ('Asha', 'Sam', '2026-12-04'),
          ('Sam', 'Asha', '2026-12-03'),
          ('Sam', null, '2026-12-02'),
        ],
      );
    });

    test('SO11 a cheer\'s day is the phone\'s day, not UTC\'s', () {
      final [line] = lately(
        social: pair(cheers: [cheer('c1', 'u2', 'u1', '2026-12-03T20:00:00Z')]),
        myItems: [gym('i1', 'u1')],
        me: 'u1',
        // India: 20:00 UTC is 01:30 the next day.
        dayOf: (t) {
          final l = t.add(const Duration(hours: 5, minutes: 30));
          return LocalDate(l.year, l.month, l.day);
        },
      );
      expect('${line.on}', '2026-12-04');
    });

    test('SO11 a cheer never changes the pair\'s total', () {
      final plain = view(pair(theirs: [done('i2', 'u2', '2026-12-02')]));
      final cheered = view(
        pair(
          theirs: [done('i2', 'u2', '2026-12-02')],
          cheers: [cheer('c1', 'u2', 'u1', '2026-12-03T10:00:00Z')],
        ),
      );
      expect(cheered.total, plain.total);
      expect(cheered.theirs, plain.theirs);
    });

    test('SO11 a cheer round-trips through its row', () {
      final c = cheer('c1', 'u2', 'u1', '2026-12-03T10:00:00.000Z');
      final back = Cheer.fromRow(c.toRow());
      expect(back.toRow(), c.toRow());
      expect(c.toRow()['sent_at'], '2026-12-03T10:00:00.000Z');
    });
  });

  test('the people one shares with, by name, without oneself', () {
    expect([for (final p in pair().peopleOf('u1')) p.displayName], ['Sam']);
  });

  group('SO2 a Shared item\'s people', () {
    SharedView? view({
      ItemMode mode = ItemMode.shared,
      String me = 'u1',
      bool samLeft = false,
    }) {
      ItemMember member(String user, {bool left = false}) => ItemMember(
        id: 'i1:$user',
        itemId: 'i1',
        userId: user,
        role: user == 'u1' ? MemberRole.creator : MemberRole.member,
        joinedAt: t0,
        leftAt: left ? t0 : null,
      );
      return sharedView(
        me: me,
        item: Item.fromRow({...gym('i1', 'u1').toRow(), 'mode': mode.wire}),
        social: SocialData(
          people: const [
            Person(id: 'u1', displayName: 'Asha'),
            Person(id: 'u2', displayName: 'Sam'),
            Person(id: 'u3', displayName: 'Chen'),
          ],
          itemMembers: [
            member('u1'),
            member('u2', left: samLeft),
          ],
        ),
      );
    }

    test('SO2 the other current members, from either side', () {
      expect(view()!.others.map((p) => p.displayName), ['Sam']);
      expect(view(me: 'u2')!.others.map((p) => p.displayName), ['Asha']);
      expect(view()!.waiting, isFalse);
    });

    test('SO2 a member who left is not among them', () {
      expect(view(samLeft: true)!.waiting, isTrue);
    });

    test('SO1 null for an item that is not shared, or not mine', () {
      expect(view(mode: ItemMode.justMe), isNull);
      expect(view(me: 'u3'), isNull);
    });
  });
}
