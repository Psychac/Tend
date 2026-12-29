// The scenarios behind the reference vectors (tech TX61): the worked
// examples of domain spec section 16 and the evaluation rows of section 15,
// plus pauses, a later day start, week start Sunday and asOf. Each one is
// built here with the domain's own types and written out by `make.dart` as
// JSON in the export file's row format. Expected results are what this
// implementation computes; the golden tests (Q4) pin the same cases to the
// spec's wording, so a reviewed diff of a vector file is a behaviour change.
import 'package:tend_domain/tend_domain.dart';

import 'runner.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

/// When every definition was made.
final made = DateTime.utc(2026, 1, 1);

/// One vector before it is written: inputs, and where to evaluate.
class Scenario {
  Scenario({
    required this.id,
    required this.title,
    required this.rules,
    required this.today,
    required this.from,
    String? to,
    required this.items,
    this.entries = const [],
    this.pauses = const [],
    this.settings,
    this.asOf,
  }) : to = to ?? today;

  final String id;
  final String title;
  final List<String> rules;
  final String today;
  final String from;
  final String to;
  final List<Item> items;
  final List<Entry> entries;
  final List<Pause> pauses;
  final UserSettings? settings;
  final DateTime? asOf;

  /// The vector, `expect` included.
  Map<String, Object?> toVector() {
    final backup = TendBackup.of(
      items: items,
      entries: entries,
      pauses: pauses,
      settings: settings == null
          ? const []
          : SettingRow.of('me', settings!, made),
    ).withFrozenBehaviour();
    final data = exportData(backup, exportedAt: made)['data'] as Map;
    final vector = <String, Object?>{
      'id': id,
      'title': title,
      'rules': rules,
      'user': 'me',
      'today': today,
      'from': from,
      'to': to,
      if (asOf != null) 'asOf': formatInstant(asOf!),
      'data': {
        for (final MapEntry(:key, :value) in data.entries)
          if ((value as List).isNotEmpty)
            key as String: [for (final row in value) _compact(row as Map)],
      },
    };
    vector['expect'] = outcome(vector);
    return vector;
  }
}

/// A row without its null fields: a missing field reads as null.
Map<String, Object?> _compact(Map<Object?, Object?> row) => {
  for (final e in row.entries)
    if (e.value != null) e.key as String: e.value,
};

// ---------------------------------------------------------------------------
// Builders

ItemVersion ver(
  Schedule schedule, {
  String item = 'i1',
  String id = 'v1',
  String from = '2026-01-01',
  List<Track>? tracks,
  Policy policy = const Policy(),
  DateTime? createdAt,
}) => ItemVersion(
  id: '$item-$id',
  itemId: item,
  effectiveFrom: d(from),
  tracks: tracks ?? [Track.check()],
  schedule: schedule,
  policy: policy,
  createdAt: createdAt ?? made,
  createdBy: 'me',
);

Item item(
  String name,
  List<ItemVersion> versions, {
  String id = 'i1',
  ItemMode mode = ItemMode.justMe,
}) => Item(
  id: id,
  name: name,
  mode: mode,
  timezone: 'UTC',
  createdBy: 'me',
  createdAt: made,
  versions: versions,
);

Track counted(
  num target, {
  Comparator c = Comparator.atLeast,
  Aggregation agg = Aggregation.sum,
  MeasureType type = MeasureType.count,
  String? unit,
  InputMethod input = InputMethod.increment,
}) => Track(
  id: 'main',
  measurement: Measurement(type, unit: unit, step: 1),
  target: Target(c, target, aggregation: agg),
  inputMethod: input,
);

Schedule daily() => Schedule(Every(1, EveryUnit.day, d('2026-01-01')));

/// Entries numbered in the order written. Each is recorded at noon UTC on
/// its day plus its number in seconds, unless [at] says otherwise, so the
/// fold order is the order they are listed in a scenario.
class Log {
  Log([this.itemId = 'i1']);
  final String itemId;
  final List<Entry> entries = [];

  Entry write(
    EntryOp op,
    String on, {
    num? amount,
    String? slot,
    String? trackId,
    String? forPeriod,
    String? voids,
    String device = 'phone',
    String user = 'me',
    DateTime? at,
    EntrySource source = EntrySource.manual,
    String? line,
  }) {
    final n = entries.length + 1;
    final e = Entry(
      id: '$itemId-e$n',
      userId: user,
      deviceId: device,
      itemId: itemId,
      trackId: trackId,
      op: op,
      amount: amount,
      slot: slot,
      lineId: line,
      forPeriod: forPeriod == null ? null : d(forPeriod),
      voids: voids,
      occurredOn: d(on),
      recordedAt:
          at ?? DateTime.parse('${on}T12:00:00Z').add(Duration(seconds: n)),
      tz: 'UTC',
      source: source,
      idempotencyKey: '$itemId-k$n',
    );
    entries.add(e);
    return e;
  }

  Entry add(
    num amount,
    String on, {
    String? slot,
    DateTime? at,
    String user = 'me',
    String device = 'phone',
  }) => write(
    EntryOp.add,
    on,
    amount: amount,
    slot: slot,
    at: at,
    user: user,
    device: device,
    source: EntrySource.increment,
  );
  Entry done(
    String on, {
    String? forPeriod,
    DateTime? at,
    String user = 'me',
    String device = 'phone',
  }) => write(
    EntryOp.complete,
    on,
    forPeriod: forPeriod,
    at: at,
    user: user,
    device: device,
  );
}

// ---------------------------------------------------------------------------
// The scenarios. Monday 16 Nov 2026 is the reference week throughout.

List<Scenario> scenarios() => [
  _reading(),
  _gym(),
  _water(),
  _medsTotal(),
  _medsPerSlot(),
  _cigarettesLimit(),
  _cigarettesCounter(),
  _airFilter(),
  _expenseReport(),
  _mood(),
  _dailyToWeekly(),
  _weekdayNames(),
  _listTurns(),
  _listSessions(),
  _weekdayTargets(),
  _weekdayTimes(),
  _twoDeviceSet(),
  _skipAndFailThenMet(),
  _sharedDoubleCompletion(),
  _sharedCountTogether(),
  _sharedUndoOnlyOwn(),
  _voidAComplete(),
  _strayResolution(),
  _monthEnd(),
  _pausedHabit(),
  _pausedChore(),
  _weekStartSunday(),
  _asOf(),
];

Scenario _reading() {
  final log = Log();
  log.add(1200, '2026-11-16'); // 20 minutes by timer
  log.add(900, '2026-11-16'); // and 15 more
  log.add(1200, '2026-11-17'); // Tuesday is not scheduled (S5)
  log.add(600, '2026-11-18');
  return Scenario(
    id: 'reading-three-days-a-week',
    title:
        'Reading Mon/Wed/Fri, 30 min: 20 + 15 minutes complete Monday; '
        'Tuesday is unscheduled; Wednesday is open at 10 minutes',
    rules: ['S5', 'E2'],
    today: '2026-11-18',
    from: '2026-11-16',
    items: [
      item('Reading', [
        ver(
          const Schedule(Weekdays({1, 3, 5})),
          tracks: [
            counted(1800, type: MeasureType.duration, input: InputMethod.timer),
          ],
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _gym() {
  final log = Log();
  for (final day in ['2026-11-09', '2026-11-10', '2026-11-11']) {
    log.add(1, day);
  }
  log.add(1, '2026-11-16');
  log.add(1, '2026-11-18');
  log.add(1, '2026-11-18'); // a second visit the same day is the same day
  return Scenario(
    id: 'gym-three-times-a-week',
    title:
        'Gym 3 times a week, distinct days: a full week, then Monday and '
        'Wednesday close partial at 0.67 and leave the streak alone',
    rules: ['G1', 'K3'],
    today: '2026-11-24',
    from: '2026-11-09',
    to: '2026-11-22',
    items: [
      item('Gym', [
        ver(
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [counted(3, agg: Aggregation.distinctDays)],
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _water() {
  final log = Log();
  for (var i = 0; i < 8; i++) {
    log.add(1, '2026-11-15');
  }
  for (var i = 0; i < 8; i++) {
    log.add(1, '2026-11-16');
  }
  log.write(EntryOp.set, '2026-11-16', amount: 6);
  return Scenario(
    id: 'water-eight-glasses',
    title:
        'Water, 8 glasses: eight taps complete Sunday; on Monday a later '
        'set 6 reopens the day',
    rules: ['E1', 'E2'],
    today: '2026-11-16',
    from: '2026-11-15',
    items: [
      item('Water', [
        ver(
          daily(),
          tracks: [counted(8, type: MeasureType.quantity, unit: 'glasses')],
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Schedule _twiceDaily() => Schedule(
  Every(1, EveryUnit.day, d('2026-01-01')),
  slots: const ['morning', 'evening'],
);

Scenario _medsTotal() {
  final log = Log();
  log.add(1, '2026-11-15', slot: 'morning');
  log.add(1, '2026-11-15', slot: 'morning'); // any time counts for the day
  log.add(1, '2026-11-16', slot: 'morning'); // one dose: partial at close
  return Scenario(
    id: 'meds-twice-daily',
    title:
        'Meds twice daily: two doses at any time complete the day; one dose '
        'closes partial; today both slots are open',
    rules: ['S8', 'K3'],
    today: '2026-11-17',
    from: '2026-11-15',
    items: [
      item('Meds', [
        ver(_twiceDaily(), tracks: [counted(2)]),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _medsPerSlot() {
  final log = Log();
  log.add(1, '2026-11-16', slot: 'morning');
  log.add(1, '2026-11-16', slot: 'morning');
  log.add(1, '2026-11-17', slot: 'morning');
  return Scenario(
    id: 'meds-per-slot',
    title:
        'Meds checked per slot: two morning doses meet only the morning, so '
        'the day closes partial',
    rules: ['S9'],
    today: '2026-11-17',
    from: '2026-11-16',
    items: [
      item('Meds', [
        ver(
          _twiceDaily(),
          tracks: [counted(2)],
          policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _cigarettesLimit() {
  final log = Log();
  // Thursday: three, none left, so kept once the day is over.
  for (var i = 0; i < 3; i++) {
    log.add(1, '2026-11-12');
  }
  // Friday: a fourth fails at once; voiding it puts the day back within.
  for (var i = 0; i < 3; i++) {
    log.add(1, '2026-11-13');
  }
  final fourth = log.add(1, '2026-11-13');
  log.write(EntryOp.void_, '2026-11-13', voids: fourth.id);
  // Saturday: a fourth stays.
  for (var i = 0; i < 4; i++) {
    log.add(1, '2026-11-14');
  }
  // Sunday: two, then "done for today" with one left.
  log.add(1, '2026-11-15');
  log.add(1, '2026-11-15');
  log.done('2026-11-15');
  // Monday: never opened. Tuesday: nothing logged, still to be answered.
  // Wednesday (today): one so far.
  log.add(1, '2026-11-18');
  return Scenario(
    id: 'cigarettes-limit-three',
    title:
        'Cigarettes, limit 3: three used is kept once the day is over; a 4th '
        'fails, and voiding it is kept again; "none today" keeps it; a day '
        'with nothing logged is open for one more day, then unconfirmed; '
        'today shows 2 left',
    rules: ['AV3', 'AV5', 'E5'],
    today: '2026-11-18',
    from: '2026-11-12',
    items: [
      item('Cigarettes', [
        ver(
          daily(),
          tracks: [counted(3, c: Comparator.atMost)],
          policy: const Policy(behaviour: Behaviour.avoidLimit),
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _cigarettesCounter() {
  final log = Log();
  log.add(4, '2026-11-14');
  return Scenario(
    id: 'cigarettes-counter',
    title:
        'Cigarettes, counter: every day is tracked; shows the count and the '
        'days since the last one',
    rules: ['AV1'],
    today: '2026-11-16',
    from: '2026-11-13',
    items: [
      item('Cigarettes', [
        ver(
          daily(),
          tracks: [counted(1)],
          policy: const Policy(behaviour: Behaviour.avoidCounter),
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _airFilter() {
  final log = Log();
  log.done('2026-03-01');
  // Remembered later: it was done again on 10 Mar.
  log.done('2026-03-10', at: DateTime.utc(2026, 5, 1, 9));
  return Scenario(
    id: 'air-filter-every-90-days',
    title:
        'Air filter every 90 days: done 1 Mar would be due 30 May; a record '
        'for 10 Mar, added later, moves it to 8 Jun; due soon from 1 Jun',
    rules: ['S6', 'CH1'],
    today: '2026-06-01',
    from: '2026-01-01',
    items: [
      item('Air filter', [
        ver(const Schedule(AfterCompletion(90, EveryUnit.day))),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _expenseReport() {
  final log = Log();
  log.done('2026-11-16', forPeriod: '2026-09-30');
  return Scenario(
    id: 'monthly-expense-report',
    title:
        'Monthly expense report, last day of the month: September done late; '
        'October missed is one overdue row; no streak',
    rules: ['S4a', 'TK6', 'CH6'],
    today: '2026-11-16',
    from: '2026-09-01',
    items: [
      item('Expense report', [
        ver(const Schedule(MonthDays({MonthDays.lastDay})), from: '2026-09-01'),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _mood() {
  final log = Log();
  log.write(EntryOp.set, '2026-11-15', amount: 3, trackId: 'mood');
  log.write(EntryOp.set, '2026-11-16', amount: 2, trackId: 'mood');
  log.write(EntryOp.set, '2026-11-16', amount: 4, trackId: 'mood');
  return Scenario(
    id: 'mood-rating',
    title:
        'Mood, rating 1 to 5 with no target: periods are tracked; the '
        'latest rating each day counts',
    rules: ['RT1', 'RT2'],
    today: '2026-11-16',
    from: '2026-11-14',
    items: [
      item('Mood', [
        ver(
          daily(),
          tracks: const [
            Track(
              id: 'mood',
              measurement: Measurement(
                MeasureType.rating,
                scaleMin: 1,
                scaleMax: 5,
              ),
              target: Target(
                Comparator.atLeast,
                0,
                aggregation: Aggregation.latest,
              ),
              required: false,
            ),
          ],
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _dailyToWeekly() {
  final log = Log();
  for (final day in ['2026-11-06', '2026-11-07', '2026-11-08']) {
    log.done(day);
  }
  log.add(1, '2026-11-10');
  return Scenario(
    id: 'daily-to-weekly',
    title:
        'Daily changed to once a week from 9 Nov: old days keep the daily '
        'schedule, and the streak runs across the change',
    rules: ['V1', 'V2'],
    today: '2026-11-18',
    from: '2026-11-06',
    to: '2026-11-15',
    items: [
      item('Stretch', [
        ver(daily(), from: '2026-11-01'),
        ver(
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          id: 'v2',
          from: '2026-11-09',
          tracks: [counted(1)],
          createdAt: made.add(const Duration(days: 1)),
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _weekdayNames() {
  final log = Log();
  log.done('2026-11-16');
  log.done('2026-11-19');
  Schedule gym(Map<int, String> names) => Schedule(
    const Weekdays({1, 4, 6}),
    variations: Variations.byWeekday(names),
  );
  return Scenario(
    id: 'gym-legs-and-arms',
    title:
        'Gym on Monday (Legs), Thursday (Arms) and Saturday; from 23 Nov '
        'Monday is Back. Days before the edit keep their name, and one streak '
        'runs through',
    rules: ['VR1', 'VR2', 'V2'],
    today: '2026-11-23',
    from: '2026-11-16',
    items: [
      item('Gym', [
        ver(gym({1: 'Legs', 4: 'Arms'}), from: '2026-11-16'),
        ver(
          gym({1: 'Back', 4: 'Arms'}),
          id: 'v2',
          from: '2026-11-22',
          createdAt: made.add(const Duration(days: 1)),
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _weekdayTimes() {
  final log = Log()
    ..add(1, '2026-11-20', slot: '08:00')
    ..add(1, '2026-11-20', slot: '20:00')
    ..add(1, '2026-11-21', slot: '10:00')
    ..add(1, '2026-11-22', slot: '08:00');
  return Scenario(
    id: 'meds-once-on-saturday',
    title:
        'Meds at 8:00 and 20:00, on Saturday once at 10:00. One dose is '
        'enough on Saturday, and not on Sunday',
    rules: ['VR9', 'S9'],
    today: '2026-11-23',
    from: '2026-11-20',
    items: [
      item('Meds', [
        ver(
          Schedule(
            Every(1, EveryUnit.day, d('2026-11-20')),
            slots: const ['08:00', '20:00'],
            variations: const Variations.byWeekday(
              {},
              times: {
                6: ['10:00'],
              },
            ),
          ),
          from: '2026-11-20',
          tracks: [
            perSlotTrack(2, byDay: const {6: 1}),
          ],
          policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
        ),
      ]),
    ],
    entries: log.entries,
  );
}

/// A list of a deep and a quick clean, from Monday.
Schedule _cleans(
  ScheduleRule rule, {
  OnMissedLine onMissed = OnMissedLine.again,
}) => Schedule(
  rule,
  variations: Variations.list(
    const [VariationLine('a', 'Deep clean'), VariationLine('b', 'Quick clean')],
    start: ListStart(d('2026-11-16'), 'a'),
    onMissed: onMissed,
  ),
);

Scenario _listTurns() {
  const monday = '2026-11-16';
  final entries = <Entry>[];
  final items = <Item>[];
  // One item for each row of the table: what happened on Monday, and what
  // Tuesday is for.
  void row(
    String id,
    String name,
    void Function(Log log) monday, {
    OnMissedLine onMissed = OnMissedLine.again,
    List<Track>? tracks,
  }) {
    final log = Log(id);
    monday(log);
    entries.addAll(log.entries);
    items.add(
      item(name, [
        ver(
          _cleans(Every(1, EveryUnit.day, d('2026-01-01')), onMissed: onMissed),
          item: id,
          from: '2026-11-16',
          tracks: tracks,
        ),
      ], id: id),
    );
  }

  row('i1', 'Done', (log) => log.done(monday));
  row(
    'i2',
    'The other one done',
    (log) => log.write(EntryOp.complete, monday, line: 'b'),
  );
  row('i3', 'Skipped', (log) => log.write(EntryOp.skip, monday));
  row(
    'i4',
    'Started, not finished',
    (log) => log.add(15, monday), // the deep clean asks for 40 minutes
    tracks: [
      const Track(
        id: 'main',
        measurement: Measurement(MeasureType.duration, unit: 'min', step: 5),
        target: Target(Comparator.atLeast, 40, lineValues: {'a': 40, 'b': 10}),
        inputMethod: InputMethod.increment,
      ),
    ],
  );
  row('i5', 'Missed, same one again', (_) {});
  row('i6', 'Missed, carry on', (_) {}, onMissed: OnMissedLine.carryOn);
  row('i7', 'Done and undone', (log) {
    final e = log.done(monday);
    log.write(EntryOp.void_, monday, voids: e.id);
  });
  return Scenario(
    id: 'cleaning-list-whose-turn',
    title:
        'A deep clean, then a quick one. Each item had something else happen '
        'on Monday; Tuesday says whose turn it is',
    rules: ['VR5', 'VR6', 'VR7', 'G3c'],
    today: '2026-11-17',
    from: monday,
    items: items,
    entries: entries,
  );
}

Scenario _listSessions() {
  final log = Log();
  log.add(1, '2026-11-16'); // A
  log.add(1, '2026-11-18'); // B
  log.add(1, '2026-11-20'); // C, and the week is met
  log.add(1, '2026-11-24'); // A again, in the next week
  return Scenario(
    id: 'workouts-a-b-c',
    title:
        'Workouts A, B and C, 3 times a week: the list moves on with each '
        'session, across weeks. B is up',
    rules: ['VR5'],
    today: '2026-11-25',
    from: '2026-11-16',
    items: [
      item('Workout', [
        ver(
          Schedule(
            const PeriodQuota(QuotaPeriod.week),
            variations: Variations.list(const [
              VariationLine('a', 'Workout A'),
              VariationLine('b', 'Workout B'),
              VariationLine('c', 'Workout C'),
            ], start: ListStart(d('2026-11-16'), 'a')),
          ),
          from: '2026-11-16',
          tracks: [counted(3)],
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _weekdayTargets() {
  final log = Log();
  log.add(5, '2026-11-16'); // Monday, the usual 5
  log.add(5, '2026-11-17'); // Tuesday asks for 6: short
  log.add(10, '2026-11-21'); // Saturday asks for 10
  log.add(6, '2026-11-24'); // the next Tuesday, met
  log.add(10, '2026-11-28'); // the next Saturday asks for 12: short
  Track run(Map<int, num> byDay) => Track(
    id: 'main',
    measurement: const Measurement(MeasureType.quantity, unit: 'km', step: 1),
    target: Target(Comparator.atLeast, 5, dayOverrides: byDay),
    inputMethod: InputMethod.increment,
  );
  return Scenario(
    id: 'run-more-on-some-days',
    title:
        'Run 5 km a day, 6 on Tuesday and 10 on Saturday; from 23 Nov Saturday '
        'is 12. Each day is judged on its own target, and Saturday 21 Nov '
        'keeps the 10 it had',
    rules: ['G3', 'G3a', 'G3b', 'V2', 'V3'],
    today: '2026-11-29',
    from: '2026-11-16',
    items: [
      item('Run', [
        ver(
          daily(),
          from: '2026-11-16',
          tracks: [
            run({2: 6, 6: 10}),
          ],
        ),
        ver(
          daily(),
          id: 'v2',
          from: '2026-11-23',
          tracks: [
            run({2: 6, 6: 12}),
          ],
          createdAt: made.add(const Duration(days: 1)),
        ),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _twoDeviceSet() {
  final log = Log();
  final at = DateTime.utc(2026, 11, 16, 20);
  log.write(EntryOp.set, '2026-11-16', amount: 5, device: 'tablet', at: at);
  log.write(EntryOp.set, '2026-11-16', amount: 3, device: 'phone', at: at);
  return Scenario(
    id: 'same-day-set-on-two-devices',
    title:
        'A set at the same instant on two devices: the order is (recordedAt, '
        'id), so the later id\'s 3 wins over the tablet\'s 5, whatever the '
        'devices are called',
    rules: ['E1', 'SY6'],
    today: '2026-11-16',
    from: '2026-11-16',
    items: [
      item('Water', [
        ver(daily(), tracks: [counted(8)]),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _skipAndFailThenMet() {
  final log = Log();
  log.write(EntryOp.skip, '2026-11-15');
  log.add(1, '2026-11-15');
  log.add(1, '2026-11-15');
  log.write(EntryOp.fail, '2026-11-16');
  log.add(1, '2026-11-16');
  log.add(1, '2026-11-16');
  log.write(EntryOp.skip, '2026-11-17');
  return Scenario(
    id: 'skip-or-fail-then-met',
    title:
        'A skip then the target met: met wins; a fail then the target met: '
        'met wins; a skip alone is skipped',
    rules: ['E9'],
    today: '2026-11-18',
    from: '2026-11-15',
    to: '2026-11-17',
    items: [
      item('Pushups', [
        ver(daily(), tracks: [counted(2)]),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _voidAComplete() {
  final log = Log();
  log.done('2026-11-13');
  log.done('2026-11-14');
  final last = log.done('2026-11-15');
  log.write(EntryOp.void_, '2026-11-15', voids: last.id);
  return Scenario(
    id: 'void-a-complete',
    title:
        'Voiding the complete that closed a day re-judges it as failed; '
        '"never miss twice" keeps the streak at 2',
    rules: ['E5', 'K4'],
    today: '2026-11-16',
    from: '2026-11-13',
    to: '2026-11-15',
    items: [
      item('Walk', [ver(daily())]),
    ],
    entries: log.entries,
  );
}

Scenario _strayResolution() {
  final log = Log();
  log.write(EntryOp.skip, '2026-11-17', forPeriod: '2026-11-17');
  return Scenario(
    id: 'resolution-for-a-missing-period',
    title:
        'A skip for a Tuesday on a Mondays-only item matches no period: it '
        'is ignored and counted as an unmatched log',
    rules: ['FP3'],
    today: '2026-11-18',
    from: '2026-11-16',
    to: '2026-11-17',
    items: [
      item('Bins', [
        ver(const Schedule(Weekdays({1}))),
      ]),
    ],
    entries: log.entries,
  );
}

Scenario _monthEnd() => Scenario(
  id: 'month-end-clamp',
  title: 'Monthly from 31 Jan clamps to 28 Feb, then back to 31 Mar',
  rules: ['S1'],
  today: '2026-04-01',
  from: '2026-01-31',
  to: '2026-03-31',
  items: [
    item('Rent', [ver(Schedule(Every(1, EveryUnit.month, d('2026-01-31'))))]),
  ],
);

Pause pause(String id, String from, String? to, {String? itemId}) => Pause(
  id: id,
  itemId: itemId,
  from: d(from),
  to: to == null ? null : d(to),
  createdAt: made,
  createdBy: 'me',
);

Scenario _pausedHabit() {
  final log = Log();
  log.done('2026-11-12');
  log.done('2026-11-13');
  log.done('2026-11-16'); // met inside the pause: met wins
  log.done('2026-11-18');
  return Scenario(
    id: 'paused-habit',
    title:
        'A daily habit paused 14 to 17 Nov: the paused days are excused and '
        'the streak carries over them; a day met inside the pause stays met',
    rules: ['L2', 'K1'],
    today: '2026-11-18',
    from: '2026-11-12',
    items: [
      item('Walk', [ver(daily())]),
    ],
    entries: log.entries,
    pauses: [pause('p1', '2026-11-14', '2026-11-17', itemId: 'i1')],
  );
}

Scenario _pausedChore() {
  final waits = Log('i1');
  waits.done('2026-11-01');
  final keeps = Log('i2');
  keeps.done('2026-11-01');
  return Scenario(
    id: 'paused-overdue-items',
    title:
        'Two every-week chores due 8 Nov, everything paused 9 to 15 Nov: '
        'one waits (lateness starts after the pause), one keeps its deadline',
    rules: ['L2a', 'L2b', 'S4a'],
    today: '2026-11-18',
    from: '2026-11-01',
    items: [
      item('Plants', id: 'i1', [
        ver(const Schedule(AfterCompletion(7, EveryUnit.day)), item: 'i1'),
      ]),
      item('Bills', id: 'i2', [
        ver(
          const Schedule(AfterCompletion(7, EveryUnit.day)),
          item: 'i2',
          policy: const Policy(pauseLateness: PauseLateness.keepsDeadline),
        ),
      ]),
    ],
    entries: [...waits.entries, ...keeps.entries],
    pauses: [pause('p1', '2026-11-09', '2026-11-15')],
  );
}

Scenario _weekStartSunday() {
  final log = Log();
  log.add(1, '2026-11-15'); // a Sunday: the first day of its week
  log.add(1, '2026-11-17');
  // Saturday at 02:00 UTC on Sunday: before the 4 am day start, so the
  // device stored it as Saturday, and a stored date never moves (T2).
  log.add(1, '2026-11-21', at: DateTime.utc(2026, 11, 22, 2));
  return Scenario(
    id: 'week-start-sunday',
    title:
        'Week start Sunday and day start 4 am: a 3-a-week quota counts '
        'Sunday 15 to Saturday 21 as one week, including a Saturday entry '
        'made at 2 am on Sunday',
    rules: ['T1', 'T2', 'G1'],
    today: '2026-11-22',
    from: '2026-11-15',
    to: '2026-11-21',
    items: [
      item('Gym', [
        ver(
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [counted(3)],
        ),
      ]),
    ],
    entries: log.entries,
    settings: UserSettings(weekStart: DateTime.sunday, dayStartHour: 4),
  );
}

Scenario _asOf() {
  final log = Log();
  log.done('2026-11-14');
  log.done('2026-11-15');
  // Done on Monday, but only logged that evening.
  log.done('2026-11-16', at: DateTime.utc(2026, 11, 16, 20));
  return Scenario(
    id: 'as-of-an-earlier-moment',
    title:
        'Evaluated as of Monday noon: an entry recorded that evening is not '
        'known yet, so Monday is still open',
    rules: ['E10'],
    today: '2026-11-16',
    from: '2026-11-14',
    asOf: DateTime.utc(2026, 11, 16, 12, 30),
    items: [
      item('Walk', [ver(daily())]),
    ],
    entries: log.entries,
  );
}

// ---------------------------------------------------------------------------
// Shared items, "one of us does it" (12.2, v0.3 step 2). Sam is the other
// member and writes from Sam's own phone.

/// [hour]:[minute] UTC on [on].
DateTime at(String on, int hour, [int minute = 0]) =>
    DateTime.parse('${on}T12:00:00Z').copyWith(hour: hour, minute: minute);

Scenario _sharedDoubleCompletion() {
  final log = Log();
  // Both offline on Monday: mine is listed (and would arrive) first, but
  // Sam's was recorded an hour earlier.
  log.done('2026-11-16', at: at('2026-11-16', 9));
  log.done('2026-11-16', at: at('2026-11-16', 8), user: 'sam', device: 'sams');
  // Tuesday at the same instant: the lower entry id breaks the tie (mine,
  // written first here), though my device's name sorts after Sam's.
  log.done('2026-11-17', at: at('2026-11-17', 7), device: 'tablet');
  log.done('2026-11-17', at: at('2026-11-17', 7), user: 'sam', device: 'sams');
  return Scenario(
    id: 'shared-double-completion-offline',
    title:
        'Both members mark the bins done offline: each day counts once, '
        'credited to the earlier recordedAt (Sam on Monday), and on a tie to '
        'the lower entry id, not the device (mine on Tuesday)',
    rules: ['SC1', 'SY1', 'SY2', 'SY6'],
    today: '2026-11-18',
    from: '2026-11-16',
    to: '2026-11-18',
    items: [
      item('Bins', [ver(daily())], mode: ItemMode.shared),
    ],
    entries: log.entries,
  );
}

Scenario _sharedCountTogether() {
  final log = Log();
  log.add(1, '2026-11-16');
  log.add(1, '2026-11-17', user: 'sam', device: 'sams');
  log.add(1, '2026-11-18');
  log.add(1, '2026-11-19', user: 'sam', device: 'sams');
  return Scenario(
    id: 'shared-count-together',
    title:
        'Water the plants 3 times a week between us: both members count '
        'toward one target, and the week is credited to whoever reached 3',
    rules: ['SC1', 'SY2'],
    today: '2026-11-20',
    from: '2026-11-16',
    items: [
      item('Plants', [
        ver(
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [counted(3)],
        ),
      ], mode: ItemMode.shared),
    ],
    entries: log.entries,
  );
}

Scenario _sharedUndoOnlyOwn() {
  final log = Log();
  final mine = log.done('2026-11-16');
  // Sam's undo of my entry is ignored; on Tuesday I undo my own.
  log.write(
    EntryOp.void_,
    '2026-11-16',
    voids: mine.id,
    user: 'sam',
    device: 'sams',
  );
  final tuesday = log.done('2026-11-17');
  log.write(EntryOp.void_, '2026-11-17', voids: tuesday.id);
  return Scenario(
    id: 'shared-undo-only-own',
    title:
        'An undo retracts only its writer\'s entry: Sam\'s undo of my Monday '
        'changes nothing; my own undo of Tuesday leaves it open',
    rules: ['SY3', 'E5'],
    today: '2026-11-17',
    from: '2026-11-16',
    to: '2026-11-17',
    items: [
      item('Dishes', [ver(daily())], mode: ItemMode.shared),
    ],
    entries: log.entries,
  );
}
