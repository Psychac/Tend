// Times of day that differ by weekday or by line (6.6, VR9 and VR10).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

const fri = '2026-11-20';
const sat = '2026-11-21';
const sun = '2026-11-22';

final everyDay = Every(1, EveryUnit.day, d('2026-11-01'));

/// Gym at 7:00, on Saturday at [own].
Schedule gym(List<String> own, {List<String> usual = const ['07:00']}) =>
    Schedule(
      everyDay,
      slots: usual,
      variations: Variations.byWeekday(const {}, times: {6: own}),
    );

Reminder remind(ReminderRule rule, {ReminderRepeat? repeat}) => Reminder(
  id: 'r',
  itemId: 'i1',
  rule: rule,
  repeat: repeat,
  updatedAt: DateTime.utc(2026),
);

/// Every reminder of [it] from Friday 20 Nov 2026 at 06:00 for two days, as
/// "20 07:00 slot".
List<String> planned(
  Item it,
  List<Reminder> mine, {
  List<Entry> entries = const [],
  UserSettings? settings,
}) => [
  for (final p in planReminders(
    items: [it],
    entries: entries,
    reminders: mine,
    settings: settings,
    now: DateTime.utc(2026, 11, 20, 6),
    horizon: const Duration(days: 2),
    zones: zones,
  ).notifications)
    '${formatInstant(p.scheduledFor).substring(8, 16).replaceFirst('T', ' ')} '
        '${p.slot ?? '-'}',
];

List<Track> ticks(int usual, Map<int, num> byDay) => [
  perSlotTrack(usual, byDay: byDay),
];

ItemView viewOn(Item it, List<Entry> entries, String today) =>
    buildItemView(it, entries: entries, today: d(today));

Entry tick(String day, String? slot) {
  final n = nextN();
  return Entry(
    id: 'e$n',
    userId: 'u1',
    deviceId: 'd1',
    itemId: 'i1',
    op: EntryOp.add,
    amount: 1,
    slot: slot,
    occurredOn: d(day),
    recordedAt: t0.add(Duration(days: 30, seconds: n)),
    tz: 'UTC',
    idempotencyKey: 'k$n',
  );
}

void main() {
  group('VR9 a day or a line with its own times', () {
    test('the occurrence carries them, and they survive being stored', () {
      final v = ver(Schedule.fromJson(gym(['10:00']).toJson()));
      final os = occurrences(
        itemId: 'i1',
        versions: [v],
        from: d(fri),
        to: d(sun),
      );
      expect(
        [for (final o in os) o.slots],
        [
          ['07:00'],
          ['10:00'],
          ['07:00'],
        ],
      );
      expect(validateVersion(v), isEmpty);
    });

    test('a line has its own; one without has the item\'s', () {
      final it = item([
        ver(
          Schedule(
            everyDay,
            slots: const ['18:00'],
            variations: Variations.list(const [
              VariationLine('a', 'Deep', ['09:00']),
              VariationLine('b', 'Quick'),
            ], start: ListStart(d(fri), 'a')),
          ),
          from: fri,
        ),
      ]);
      final schedule = it.versions.single.schedule;
      expect(Schedule.fromJson(schedule.toJson()), schedule);
      final next = comingUp(viewOn(it, [], fri), count: 3);
      expect(
        [for (final n in next) (n.name, n.slots)].toString(),
        '[(Deep, [09:00]), (Quick, [18:00]), (Deep, [09:00])]',
      );
    });

    test('Today groups it by that day\'s time, done or not', () {
      final it = item([
        ver(gym(['18:00']), from: fri),
      ]);
      TodayRow row(String day, [List<Entry> es = const []]) => buildToday(
        [it],
        entries: es,
        today: d(day),
        includeDoneToday: true,
      ).last;
      expect(row(fri).group, TodayGroup.morning);
      final satEntry = Entry(
        id: 's',
        userId: 'u1',
        deviceId: 'd1',
        itemId: 'i1',
        op: EntryOp.complete,
        occurredOn: d(sat),
        recordedAt: t0.add(const Duration(days: 30)),
        tz: 'UTC',
        idempotencyKey: 'ks',
      );
      expect(row(sat, [satEntry]).isDone, isTrue);
      expect(row(sat, [satEntry]).group, TodayGroup.evening);
    });

    test('twice a day, once on Saturday: each day asks for its own number', () {
      final schedule = gym(['10:00'], usual: ['08:00', '20:00']);
      final tracks = ticks(2, {6: 1});
      final judged = slotEvaluationFor(schedule, tracks.single.target);
      expect(judged, SlotEvaluation.perSlot);
      final it = item([
        ver(
          schedule,
          from: fri,
          tracks: tracks,
          policy: Policy(slotEvaluation: judged),
        ),
      ]);
      expect(validateVersion(it.versions.single), isEmpty);
      final half = viewOn(it, [tick(fri, '08:00')], fri);
      expect(half.isDue, isTrue);
      expect(half.openSlots, ['20:00']);
      // Saturday is a plain tick: no "0 of 1", and one tap does it.
      final open = viewOn(it, [], sat);
      expect(countsEachTap(open), isFalse);
      expect(statusOf(open), isNot(isA<StatusAmount>()));
      expect(viewOn(it, [tick(sat, null)], sat).isDue, isFalse);
      expect(
        [for (final n in comingUp(open, count: 2)) n.amount],
        [null, null],
      );
    });

    test(
      'S9 an amount that does not split that day is judged on its total',
      () {
        final schedule = gym(['08:00', '20:00'], usual: ['08:00']);
        SlotEvaluation of(num saturday) => slotEvaluationFor(
          schedule,
          Target(Comparator.atLeast, 5, dayOverrides: {6: saturday}),
        );
        expect(of(10), SlotEvaluation.perSlot);
        expect(of(5), SlotEvaluation.total);
        final forced = ver(
          schedule,
          tracks: [amountTrack(5, 'km')],
          policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
        );
        expect(validateVersion(forced).map((i) => i.rule), contains('S9'));
      },
    );

    test('what makes no sense is refused', () {
      List<String> rules(Schedule s) => [
        for (final i in validateVersion(ver(s))) i.rule,
      ];
      expect(rules(gym(['25:00'])), contains('6.4'));
      expect(rules(gym(['09:00', '09:00'])), contains('6.4'));
      expect(
        rules(
          Schedule(
            everyDay,
            variations: const Variations.byWeekday({}, times: {8: []}),
          ),
        ),
        contains('VR3'),
      );
      expect(
        rules(
          Schedule(
            const PeriodQuota(QuotaPeriod.week),
            variations: Variations.list(const [
              VariationLine('a', 'A', ['09:00']),
              VariationLine('b', 'B'),
            ], start: ListStart(d(fri), 'a')),
          ),
        ),
        contains('VR9'),
      );
    });
  });

  group('VR10 reminders follow the day\'s own times', () {
    Item gymItem(
      List<String> own, {
      List<String> usual = const ['07:00'],
      ItemMode mode = ItemMode.justMe,
    }) => item([ver(gym(own, usual: usual))], mode: mode);

    test('7:00, and 10:00 on Saturday, with the same lead', () {
      expect(planned(gymItem(['10:00']), [remind(const AtSlot('07:00'))]), [
        '20 07:00 07:00',
        '21 10:00 10:00',
      ]);
      expect(
        planned(gymItem(['10:00']), [
          remind(const AtSlot('07:00', offsetMinutes: -60)),
        ]),
        // Friday's, at 6:00, is already here.
        ['21 09:00 10:00', '22 06:00 07:00'],
      );
    });

    test('off stays off', () {
      expect(planned(gymItem(['10:00']), []), isEmpty);
    });

    test('two times on Saturday remind twice; anytime, at the default', () {
      expect(
        planned(gymItem(['10:00', '18:00']), [remind(const AtSlot('07:00'))]),
        ['20 07:00 07:00', '21 10:00 10:00', '21 18:00 18:00'],
      );
      expect(
        planned(gymItem([]), [
          remind(const AtSlot('07:00')),
        ], settings: UserSettings(defaultReminderTime: '09:00')),
        ['20 07:00 07:00', '21 09:00 -'],
      );
    });

    test('an item that is usually anytime', () {
      expect(
        planned(gymItem(['10:00', '18:00'], usual: []), [
          remind(const RelativeToDue(0)),
        ], settings: UserSettings(defaultReminderTime: '09:00')),
        ['20 09:00 -', '21 10:00 10:00', '21 18:00 18:00'],
      );
    });

    test('the day before is at that day\'s time', () {
      // Friday 06:00 on: Saturday's at 10:00 today, Sunday's at 7:00 tomorrow.
      expect(planned(gymItem(['10:00']), [remind(const DayBefore())]), [
        '20 10:00 -',
        '21 07:00 -',
      ]);
    });

    test('on a shared item, moved by someone else as well (RM5)', () {
      // My reminder was made when it was at 6:30.
      expect(
        planned(gymItem(['10:00'], mode: ItemMode.shared), [
          remind(const AtSlot('06:30')),
        ]),
        ['20 07:00 07:00', '21 10:00 10:00'],
      );
    });

    test('done for that day: its reminder is not planned', () {
      final done = Entry(
        id: 'done',
        userId: 'u1',
        deviceId: 'd1',
        itemId: 'i1',
        op: EntryOp.complete,
        occurredOn: d(fri),
        recordedAt: DateTime.utc(2026, 11, 20, 5),
        tz: 'UTC',
        idempotencyKey: 'kd',
      );
      expect(
        planned(
          gymItem(['10:00']),
          [remind(const AtSlot('07:00'))],
          entries: [done],
        ),
        ['21 10:00 10:00'],
      );
    });
  });
}
