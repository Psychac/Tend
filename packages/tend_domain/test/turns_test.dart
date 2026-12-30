// Take turns on a Shared item (12.2, SO3, SO3a): whose turn it is, what moves
// it on, and who gets the reminder.
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

/// Wednesday 18 Nov 2026, 07:00 UTC.
final _now = DateTime.utc(2026, 11, 18, 7);

ItemMember _member(
  String user, {
  int day = 1,
  DateTime? left,
  String itemId = 'i1',
}) => ItemMember(
  id: '$itemId:$user',
  itemId: itemId,
  userId: user,
  role: day == 1 ? MemberRole.creator : MemberRole.member,
  joinedAt: DateTime.utc(2026, 11, day),
  leftAt: left,
);

final _two = [_member('u1'), _member('sam', day: 2)];
final _three = [..._two, _member('chen', day: 3)];

void main() {
  /// An item on [s] whose turns start with [first] on 1 Nov.
  Item turns(
    Schedule s, {
    String? first = 'u1',
    String on = '2026-11-01',
    List<Track>? tracks,
  }) {
    final v = ver(s, tracks: tracks);
    return item([
      v.copyWith(
        extra: {
          ItemVersion.turnsKey: TurnStart(
            first: first,
            on: d(on),
            at: t0,
          ).toJson(),
        },
      ),
    ], mode: ItemMode.shared);
  }

  /// Every day, a miss failing the day, from Monday 16 Nov.
  final fromMonday = daily(mon);

  Entry by(
    String user, {
    String on = mon,
    EntryOp op = EntryOp.complete,
    String? id,
    String? voids,
    num? amount,
    DateTime? at,
  }) => en(
    op,
    on: on,
    user: user,
    device: 'd-$user',
    id: id,
    voids: voids,
    amount: amount,
    recordedAt: at ?? DateTime.parse('${on}T09:00:00Z'),
  );

  ItemView viewOf(Item it, List<Entry> es, {String today = wed}) =>
      buildItemView(it, entries: es, today: d(today));

  String? now(
    Item it,
    List<Entry> es, {
    String today = wed,
    List<ItemMember>? members,
  }) => turnsOf(viewOf(it, es, today: today), members ?? _two)?.now;

  group('SO3 whose turn it is', () {
    test('SO3 it starts with the one it was given to', () {
      expect(now(turns(fromMonday), []), 'u1');
      expect(now(turns(fromMonday, first: 'sam'), []), 'sam');
    });

    test('SO3 it goes to whoever comes after the one who did it last', () {
      final it = turns(fromMonday);
      expect(now(it, [by('u1')]), 'sam');
      expect(now(it, [by('u1'), by('sam', on: tue)]), 'u1');
      expect(now(it, [by('u1')], members: _three), 'sam');
      expect(now(it, [by('u1'), by('sam', on: tue)], members: _three), 'chen');
      expect(
        now(it, [
          by('u1'),
          by('sam', on: tue),
          by('chen', on: wed),
        ], members: _three),
        'u1',
      );
    });

    test('SO3 someone else doing my turn counts, and it goes on from them', () {
      // Sam did mine: it is still mine, since Sam did it last.
      expect(now(turns(fromMonday), [by('sam')]), 'u1');
      expect(now(turns(fromMonday), [by('sam')], members: _three), 'chen');
    });

    test('SO3 a skip, a miss or an undone done keeps the turn', () {
      final it = turns(fromMonday);
      expect(now(it, [by('u1', op: EntryOp.skip)]), 'u1');
      expect(now(it, [], today: wed), 'u1');
      expect(
        now(it, [by('u1', id: 'e1'), by('u1', op: EntryOp.void_, voids: 'e1')]),
        'u1',
      );
    });

    test('SO3 part of a day\'s amount does not pass it on, the rest does', () {
      final it = turns(fromMonday, tracks: [count(3)]);
      Entry add(num n) => by('u1', op: EntryOp.add, amount: n, on: wed);
      expect(now(it, [add(1)]), 'u1');
      expect(now(it, [add(1), add(2)]), 'sam');
    });

    test('SO3 an earlier day filled in late does not change who is next', () {
      final it = turns(fromMonday);
      expect(
        now(it, [
          by('sam', on: tue),
          by('sam', at: DateTime.utc(2026, 11, 18, 6)),
        ]),
        'u1',
      );
      expect(
        now(it, [
          by('u1', on: tue),
          by('sam', at: DateTime.utc(2026, 11, 18, 6)),
        ]),
        'sam',
      );
    });

    test('SO3 two people doing the same day pass it on once', () {
      expect(
        now(turns(fromMonday), [
          by('u1', at: DateTime.utc(2026, 11, 16, 9)),
          by('sam', at: DateTime.utc(2026, 11, 16, 10)),
        ]),
        'sam',
      );
    });

    test('SO3 "3 times a week" passes it on each time', () {
      final it = turns(weekly, tracks: [count(3)]);
      Entry add(String who, String on) =>
          by(who, op: EntryOp.add, on: on, amount: 1);
      expect(now(it, [add('u1', mon)]), 'sam');
      expect(now(it, [add('u1', mon), add('sam', tue)]), 'u1');
    });

    test('SO3 an item with no schedule passes it on each time', () {
      final it = turns(const Schedule(AsNeeded()));
      expect(now(it, [by('u1')]), 'sam');
    });

    test('SO3 someone who left is passed over, and keeps their place', () {
      final gone = DateTime.utc(2026, 11, 17, 12);
      final members = [
        _member('u1'),
        _member('sam', day: 2, left: gone),
        _member('chen', day: 3),
      ];
      expect(now(turns(fromMonday), [by('u1')], members: members), 'chen');
      expect(now(turns(fromMonday), [by('sam')], members: members), 'chen');
      expect(
        now(turns(fromMonday, first: 'sam'), [], members: members),
        'chen',
      );
    });

    test('SO3 no turns alone, on a one-off, or where anyone does it', () {
      expect(now(turns(fromMonday), [], members: [_member('u1')]), isNull);
      expect(now(turns(Schedule(OneTime(d(wed)))), []), isNull);
      expect(now(turns(fromMonday, first: null), []), isNull);
      expect(now(item([ver(fromMonday)], mode: ItemMode.shared), []), isNull);
      // Another item's people are not this one's.
      expect(
        now(
          turns(fromMonday),
          [],
          members: [
            _member('u1'),
            _member('sam', itemId: 'other'),
          ],
        ),
        isNull,
      );
    });

    test('SO3 whose turn each one was', () {
      final it = turns(fromMonday);
      final view = viewOf(it, [
        by('u1', id: 'a'),
        by('u1', id: 'b', on: tue), // Sam's
        by('sam', id: 'c', on: wed),
      ]);
      expect(turnsOf(view, _two)!.heldBy, {'a': 'u1', 'b': 'sam', 'c': 'sam'});
    });
  });

  group('SO3a saying whose turn it is', () {
    final at = DateTime.utc(2026, 11, 18, 12);
    Item with_(Item it, String? first, DateTime at) {
      final r = startTurns(ctx(at: at), it, first: first);
      return it.copyWith(versions: [...it.versions, r.require]);
    }

    test('SO3a it can be given to someone, and goes on from there', () {
      final it = with_(turns(fromMonday), 'sam', at);
      expect(now(it, [by('sam', on: tue)]), 'sam');
      expect(
        now(it, [by('sam', on: wed, at: at.add(const Duration(hours: 1)))]),
        'u1',
      );
      // Tuesday, filled in after: it was given to Sam since.
      expect(
        now(it, [by('sam', on: tue, at: at.add(const Duration(hours: 1)))]),
        'sam',
      );
    });

    test('SO3a no day is judged differently, and it works at once', () {
      final before = turns(fromMonday);
      final it = with_(before, 'sam', at);
      final es = [by('u1'), by('u1', op: EntryOp.skip, on: tue)];
      List<Object> states(Item i) => [
        for (final p in viewOf(i, es).periods)
          (p.occurrence.key, p.result.state),
      ];
      expect(states(it), states(before));
      expect(
        it.versions.last.effectiveFrom,
        before.versions.last.effectiveFrom,
      );
      expect(now(it, es), 'sam');
    });

    test('SO3a anyone again, then turns again', () {
      final off = with_(turns(fromMonday), null, at);
      expect(takesTurns(off), isFalse);
      final later = at.add(const Duration(hours: 2));
      final on = with_(off, 'sam', later);
      final view = viewOf(on, [
        by('u1', id: 'a'),
        by('u1', id: 'free', on: wed, at: at.add(const Duration(hours: 1))),
      ]);
      final t = turnsOf(view, _two)!;
      expect(t.now, 'sam');
      expect(t.heldBy, {'a': 'u1'});
    });

    test('SO3a an edit keeps the turns, and an old screen cannot bring back '
        'old ones', () {
      final it = with_(turns(fromMonday), 'sam', at);
      final edited = editVersion(
        ctx(at: at.add(const Duration(hours: 1))),
        it,
        schedule: daily(mon, const ['08:00']),
        extra: it.versions.first.extra, // read before Sam was given it
      ).require;
      final after = it.copyWith(versions: [...it.versions, edited]);
      expect(turnStartOf(after)!.first, 'sam');
    });

    test('SO3a it goes through storage, and unreadable turns mean anyone', () {
      final v = turns(fromMonday, first: 'sam').versions.single;
      final read = ItemVersion.fromRow(v.toRow());
      expect(read.turns!.first, 'sam');
      expect(read.turns!.at, t0);
      final bad = v.copyWith(
        extra: {
          ItemVersion.turnsKey: {'first': 'sam', 'on': 'soon', 'at': 'now'},
        },
      );
      expect(bad.turns, isNull);
      expect(validateVersion(bad).map((i) => i.rule), contains('SO3a'));
      expect(validateVersion(v), isEmpty);
    });
  });

  group('SO3 only the one whose turn it is gets the reminder', () {
    List<String> days(
      Item it,
      String me, {
      List<Entry> entries = const [],
      List<ItemMember>? members,
    }) => [
      for (final p in planReminders(
        items: [it],
        entries: entries,
        reminders: [
          Reminder(
            id: 'r1',
            itemId: it.id,
            rule: const RelativeToDue(0),
            updatedAt: t0,
          ),
        ],
        settings: UserSettings(),
        now: _now,
        horizon: const Duration(days: 4),
        zones: zones,
        members: members ?? _two,
        me: me,
      ).notifications)
        p.occurrenceKey.toIso(),
    ];

    test('SO3 the days ahead go round', () {
      final it = turns(fromMonday);
      expect(days(it, 'u1').take(2), ['2026-11-18', '2026-11-20']);
      expect(days(it, 'sam').take(2), ['2026-11-19', '2026-11-21']);
    });

    test('SO3 done today: tomorrow is the next one\'s', () {
      final it = turns(fromMonday);
      final done = [by('u1', on: wed)];
      expect(days(it, 'u1', entries: done).first, '2026-11-20');
      expect(days(it, 'sam', entries: done).first, '2026-11-19');
    });

    test('SO3 something late stays with the one whose turn it is', () {
      final it = turns(
        const Schedule(AfterCompletion(3, EveryUnit.day)),
        on: '2026-11-01',
      );
      expect(days(it, 'u1'), isNotEmpty);
      expect(days(it, 'sam'), isEmpty);
    });

    test('RM2 where anyone does it, both are still reminded', () {
      final it = turns(fromMonday, first: null);
      expect(days(it, 'u1'), days(it, 'sam'));
      expect(days(it, 'u1').first, '2026-11-18');
    });

    test('SO3 the reminder says it is their turn', () {
      final it = turns(fromMonday);
      final plan = planReminders(
        items: [it],
        entries: const [],
        reminders: [
          Reminder(
            id: 'r1',
            itemId: it.id,
            rule: const RelativeToDue(0),
            updatedAt: t0,
          ),
        ],
        now: _now,
        zones: zones,
        members: _two,
        me: 'u1',
      );
      expect(plan.notifications.every((n) => n.myTurn), isTrue);
    });
  });
}
