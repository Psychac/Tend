import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

class FakeZones implements ZoneResolver {
  FakeZones([this.offsets = const {}]);
  final Map<String, Duration> offsets;

  @override
  Duration offsetAt(String zone, DateTime instant) =>
      offsets[zone] ?? Duration.zero;
}

/// 2026-11-16 (a Monday) at 09:00 UTC.
final now = DateTime.utc(2026, 11, 16, 9, 0);

int _id = 0;

WriteContext ctx({
  DateTime? at,
  UserSettings? settings,
  Map<String, Duration> offsets = const {},
}) => WriteContext(
  userId: 'u1',
  deviceId: 'd1',
  deviceZone: 'UTC',
  clock: FixedClock(at ?? now),
  zones: FakeZones(offsets),
  newId: () => 'id${++_id}',
  settings: settings,
);

NewItem make(
  WriteContext c,
  Schedule schedule, {
  List<Track>? tracks,
  Policy policy = const Policy(),
  String name = 'Thing',
}) => createItem(
  c,
  name: name,
  schedule: schedule,
  tracks: tracks,
  policy: policy,
).require;

ItemView viewOf(
  NewItem n,
  WriteContext c, {
  List<Entry> entries = const [],
  List<ItemEvent> events = const [],
}) => buildItemView(
  Item(
    id: n.item.id,
    structure: n.item.structure,
    name: n.item.name,
    timezone: n.item.timezone,
    mode: n.item.mode,
    createdBy: n.item.createdBy,
    createdAt: n.item.createdAt,
    versions: [n.version],
    events: events,
  ),
  entries: entries,
  today: c.todayFor(n.item.timezone),
);

Schedule dailySchedule(WriteContext c) =>
    Schedule(Every(1, EveryUnit.day, c.todayFor('UTC')));

Track countTrack(num target, {num? step, InputMethod? input}) => Track(
  id: 'main',
  measurement: Measurement(MeasureType.count, step: step),
  target: Target(Comparator.atLeast, target),
  inputMethod: input ?? InputMethod.manual,
);

void main() {
  group('creating items (4.1, 6)', () {
    test('createItem builds an item and its first version', () {
      final c = ctx();
      final n = createItem(
        c,
        name: ' Read ',
        schedule: dailySchedule(c),
      ).require;
      expect(n.item.name, 'Read');
      expect(n.item.structure, Structure.simple);
      expect(n.item.timezone, 'UTC');
      expect(n.version.itemId, n.item.id);
      expect(n.version.tracks, [Track.check()]);
      expect(n.item.createdBy, 'u1');
    });

    test('4.1 an empty name is refused', () {
      final c = ctx();
      final r = createItem(c, name: '  ', schedule: dailySchedule(c));
      expect(r.ok, isFalse);
      expect(r.issues.single.rule, '4.1');
    });

    test('6.1 an invalid schedule is refused', () {
      final c = ctx();
      final r = createItem(
        c,
        name: 'x',
        schedule: const Schedule(Weekdays({})),
      );
      expect(r.ok, isFalse);
    });

    test('T5 the zone defaults to the home zone, then the device zone', () {
      expect(
        createItem(
          ctx(settings: UserSettings(homeTimezone: 'Asia/Kolkata')),
          name: 'x',
          schedule: const Schedule(AsNeeded()),
        ).require.item.timezone,
        'Asia/Kolkata',
      );
      expect(
        createItem(
          ctx(),
          name: 'x',
          schedule: const Schedule(AsNeeded()),
        ).require.item.timezone,
        'UTC',
      );
      expect(
        createItem(
          ctx(),
          name: 'x',
          schedule: const Schedule(AsNeeded()),
          timezone: 'America/New_York',
        ).require.item.timezone,
        'America/New_York',
      );
    });

    test('T5 a new item takes its first day in its own zone', () {
      final c = ctx(
        at: DateTime.utc(2026, 11, 16, 20),
        offsets: {'Asia/Kolkata': const Duration(hours: 5, minutes: 30)},
      );
      final n = createItem(
        c,
        name: 'x',
        schedule: const Schedule(AsNeeded()),
        timezone: 'Asia/Kolkata',
      ).require;
      expect(n.version.effectiveFrom, d('2026-11-17'));
    });

    test(
      'C3 a quota created mid-week already counts the week it was made in',
      () {
        final c = ctx(at: DateTime.utc(2026, 11, 18, 9)); // Wednesday
        final n = make(
          c,
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [countTrack(3)],
        );
        expect(n.version.effectiveFrom, d('2026-11-16'));
        final v = viewOf(n, c);
        expect(v.isDue, isTrue);
        expect(v.current!.occurrence.periodStart, d('2026-11-16'));
      },
    );

    test('4.5 the week start setting moves the first period', () {
      final c = ctx(
        at: DateTime.utc(2026, 11, 18, 9),
        settings: UserSettings(weekStart: DateTime.sunday),
      );
      expect(
        firstEffectiveFrom(
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          d('2026-11-18'),
          weekStart: DateTime.sunday,
        ),
        d('2026-11-15'),
      );
      expect(c.settings.weekStart, DateTime.sunday);
    });

    test(
      'a monthly quota starts at the first of the month; other kinds today',
      () {
        expect(
          firstEffectiveFrom(
            const Schedule(PeriodQuota(QuotaPeriod.month)),
            d('2026-11-18'),
          ),
          d('2026-11-01'),
        );
        expect(
          firstEffectiveFrom(const Schedule(Weekdays({1})), d('2026-11-18')),
          d('2026-11-18'),
        );
      },
    );

    test('PR1 11.2 every preset makes a valid item', () {
      for (final p in presets) {
        final r = createFromPreset(ctx(), p);
        expect(r.ok, isTrue, reason: '${p.id}: ${r.issues}');
        expect(r.require.item.presetId, p.id);
        expect(r.require.item.name, p.name);
      }
    });

    test('PR1 11.2 preset ids are unique and the list is the starter 23', () {
      expect(presets.map((p) => p.id).toSet().length, presets.length);
      expect(presets.length, 23);
    });

    test('11.2 typing filters the presets', () {
      expect(
        filterPresets('water').map((p) => p.id),
        containsAll(['water', 'purifier']),
      );
      expect(filterPresets('  ').length, presets.length);
      expect(filterPresets('zzz'), isEmpty);
    });

    test('U3 a preset can make a weekly chore overdue instead of failed', () {
      final vacuum = createFromPreset(
        ctx(),
        presets.firstWhere((p) => p.id == 'vacuum'),
      ).require;
      final info = profileOf(vacuum.item, vacuum.version);
      expect(info.onMiss, OnMiss.overdue);
      expect(info.trackStreak, isFalse);
    });

    test('11.2 "from when I last did it" presets are chores', () {
      final sheets = createFromPreset(
        ctx(),
        presets.firstWhere((p) => p.id == 'bedsheets'),
      ).require;
      expect(profileOf(sheets.item, sheets.version).profile, Profile.chore);
      expect(
        sheets.version.schedule.rule,
        const AfterCompletion(2, EveryUnit.week),
      );
    });

    test('11.2 drink water is a count of 8 glasses by increment', () {
      final w = createFromPreset(
        ctx(),
        presets.firstWhere((p) => p.id == 'water'),
      ).require;
      final t = w.version.tracks.single;
      expect(t.target!.value, 8);
      expect(t.measurement.unit, 'glasses');
      expect(t.inputMethod, InputMethod.increment);
    });

    test('11.2 the gym preset is three times a week', () {
      final g = createFromPreset(
        ctx(),
        presets.firstWhere((p) => p.id == 'gym'),
      ).require;
      expect(g.version.schedule.rule, const PeriodQuota(QuotaPeriod.week));
      expect(mainTrack(g.version)!.target!.value, 3);
    });

    test('G2 the gym preset counts days, not taps', () {
      final c = ctx();
      final g = createFromPreset(
        c,
        presets.firstWhere((p) => p.id == 'gym'),
      ).require;
      final item = g.item.copy(g.version);
      final v0 = buildItemView(
        item,
        entries: const [],
        today: c.todayFor('UTC'),
      );
      final a = markDone(c, v0, itemEntries: const []).require;
      final v1 = buildItemView(item, entries: [a], today: c.todayFor('UTC'));
      final b = markDone(c, v1, itemEntries: [a]).require;
      final v2 = buildItemView(item, entries: [a, b], today: c.todayFor('UTC'));
      expect(v2.current!.result.progress, 1);
      expect(statusOf(v2), const StatusQuota(1, 3, QuotaPeriod.week));
    });

    test('11.2 the trash preset is Monday and Thursday, in ISO numbers', () {
      final t = createFromPreset(
        ctx(),
        presets.firstWhere((p) => p.id == 'trash'),
      ).require;
      expect(t.version.schedule.rule, const Weekdays({1, 4}));
    });
  });

  group('marking done (UX 3.1, 5.2, FP2)', () {
    test('a check item records complete', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final r = markDone(c, viewOf(n, c), itemEntries: const []);
      final e = r.require;
      expect(e.op, EntryOp.complete);
      expect(e.occurredOn, d('2026-11-16'));
      expect(e.recordedAt, now);
      expect(e.occurredAt, now);
      expect(e.userId, 'u1');
      expect(e.deviceId, 'd1');
      expect(e.itemId, n.item.id);
      expect(e.forPeriod, isNull);
      expect(e.visibility, EntryVisibility.private);
    });

    test('I2 increment adds its step, one per tap', () {
      final c = ctx();
      final n = make(
        c,
        dailySchedule(c),
        tracks: [countTrack(8, step: 1, input: InputMethod.increment)],
      );
      final e = markDone(c, viewOf(n, c), itemEntries: const []).require;
      expect(e.op, EntryOp.add);
      expect(e.amount, 1);
      expect(e.source, EntrySource.increment);
    });

    test('I2 increment with no step adds 1', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      expect(
        markDone(c, viewOf(n, c), itemEntries: const []).require.amount,
        1,
      );
    });

    test('I2 a typed amount adds that amount, recorded as manual', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final e = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 3,
      ).require;
      expect(e.amount, 3);
      expect(e.source, EntrySource.manual);
    });

    test('I2 completeAll writes complete; a typed amount is still an add', () {
      final c = ctx();
      final n = make(
        c,
        dailySchedule(c),
        tracks: [countTrack(8, input: InputMethod.completeAll)],
      );
      final all = markDone(c, viewOf(n, c), itemEntries: const []).require;
      expect(all.op, EntryOp.complete);
      expect(all.amount, isNull);
      final typed = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 3,
      ).require;
      expect(typed.op, EntryOp.add);
    });

    test(
      'I1 the input method changes how it is recorded, never the result',
      () {
        final c = ctx();
        final tapped = make(
          c,
          dailySchedule(c),
          tracks: [countTrack(2, step: 1, input: InputMethod.increment)],
        );
        final typed = make(
          c,
          dailySchedule(c),
          tracks: [countTrack(2, input: InputMethod.manual)],
        );
        final taps = <Entry>[];
        for (var i = 0; i < 2; i++) {
          taps.add(
            markDone(
              c,
              viewOf(tapped, c, entries: taps),
              itemEntries: taps,
            ).require,
          );
        }
        final one = markDone(
          c,
          viewOf(typed, c),
          itemEntries: const [],
          amount: 2,
        ).require;
        final a = viewOf(tapped, c, entries: taps).periods.last.result;
        final b = viewOf(typed, c, entries: [one]).periods.last.result;
        expect(taps.map((e) => e.source).toSet(), {EntrySource.increment});
        expect(one.source, EntrySource.manual);
        expect([b.state, b.progress, b.ratio], [a.state, a.progress, a.ratio]);
        expect(a.state, PeriodState.completed);
      },
    );

    test('five taps then the status line reads 5 of 8', () {
      final c = ctx();
      final n = make(
        c,
        dailySchedule(c),
        tracks: [countTrack(8, step: 1, input: InputMethod.increment)],
      );
      final es = <Entry>[];
      for (var i = 0; i < 5; i++) {
        es.add(markDone(c, viewOf(n, c, entries: es), itemEntries: es).require);
      }
      expect(
        statusOf(viewOf(n, c, entries: es)),
        isA<StatusAmount>()
            .having((s) => s.done, 'done', 5)
            .having((s) => s.target, 'target', 8),
      );
    });

    test('completing a check item removes it from what is due', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final e = markDone(c, viewOf(n, c), itemEntries: const []).require;
      expect(viewOf(n, c, entries: [e]).isDue, isFalse);
    });

    test('T1 the tracking date uses the item zone and the day start', () {
      final c = ctx(
        at: DateTime.utc(2026, 11, 17, 2, 0),
        settings: UserSettings(dayStartHour: 4),
      );
      final n = make(c, Schedule(Every(1, EveryUnit.day, d('2026-11-01'))));
      final e = markDone(c, viewOf(n, c), itemEntries: const []).require;
      expect(e.occurredOn, d('2026-11-16'));
    });

    test(
      'E7 a time of day is recorded for a live tap but not for a backfill',
      () {
        final c = ctx();
        final n = make(c, dailySchedule(c));
        final live = markDone(c, viewOf(n, c), itemEntries: const []).require;
        final back = markDone(
          c,
          viewOf(n, c),
          itemEntries: const [],
          onDate: d('2026-11-15'),
        ).require;
        expect(live.occurredAt, isNotNull);
        expect(back.occurredAt, isNull);
      },
    );

    test('E7 a future date is refused', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final r = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        onDate: d('2026-11-20'),
      );
      expect(r.ok, isFalse);
      expect(r.issues.map((i) => i.rule), contains('E7'));
    });

    test('FP2 completing an overdue task names its period, so it counts', () {
      final c = ctx();
      final early = ctx(at: DateTime.utc(2026, 11, 1, 9));
      final n = createItem(
        early,
        name: 'Pay',
        schedule: Schedule(OneTime(d('2026-11-10')), startOn: d('2026-11-01')),
      ).require;
      final v = viewOf(n, c);
      expect(v.isOverdue, isTrue);
      final e = markDone(c, v, itemEntries: const []).require;
      expect(e.forPeriod, v.current!.occurrence.key);
      final after = viewOf(n, c, entries: [e]);
      expect(after.isDue, isFalse);
      expect(after.done, isTrue);
    });

    test('FP2 done early is recorded against the period it is for', () {
      final c = ctx();
      final n = make(
        c,
        const Schedule(PeriodQuota(QuotaPeriod.month)),
        tracks: [countTrack(1)],
      );
      final v = viewOf(n, c);
      final next = occurrences(
        itemId: n.item.id,
        versions: [n.version],
        from: d('2026-12-01'),
        to: d('2026-12-31'),
      ).first;
      final e = markDone(c, v, itemEntries: const [], occurrence: next).require;
      expect(e.forPeriod, d('2026-12-01'));
    });

    test('6.5 an entry for a moved occurrence still counts for it', () {
      final c = ctx();
      final n = make(c, const Schedule(Weekdays({1, 3})));
      final item = Item(
        id: n.item.id,
        name: 'x',
        timezone: 'UTC',
        createdBy: 'u',
        createdAt: now,
        versions: [n.version],
      );
      final move = OccurrenceOverride(
        id: 'o',
        itemId: n.item.id,
        originalPeriodStart: d('2026-11-18'),
        action: OverrideAction.move,
        newDate: d('2026-11-19'),
        createdAt: now,
        createdBy: 'u',
      );
      final entry = Entry(
        id: 'e1',
        userId: 'u',
        deviceId: 'd',
        itemId: n.item.id,
        op: EntryOp.complete,
        occurredOn: d('2026-11-19'),
        forPeriod: d('2026-11-18'),
        recordedAt: now,
        tz: 'UTC',
        idempotencyKey: 'k',
      );
      final out = evaluateItem(
        item: item,
        entries: [entry],
        today: d('2026-11-20'),
        from: d('2026-11-18'),
        to: d('2026-11-19'),
        overrides: [move],
      );
      expect(out.single.result.state, PeriodState.completed);
    });

    test('markDone with nothing due is refused', () {
      final c = ctx();
      final n = make(
        c,
        const Schedule(Weekdays({2})),
      ); // Tuesdays; today is Monday
      final r = markDone(c, viewOf(n, c), itemEntries: const []);
      expect(r.ok, isFalse);
      expect(r.issues.single.rule, 'DV1');
    });

    test('L1 an archived item accepts no new entries', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final ev = archiveItem(c, n.item);
      final r = markDone(
        c,
        viewOf(n, c, events: [ev]),
        itemEntries: const [],
        occurrence: viewOf(n, c).current!.occurrence,
      );
      expect(r.ok, isFalse);
      expect(r.issues.map((i) => i.rule), contains('L1'));
    });

    test('PV1 entries on a shared item are shared by default', () {
      final c = ctx();
      final n = createItem(
        c,
        name: 'x',
        schedule: dailySchedule(c),
        mode: ItemMode.shared,
      ).require;
      final e = markDone(c, viewOf(n, c), itemEntries: const []).require;
      expect(e.visibility, EntryVisibility.shared);
    });

    test('PV1 a rating stays private even on a shared item', () {
      final c = ctx();
      final n = createItem(
        c,
        name: 'mood',
        schedule: dailySchedule(c),
        mode: ItemMode.shared,
        tracks: const [
          Track(
            id: 'main',
            measurement: Measurement(MeasureType.rating),
            target: Target(Comparator.atLeast, 3),
          ),
        ],
      ).require;
      final e = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 4,
      ).require;
      expect(e.op, EntryOp.set);
      expect(e.visibility, EntryVisibility.private);
    });

    test('S9 the row slot is written on the entry', () {
      final c = ctx();
      final n = make(
        c,
        Schedule(
          Every(1, EveryUnit.day, d('2026-11-01')),
          slots: const ['morning', 'evening'],
        ),
        tracks: [countTrack(2)],
      );
      final e = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        slot: 'evening',
      ).require;
      expect(e.slot, 'evening');
    });
  });

  group('items with no schedule (HB3)', () {
    test('markDone logs an as-needed item as happening today', () {
      final c = ctx();
      final n = make(c, const Schedule(AsNeeded()));
      final v = viewOf(n, c);
      expect(v.isDue, isFalse);
      final e = markDone(c, v, itemEntries: const []).require;
      expect(e.op, EntryOp.complete);
      expect(e.occurredOn, d('2026-11-16'));
      expect(e.forPeriod, isNull);
      expect(
        statusOf(viewOf(n, c, entries: [e])),
        StatusLastLogged(d('2026-11-16')),
      );
    });

    test('a count-style as-needed item logs its step', () {
      final c = ctx();
      final n = make(c, const Schedule(AsNeeded()), tracks: [countTrack(1)]);
      final e = markDone(c, viewOf(n, c), itemEntries: const []).require;
      expect(e.op, EntryOp.add);
      expect(e.amount, 1);
    });

    test('logging again the same day is allowed and each tap is an entry', () {
      final c = ctx();
      final n = make(c, const Schedule(AsNeeded()));
      final a = markDone(c, viewOf(n, c), itemEntries: const []).require;
      final b = markDone(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
      ).require;
      expect(a.id, isNot(b.id));
    });

    test('a scheduled item with nothing due is still refused', () {
      final c = ctx();
      final n = make(c, const Schedule(Weekdays({2})));
      expect(markDone(c, viewOf(n, c), itemEntries: const []).ok, isFalse);
    });
  });

  group('period length (P1, U3)', () {
    test('approxPeriodDays', () {
      expect(approxPeriodDays(Every(1, EveryUnit.day, d('2026-11-01'))), 1);
      expect(approxPeriodDays(Every(2, EveryUnit.week, d('2026-11-01'))), 14);
      expect(approxPeriodDays(Every(1, EveryUnit.month, d('2026-11-01'))), 30);
      expect(approxPeriodDays(const AfterCompletion(3, EveryUnit.day)), 3);
      expect(approxPeriodDays(const PeriodQuota(QuotaPeriod.week)), 7);
      expect(approxPeriodDays(const PeriodQuota(QuotaPeriod.month)), 30);
      expect(approxPeriodDays(const Weekdays({1})), 1);
      expect(approxPeriodDays(const AsNeeded()), 1);
    });
  });

  group('idempotency (E8, TX32)', () {
    test('a retry with the same key is refused as a duplicate', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final first = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        idempotencyKey: 'tap-1',
      ).require;
      final again = markDone(
        c,
        viewOf(n, c, entries: [first]),
        itemEntries: [first],
        idempotencyKey: 'tap-1',
      );
      expect(again.ok, isFalse);
      expect(again.issues.single.rule, 'E8');
    });

    test('two taps without a key are two entries', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = markDone(c, viewOf(n, c), itemEntries: const []).require;
      final b = markDone(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
      ).require;
      expect(a.idempotencyKey, isNot(b.idempotencyKey));
    });

    test('TX32 the notification key depends only on what it is for', () {
      final a = notificationDoneKey('i1', d('2026-11-16'), slot: 'evening');
      expect(a, notificationDoneKey('i1', d('2026-11-16'), slot: 'evening'));
      expect(a, isNot(notificationDoneKey('i1', d('2026-11-16'))));
      expect(
        a,
        isNot(notificationDoneKey('i1', d('2026-11-17'), slot: 'evening')),
      );
    });
  });

  group('other writes', () {
    test('E9 skip writes a skip and the occurrence stops being due', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final e = skipOccurrence(c, viewOf(n, c), itemEntries: const []).require;
      expect(e.op, EntryOp.skip);
      expect(viewOf(n, c, entries: [e]).isDue, isFalse);
    });

    test('E9 fail writes a fail', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      expect(
        failOccurrence(c, viewOf(n, c), itemEntries: const []).require.op,
        EntryOp.fail,
      );
    });

    test('E1 setProgress replaces the day', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 5,
      ).require;
      final s = setProgress(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
        amount: 2,
      ).require;
      expect(s.op, EntryOp.set);
      expect(
        statusOf(viewOf(n, c, entries: [a, s])),
        isA<StatusAmount>()
            .having((s) => s.done, 'done', 2)
            .having((s) => s.target, 'target', 8),
      );
    });

    test('CH3 markDone records who, how long and what it cost', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final e = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        performedBy: 'the plumber',
        durationSeconds: 5400,
        cost: 1200,
        note: 'replaced the washer',
      ).require;
      expect(e.op, EntryOp.complete);
      expect(e.performedBy, 'the plumber');
      expect(e.durationSeconds, 5400);
      expect(e.cost, 1200);
    });

    test('CH3 a negative duration or cost is refused', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      for (final (secs, cost) in [(-1, null), (null, -5), (null, double.nan)]) {
        final r = markDone(
          c,
          viewOf(n, c),
          itemEntries: const [],
          durationSeconds: secs,
          cost: cost,
        );
        expect(r.ok, isFalse);
        expect(r.issues.map((i) => i.rule), contains('CH3'));
      }
    });

    test('CH3 a correction keeps the record details', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 5,
        performedBy: 'me',
        durationSeconds: 60,
        cost: 3.5,
      ).require;
      final fixed = correctEntry(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
        entryId: a.id,
        amount: 3,
      ).require[1];
      expect(
        [fixed.performedBy, fixed.durationSeconds, fixed.cost],
        ['me', 60, 3.5],
      );
    });

    test('E4 a negative typed amount is refused', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final r = setProgress(c, viewOf(n, c), itemEntries: const [], amount: -1);
      expect(r.ok, isFalse);
    });

    test('E5 undo voids the entry, and the item is due again', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final done = markDone(c, viewOf(n, c), itemEntries: const []).require;
      final undo = undoEntry(
        c,
        viewOf(n, c, entries: [done]),
        itemEntries: [done],
        entryId: done.id,
      ).require;
      expect(undo.op, EntryOp.void_);
      expect(undo.voids, done.id);
      expect(viewOf(n, c, entries: [done, undo]).isDue, isTrue);
    });

    test('E5 undoing something that does not exist is refused', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      expect(
        undoEntry(c, viewOf(n, c), itemEntries: const [], entryId: 'nope').ok,
        isFalse,
      );
    });

    test('E6 a correction is a void plus a superseding entry', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 5,
      ).require;
      final pair = correctEntry(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
        entryId: a.id,
        amount: 3,
      ).require;
      expect(pair.length, 2);
      expect(pair[0].op, EntryOp.void_);
      expect(pair[0].voids, a.id);
      expect(pair[1].supersedes, a.id);
      expect(pair[1].amount, 3);
      expect(pair[1].occurredOn, a.occurredOn);
      expect(
        statusOf(viewOf(n, c, entries: [a, ...pair])),
        isA<StatusAmount>()
            .having((s) => s.done, 'done', 3)
            .having((s) => s.target, 'target', 8),
      );
    });

    test('E6 correcting a missing entry is refused', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      expect(
        correctEntry(
          c,
          viewOf(n, c),
          itemEntries: const [],
          entryId: 'x',
          amount: 1,
        ).ok,
        isFalse,
      );
    });

    test('E5 a second undo of the same entry is refused (a double tap)', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final done = markDone(c, viewOf(n, c), itemEntries: const []).require;
      final undo = undoEntry(
        c,
        viewOf(n, c, entries: [done]),
        itemEntries: [done],
        entryId: done.id,
      ).require;
      final again = undoEntry(
        c,
        viewOf(n, c, entries: [done, undo]),
        itemEntries: [done, undo],
        entryId: done.id,
      );
      expect(again.ok, isFalse);
      expect(again.issues.single.rule, 'E5');
    });

    test('E5 E6 correcting an undone entry is refused, not brought back', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 3,
      ).require;
      final undo = undoEntry(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
        entryId: a.id,
      ).require;
      final r = correctEntry(
        c,
        viewOf(n, c, entries: [a, undo]),
        itemEntries: [a, undo],
        entryId: a.id,
        amount: 5,
      );
      expect(r.ok, isFalse);
      expect(r.issues.single.rule, 'E6');
    });

    test('E11 writes never alter an existing entry', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        amount: 5,
      ).require;
      final before = Map<String, Object?>.from(a.toRow());
      correctEntry(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
        entryId: a.id,
        amount: 3,
      );
      expect(a.toRow(), before);
    });
  });

  group('lifecycle writes (4.4)', () {
    test('L1 archive and restore events carry the day and the writer', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final a = archiveItem(c, n.item);
      final r = restoreItem(c, n.item);
      expect(a.kind, ItemEventKind.archive);
      expect(r.kind, ItemEventKind.restore);
      expect(a.onDate, d('2026-11-16'));
      expect(a.userId, 'u1');
    });

    test('L2 a pause is open-ended unless an end is given', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final open = pauseItem(c, item: n.item);
      expect(open.to, isNull);
      expect(open.itemId, n.item.id);
      expect(open.from, d('2026-11-16'));
      expect(
        pauseItem(c, item: n.item, until: d('2026-11-20')).to,
        d('2026-11-20'),
      );
    });

    test('L2 a pause with no item covers every item', () {
      expect(pauseItem(ctx()).itemId, isNull);
    });

    test('L4 resuming twice keeps the earliest end', () {
      final p = pauseItem(ctx());
      final once = resumePause(p, d('2026-11-20'));
      expect(resumePause(once, d('2026-11-25')).to, d('2026-11-20'));
      expect(resumePause(once, d('2026-11-18')).to, d('2026-11-18'));
    });

    test('L4 a dated pause resumed early ends then', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final p = pauseItem(c, item: n.item, until: d('2026-12-10'));
      expect(resumePause(p, d('2026-12-01')).to, d('2026-12-01'));
    });
  });

  group('behaviour is stored with the version (U6)', () {
    test('U6 a new item stores the default for its schedule', () {
      final c = ctx();
      final daily = make(c, dailySchedule(c)).version.policy;
      expect(daily.onMiss, OnMiss.fail);
      expect(daily.trackStreak, isTrue);
      final monthly = make(
        c,
        const Schedule(MonthDays({MonthDays.lastDay})),
      ).version.policy;
      expect(monthly.onMiss, OnMiss.overdue);
      expect(monthly.trackStreak, isFalse);
    });

    test(
      'U6 a choice the person made is kept, not replaced by the default',
      () {
        final c = ctx();
        final v = make(
          c,
          const Schedule(MonthDays({MonthDays.lastDay})),
          policy: const Policy(onMiss: OnMiss.fail, trackStreak: true),
        ).version;
        expect(v.policy.onMiss, OnMiss.fail);
        expect(v.policy.trackStreak, isTrue);
      },
    );

    test('U6 an edit stores the behaviour too', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final v = editVersion(
        c,
        n.item.copy(n.version),
        schedule: const Schedule(MonthDays({1})),
        policy: const Policy(),
      ).require;
      expect(v.policy.onMiss, OnMiss.overdue);
      expect(v.policy.trackStreak, isFalse);
    });
  });

  group('a unit change is a new track (V4)', () {
    Track glasses(num target, {String unit = 'glasses'}) => Track(
      id: 'main',
      measurement: Measurement(MeasureType.quantity, unit: unit, step: 1),
      target: Target(Comparator.atLeast, target),
      inputMethod: InputMethod.increment,
    );

    // Edits are saved a little after the item, as in real use, so the
    // newer version is never decided by a tie.
    final edit = ctx(at: DateTime.utc(2026, 11, 18, 12, 5));

    Item withVersions(NewItem n, List<ItemVersion> vs) => Item(
      id: n.item.id,
      structure: n.item.structure,
      name: n.item.name,
      timezone: n.item.timezone,
      createdBy: n.item.createdBy,
      createdAt: n.item.createdAt,
      versions: vs,
    );

    test('V4 earlier amounts are never re-read in the new unit', () {
      final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
      final n = make(c, dailySchedule(c), tracks: [glasses(8)]);
      final es = <Entry>[];
      for (var i = 0; i < 3; i++) {
        es.add(markDone(c, viewOf(n, c, entries: es), itemEntries: es).require);
      }
      // 8 glasses a day becomes 2 litres a day, from today.
      final v = editVersion(
        edit,
        withVersions(n, [n.version]),
        schedule: n.version.schedule,
        tracks: [glasses(2, unit: 'litres')],
      ).require;
      expect(v.effectiveFrom, d('2026-11-18'));
      expect(v.tracks.single.id, isNot('main'));
      final view = buildItemView(
        withVersions(n, [n.version, v]),
        entries: es,
        today: d('2026-11-18'),
      );
      // The 3 glasses stay glasses: today has 0 of 2 litres, not 3.
      expect(view.current!.result.progress, 0);
      expect(view.current!.result.state, PeriodState.open);
    });

    test('V4 changing only the target keeps the track and its entries', () {
      final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
      final n = make(c, dailySchedule(c), tracks: [glasses(8)]);
      final v = editVersion(
        edit,
        withVersions(n, [n.version]),
        schedule: n.version.schedule,
        tracks: [glasses(10)],
      ).require;
      expect(v.tracks.single.id, 'main');
    });

    test(
      'V4 a later edit keeps the renamed track, though the caller says main',
      () {
        final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
        final n = make(c, dailySchedule(c), tracks: [glasses(8)]);
        final litres = editVersion(
          edit,
          withVersions(n, [n.version]),
          schedule: n.version.schedule,
          tracks: [glasses(2, unit: 'litres')],
        ).require;
        final later = ctx(at: DateTime.utc(2026, 11, 19, 12));
        final more = editVersion(
          later,
          withVersions(n, [n.version, litres]),
          schedule: n.version.schedule,
          tracks: [glasses(3, unit: 'litres')],
        ).require;
        expect(more.tracks.single.id, litres.tracks.single.id);
      },
    );

    test('V4 a change of type is a new track too', () {
      final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
      final n = make(c, dailySchedule(c), tracks: [glasses(8)]);
      final v = editVersion(
        edit,
        withVersions(n, [n.version]),
        schedule: n.version.schedule,
        tracks: [countTrack(8)],
      ).require;
      expect(v.tracks.single.id, isNot('main'));
    });
  });

  group('editing (V1 to V3)', () {
    test(
      'V3a daily to N times a week on a Wednesday: daily runs to the week end',
      () {
        final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
        final n = make(c, dailySchedule(c));
        final v = editVersion(
          c,
          n.item.copy(n.version),
          schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [countTrack(3)],
        ).require;
        expect(v.effectiveFrom, d('2026-11-23'));
        // No day is left without an expectation.
        final os = occurrences(
          itemId: n.item.id,
          versions: [n.version, v],
          from: d('2026-11-18'),
          to: d('2026-11-29'),
        );
        expect(os.first.periodStart, d('2026-11-18'));
        expect(os.last.periodStart, d('2026-11-23'));
        expect(os.last.periodEnd, d('2026-11-29'));
        expect(os, hasLength(6));
      },
    );

    test('V3a daily to monthly quota mid-month starts next month', () {
      final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
      final n = make(c, dailySchedule(c));
      final v = editVersion(
        c,
        n.item.copy(n.version),
        schedule: const Schedule(PeriodQuota(QuotaPeriod.month)),
      ).require;
      expect(v.effectiveFrom, d('2026-12-01'));
    });

    test('V3 daily to a one-off still starts today', () {
      final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
      final n = make(c, dailySchedule(c));
      final v = editVersion(
        c,
        n.item.copy(n.version),
        schedule: Schedule(OneTime(d('2026-11-30'))),
      ).require;
      expect(v.effectiveFrom, d('2026-11-18'));
    });

    test('V3 a daily item takes an edit from today', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final v = editVersion(
        c,
        n.item.copy(n.version),
        schedule: const Schedule(Weekdays({1, 3})),
      ).require;
      expect(v.effectiveFrom, d('2026-11-16'));
      expect(v.itemId, n.item.id);
      expect(v.id, isNot(n.version.id));
    });

    test('V3 a weekly quota takes an edit from next week', () {
      final c = ctx();
      final n = make(
        c,
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [countTrack(3)],
      );
      final item = Item(
        id: n.item.id,
        name: 'x',
        timezone: 'UTC',
        createdBy: 'u',
        createdAt: now,
        versions: [n.version],
      );
      final v = editVersion(
        c,
        item,
        schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [countTrack(4)],
      ).require;
      expect(v.effectiveFrom, d('2026-11-23'));
      expect(v.tracks.single.target!.value, 4);
    });

    test('V3 the person may start the edit in the current period', () {
      final c = ctx();
      final n = make(
        c,
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [countTrack(3)],
      );
      final item = Item(
        id: n.item.id,
        name: 'x',
        timezone: 'UTC',
        createdBy: 'u',
        createdAt: now,
        versions: [n.version],
      );
      final v = editVersion(
        c,
        item,
        schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
        effectiveFrom: d('2026-11-16'),
      ).require;
      expect(v.effectiveFrom, d('2026-11-16'));
    });

    test('an edit keeps the old tracks and policy unless changed', () {
      final c = ctx();
      final n = make(
        c,
        dailySchedule(c),
        tracks: [countTrack(8)],
        policy: const Policy(graceDays: 2),
      );
      final item = Item(
        id: n.item.id,
        name: 'x',
        timezone: 'UTC',
        createdBy: 'u',
        createdAt: now,
        versions: [n.version],
      );
      final v = editVersion(
        c,
        item,
        schedule: const Schedule(Weekdays({1})),
      ).require;
      expect(v.tracks, n.version.tracks);
      expect(v.policy.graceDays, 2);
    });

    test('V1 an invalid edit is refused and nothing is appended', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final r = editVersion(
        c,
        n.item.copy(n.version),
        schedule: const Schedule(Weekdays({})),
      );
      expect(r.ok, isFalse);
    });

    test('V2 editing does not re-judge a closed period', () {
      final c = ctx();
      final n = make(c, Schedule(Every(1, EveryUnit.day, d('2026-11-01'))));
      final base = n.item.copy(n.version);
      final edit = editVersion(
        c,
        base,
        schedule: const Schedule(Weekdays({1})),
      ).require;
      final item = Item(
        id: base.id,
        name: 'x',
        timezone: 'UTC',
        createdBy: 'u',
        createdAt: now,
        versions: [n.version, edit],
      );
      final before = evaluateItem(
        item: base,
        entries: const [],
        today: d('2026-11-16'),
        from: d('2026-11-10'),
        to: d('2026-11-14'),
      );
      final after = evaluateItem(
        item: item,
        entries: const [],
        today: d('2026-11-16'),
        from: d('2026-11-10'),
        to: d('2026-11-14'),
      );
      expect(
        after.map((p) => p.result.state),
        before.map((p) => p.result.state),
      );
    });
  });

  group('context', () {
    test(
      'TX5 todayFor reads the clock it is given, never the system clock',
      () {
        expect(
          ctx(at: DateTime.utc(2030, 1, 1, 12)).todayFor('UTC'),
          d('2030-01-01'),
        );
      },
    );

    test('require throws naming the issues of a refused write', () {
      final c = ctx();
      final r = createItem(c, name: '', schedule: dailySchedule(c));
      expect(() => r.require, throwsStateError);
    });
  });
}

extension on Item {
  Item copy(ItemVersion v) => Item(
    id: id,
    structure: structure,
    name: name,
    timezone: timezone,
    mode: mode,
    createdBy: createdBy,
    createdAt: createdAt,
    versions: [v],
  );
}
