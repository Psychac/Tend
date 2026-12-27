// RM6: a reminder that has appeared stays, and its repeats keep coming, until
// what it is for is done (fix list SH3).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'planning_test.dart' show iso, plan, reminder;
import 'support/fixtures.dart';

void main() {
  const hourly = ReminderRepeat(everyMinutes: 60, times: 2);
  DateTime at(int hour, [int minute = 0, int day = 16]) =>
      DateTime.utc(2026, 11, day, hour, minute);

  /// The times planned on 16 Nov, at [now].
  List<String> today(
    Item it,
    List<Reminder> rs,
    DateTime now, {
    List<Entry> entries = const [],
  }) => [
    for (final p in plan([it], rs, at: now, entries: entries, maxPerItem: null))
      if (p.scheduledFor.day == 16) iso(p),
  ];

  test('RM6 the repeats still to come stay once the first has gone off', () {
    final it = itemOn(daily());
    final r = reminder(it, const AtTime('08:00'), repeat: hourly);
    expect(today(it, [r], at(8, 20)), [
      '2026-11-16T09:00:00.000Z',
      '2026-11-16T10:00:00.000Z',
    ]);
    expect(today(it, [r], at(9, 20)), ['2026-11-16T10:00:00.000Z']);
    expect(
      today(
        it,
        [r],
        at(8, 20),
        entries: [en(EntryOp.complete, itemId: it.id, on: '2026-11-16')],
      ),
      isEmpty,
    );
  });

  test('RM6 on an overdue item, today\'s repeats and tomorrow\'s first', () {
    final it = itemOn(Schedule(OneTime(d('2026-11-13'))));
    final r = reminder(it, const AtTime('08:00'), repeat: hourly);
    expect(plan([it], [r], at: at(8, 20)).map(iso), [
      '2026-11-16T09:00:00.000Z',
      '2026-11-16T10:00:00.000Z',
      '2026-11-17T08:00:00.000Z',
    ]);
  });

  test('RM6 a reminder set after its time does not start with a repeat', () {
    final it = itemOn(daily());
    final r = Reminder(
      id: 'r1',
      itemId: it.id,
      rule: const AtTime('08:00'),
      repeat: hourly,
      updatedAt: at(8, 10),
    );
    expect(today(it, [r], at(8, 20)), isEmpty);
  });

  test('RM3 a snooze on an overdue item comes back when it said', () {
    final it = itemOn(Schedule(OneTime(d('2026-11-13'))));
    final key = evaluateItem(
      item: it,
      entries: const [],
      today: d('2026-11-16'),
      from: it.firstStart,
      to: d('2026-11-16'),
    ).single.occurrence.key;
    final snooze = en(
      EntryOp.snooze,
      itemId: it.id,
      on: '2026-11-16',
      at: at(9, 20),
      forPeriod: key.toIso(),
    );
    final out = plan(
      [it],
      [reminder(it, const AtTime('08:00'))],
      entries: [snooze],
      at: at(8, 20),
    );
    expect(iso(out.single), '2026-11-16T09:20:00.000Z');
  });

  test('RM6 what has appeared is left on the phone until it is done', () {
    final it = itemOn(daily());
    final r = reminder(it, const AtTime('08:00'), repeat: hourly);
    ReminderPlan planAt(DateTime now, {List<Entry> entries = const []}) =>
        planReminders(
          items: [it],
          reminders: [r],
          entries: entries,
          now: now,
          zones: zones,
        );
    final had = [
      for (final p in planAt(at(7)).notifications) ScheduledNotification.of(p),
    ];
    // At 09:20 two have appeared; nothing is touched but the new last day.
    final later = diffPlan(planAt(at(9, 20)), had);
    expect(later.toCancel, isEmpty);

    // Done: both go, and so does the one still to come.
    final done = en(EntryOp.complete, itemId: it.id, on: '2026-11-16');
    final after = diffPlan(planAt(at(9, 20), entries: [done]), had);
    expect(after.toCancel.map((s) => s.scheduledFor), [at(8), at(9), at(10)]);

    // The day is over and it was not done: yesterday's go.
    final next = diffPlan(planAt(at(7, 0, 17)), had);
    expect(next.toCancel.map((s) => s.scheduledFor), [at(8), at(9), at(10)]);
  });

  test('RM6 one still to come at a time that has moved into the past is not '
      'kept', () {
    final it = itemOn(daily());
    ReminderPlan planAt(DateTime now, String time) => planReminders(
      items: [it],
      reminders: [reminder(it, AtTime(time))],
      entries: const [],
      now: now,
      zones: zones,
    );
    final had = [
      for (final p in planAt(at(7), '10:00').notifications)
        ScheduledNotification.of(p),
    ];
    // Moved to 08:00 at 08:20: the one set for 10:00 must not go off.
    final moved = diffPlan(planAt(at(8, 20), '08:00'), had);
    expect(moved.toCancel.single.scheduledFor, at(10));
  });

  for (final how in SlotEvaluation.values) {
    test('RM6 RM2 a time of day already done is not reminded of again '
        '(${how.name})', () {
      final it = item([
        ver(
          Schedule(
            Every(1, EveryUnit.day, d('2026-11-16')),
            slots: const ['08:00', '20:00'],
          ),
          from: '2026-11-16',
          tracks: [count(2)],
          policy: Policy(slotEvaluation: how),
        ),
      ]);
      final rs = [
        reminder(it, const AtSlot('08:00'), id: 'am', repeat: hourly),
        reminder(it, const AtSlot('20:00'), id: 'pm'),
      ];
      expect(today(it, rs, at(8, 20)), hasLength(3));
      final morning = en(
        EntryOp.add,
        amount: 1,
        itemId: it.id,
        on: '2026-11-16',
        slot: '08:00',
      );
      expect(today(it, rs, at(8, 20), entries: [morning]), [
        '2026-11-16T20:00:00.000Z',
      ]);
    });
  }
}
