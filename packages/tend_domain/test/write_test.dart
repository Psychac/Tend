import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

/// 2026-11-16 (a Monday) at 09:00 UTC, the default clock of [ctx].
final now = DateTime.utc(2026, 11, 16, 9);

NewItem make(
  WriteContext c,
  Schedule schedule, {
  List<Track>? tracks,
  Policy policy = const Policy(),
}) => createItem(
  c,
  name: 'Thing',
  schedule: schedule,
  tracks: tracks,
  policy: policy,
).require;

/// [n]'s item with its versions (the first one unless given) and [events].
Item full(
  NewItem n, [
  List<ItemVersion>? versions,
  List<ItemEvent> events = const [],
]) => n.item.copyWith(versions: versions ?? [n.version], events: events);

ItemView viewOf(
  NewItem n,
  WriteContext c, {
  List<Entry> entries = const [],
  List<ItemEvent> events = const [],
}) => buildItemView(
  full(n, null, events),
  entries: entries,
  today: c.todayFor(n.item.timezone),
);

/// markDone on [n] after [es], the entries it already has.
WriteResult<Entry> mark(
  WriteContext c,
  NewItem n, {
  List<Entry> es = const [],
  num? amount,
  LocalDate? onDate,
  String? slot,
  String? key,
  String? performedBy,
  int? durationSeconds,
  num? cost,
  String? note,
}) => markDone(
  c,
  viewOf(n, c, entries: es),
  itemEntries: es,
  amount: amount,
  onDate: onDate,
  slot: slot,
  idempotencyKey: key,
  performedBy: performedBy,
  durationSeconds: durationSeconds,
  cost: cost,
  note: note,
);

WriteResult<Entry> undo(
  WriteContext c,
  NewItem n,
  String id, {
  List<Entry> es = const [],
}) => undoEntry(
  c,
  viewOf(n, c, entries: es),
  itemEntries: es,
  entryId: id,
);

WriteResult<List<Entry>> correct(
  WriteContext c,
  NewItem n,
  String id,
  num amount, {
  List<Entry> es = const [],
}) => correctEntry(
  c,
  viewOf(n, c, entries: es),
  itemEntries: es,
  entryId: id,
  amount: amount,
);

Schedule dailySchedule(WriteContext c) =>
    Schedule(Every(1, EveryUnit.day, c.todayFor('UTC')));

Track countTrack(
  num target, {
  num? step,
  InputMethod input = InputMethod.manual,
}) => count(target, step: step, input: input);

Preset preset(String id) => presets.firstWhere((p) => p.id == id);

Matcher amountOf(int done, int target) => isA<StatusAmount>()
    .having((s) => s.done, 'done', done)
    .having((s) => s.target, 'target', target);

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
      final r = createItem(
        ctx(),
        name: 'x',
        schedule: const Schedule(Weekdays({})),
      );
      expect(r.ok, isFalse);
    });

    test('T5 the zone defaults to the home zone, then the device zone', () {
      String zoneOf(WriteContext c, [String? timezone]) => createItem(
        c,
        name: 'x',
        schedule: const Schedule(AsNeeded()),
        timezone: timezone,
      ).require.item.timezone;
      expect(
        zoneOf(ctx(settings: UserSettings(homeTimezone: 'Asia/Kolkata'))),
        'Asia/Kolkata',
      );
      expect(zoneOf(ctx()), 'UTC');
      expect(zoneOf(ctx(), 'America/New_York'), 'America/New_York');
    });

    test('T5 a new item takes its first day in its own zone', () {
      final n = createItem(
        ctx(at: DateTime.utc(2026, 11, 16, 20)),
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
        final n = make(c, weekly, tracks: [countTrack(3)]);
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
          weekly,
          d('2026-11-18'),
          weeks: WeekGrid.fixed(DateTime.sunday),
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
      final vacuum = createFromPreset(ctx(), preset('vacuum')).require;
      final info = profileOf(vacuum.item, vacuum.version);
      expect(info.onMiss, OnMiss.overdue);
      expect(info.trackStreak, isFalse);
    });

    // What a preset makes: (test name, preset id, check of the new item).
    final presetCases = <(String, String, void Function(NewItem))>[
      (
        '11.2 "from when I last did it" presets are chores',
        'bedsheets',
        (n) {
          expect(profileOf(n.item, n.version).profile, Profile.chore);
          expect(
            n.version.schedule.rule,
            const AfterCompletion(2, EveryUnit.week),
          );
        },
      ),
      (
        '11.2 drink water is a count of 8 glasses by increment',
        'water',
        (n) {
          final t = n.version.tracks.single;
          expect(t.target!.value, 8);
          expect(t.measurement.unit, 'glasses');
          expect(t.inputMethod, InputMethod.increment);
        },
      ),
    ];
    for (final (name, id, check) in presetCases) {
      test(name, () => check(createFromPreset(ctx(), preset(id)).require));
    }

    test('G2 the gym preset counts days, not taps', () {
      final c = ctx();
      final g = createFromPreset(c, preset('gym')).require;
      final a = mark(c, g).require;
      final b = mark(c, g, es: [a]).require;
      final v2 = viewOf(g, c, entries: [a, b]);
      expect(v2.current!.result.progress, 1);
      expect(statusOf(v2), const StatusQuota(1, 3, QuotaPeriod.week));
    });

    test('11.2 the trash preset is Monday and Thursday, in ISO numbers', () {
      final t = createFromPreset(ctx(), preset('trash')).require;
      expect(t.version.schedule.rule, const Weekdays({1, 4}));
    });
  });

  group('marking done (UX 3.1, 5.2, FP2)', () {
    test('a check item records complete', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final e = mark(c, n).require;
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
      final e = mark(c, n).require;
      expect(e.op, EntryOp.add);
      expect(e.amount, 1);
      expect(e.source, EntrySource.increment);
    });

    test('I2 increment with no step adds 1', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      expect(mark(c, n).require.amount, 1);
    });

    test('I2 a typed amount adds that amount, recorded as manual', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final e = mark(c, n, amount: 3).require;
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
      final all = mark(c, n).require;
      expect(all.op, EntryOp.complete);
      expect(all.amount, isNull);
      expect(mark(c, n, amount: 3).require.op, EntryOp.add);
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
        final typed = make(c, dailySchedule(c), tracks: [countTrack(2)]);
        final taps = <Entry>[];
        for (var i = 0; i < 2; i++) {
          taps.add(mark(c, tapped, es: taps).require);
        }
        final one = mark(c, typed, amount: 2).require;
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
        es.add(mark(c, n, es: es).require);
      }
      expect(statusOf(viewOf(n, c, entries: es)), amountOf(5, 8));
    });

    test('completing a check item removes it from what is due', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final e = mark(c, n).require;
      expect(viewOf(n, c, entries: [e]).isDue, isFalse);
    });

    test('T1 the tracking date uses the item zone and the day start', () {
      final c = ctx(
        at: DateTime.utc(2026, 11, 17, 2, 0),
        settings: UserSettings(dayStartHour: 4),
      );
      final e = mark(c, make(c, daily())).require;
      expect(e.occurredOn, d('2026-11-16'));
    });

    test(
      'E7 a time of day is recorded for a live tap but not for a backfill',
      () {
        final c = ctx();
        final n = make(c, dailySchedule(c));
        final live = mark(c, n).require;
        final back = mark(c, n, onDate: d('2026-11-15')).require;
        expect(live.occurredAt, isNotNull);
        expect(back.occurredAt, isNull);
      },
    );

    test('E7 a future date is refused', () {
      final c = ctx();
      final r = mark(c, make(c, dailySchedule(c)), onDate: d('2026-11-20'));
      expect(r.ok, isFalse);
      expect(r.issues.map((i) => i.rule), contains('E7'));
    });

    test('FP2 completing an overdue task names its period, so it counts', () {
      final c = ctx();
      final n = createItem(
        ctx(at: DateTime.utc(2026, 11, 1, 9)),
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
      final next = occurrences(
        itemId: n.item.id,
        versions: [n.version],
        from: d('2026-12-01'),
        to: d('2026-12-31'),
      ).first;
      final e = markDone(
        c,
        viewOf(n, c),
        itemEntries: const [],
        occurrence: next,
      ).require;
      expect(e.forPeriod, d('2026-12-01'));
    });

    test('6.5 an entry for a moved occurrence still counts for it', () {
      final c = ctx();
      final n = make(c, const Schedule(Weekdays({1, 3})));
      final move = overrideOf(
        '2026-11-18',
        to: '2026-11-19',
        itemId: n.item.id,
      );
      final entry = en(
        EntryOp.complete,
        itemId: n.item.id,
        on: '2026-11-19',
        forPeriod: '2026-11-18',
      );
      final out = evaluateItem(
        item: full(n),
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
      // Tuesdays; today is Monday.
      final r = mark(c, make(c, const Schedule(Weekdays({2}))));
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
      expect(mark(c, n).require.visibility, EntryVisibility.shared);
    });

    test('PV1 a rating stays private even on a shared item', () {
      final c = ctx();
      final n = createItem(
        c,
        name: 'mood',
        schedule: dailySchedule(c),
        mode: ItemMode.shared,
        tracks: [count(3, type: MeasureType.rating, input: InputMethod.manual)],
      ).require;
      final e = mark(c, n, amount: 4).require;
      expect(e.op, EntryOp.set);
      expect(e.visibility, EntryVisibility.private);
    });

    test('S9 the row slot is written on the entry', () {
      final c = ctx();
      final n = make(
        c,
        daily('2026-11-01', const ['morning', 'evening']),
        tracks: [countTrack(2)],
      );
      expect(mark(c, n, slot: 'evening').require.slot, 'evening');
    });
  });

  group('items with no schedule (HB3)', () {
    test('markDone logs an as-needed item as happening today', () {
      final c = ctx();
      final n = make(c, const Schedule(AsNeeded()));
      expect(viewOf(n, c).isDue, isFalse);
      final e = mark(c, n).require;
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
      final e = mark(c, n).require;
      expect(e.op, EntryOp.add);
      expect(e.amount, 1);
    });

    test('logging again the same day is allowed and each tap is an entry', () {
      final c = ctx();
      final n = make(c, const Schedule(AsNeeded()));
      final a = mark(c, n).require;
      final b = mark(c, n, es: [a]).require;
      expect(a.id, isNot(b.id));
    });
  });

  group('period length (P1, U3)', () {
    test('approxPeriodDays', () {
      for (final (rule, days) in <(ScheduleRule, int)>[
        (Every(1, EveryUnit.day, d('2026-11-01')), 1),
        (Every(2, EveryUnit.week, d('2026-11-01')), 14),
        (Every(1, EveryUnit.month, d('2026-11-01')), 30),
        (const AfterCompletion(3, EveryUnit.day), 3),
        (const PeriodQuota(QuotaPeriod.week), 7),
        (const PeriodQuota(QuotaPeriod.month), 30),
        (const Weekdays({1}), 1),
        (const AsNeeded(), 1),
      ]) {
        expect(approxPeriodDays(rule), days, reason: '$rule');
      }
    });
  });

  group('idempotency (E8, TX32)', () {
    test('a retry with the same key is refused as a duplicate', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final first = mark(c, n, key: 'tap-1').require;
      final again = mark(c, n, es: [first], key: 'tap-1');
      expect(again.ok, isFalse);
      expect(again.issues.single.rule, 'E8');
    });

    test('two taps without a key are two entries', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = mark(c, n).require;
      final b = mark(c, n, es: [a]).require;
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
    test('QS78 only done logs an item with nothing due; the others refuse', () {
      final c = ctx();
      final n = make(c, const Schedule(AsNeeded()));
      final v = viewOf(n, c);
      expect(markDone(c, v, itemEntries: const []).ok, isTrue);
      for (final r in [
        skipOccurrence(c, v, itemEntries: const []),
        failOccurrence(c, v, itemEntries: const []),
        snoozeOccurrence(c, v, itemEntries: const [], minutes: 10),
        setProgress(c, v, itemEntries: const [], amount: 1),
      ]) {
        expect(r.ok, isFalse);
        expect(r.issues.single.rule, 'DV1');
      }
    });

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
      final a = mark(c, n, amount: 5).require;
      final s = setProgress(
        c,
        viewOf(n, c, entries: [a]),
        itemEntries: [a],
        amount: 2,
      ).require;
      expect(s.op, EntryOp.set);
      expect(statusOf(viewOf(n, c, entries: [a, s])), amountOf(2, 8));
    });

    test('CH3 markDone records who, how long and what it cost', () {
      final c = ctx();
      final e = mark(
        c,
        make(c, dailySchedule(c)),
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
        final r = mark(c, n, durationSeconds: secs, cost: cost);
        expect(r.ok, isFalse);
        expect(r.issues.map((i) => i.rule), contains('CH3'));
      }
    });

    test('CH3 a correction keeps the record details', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = mark(
        c,
        n,
        amount: 5,
        performedBy: 'me',
        durationSeconds: 60,
        cost: 3.5,
      ).require;
      final fixed = correct(c, n, a.id, 3, es: [a]).require[1];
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
      final done = mark(c, n).require;
      final u = undo(c, n, done.id, es: [done]).require;
      expect(u.op, EntryOp.void_);
      expect(u.voids, done.id);
      expect(viewOf(n, c, entries: [done, u]).isDue, isTrue);
    });

    test('E5 undoing something that does not exist is refused', () {
      final c = ctx();
      expect(undo(c, make(c, dailySchedule(c)), 'nope').ok, isFalse);
    });

    test('E6 a correction is a void plus a superseding entry', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = mark(c, n, amount: 5).require;
      final pair = correct(c, n, a.id, 3, es: [a]).require;
      expect(pair.length, 2);
      expect(pair[0].op, EntryOp.void_);
      expect(pair[0].voids, a.id);
      expect(pair[1].supersedes, a.id);
      expect(pair[1].amount, 3);
      expect(pair[1].occurredOn, a.occurredOn);
      expect(statusOf(viewOf(n, c, entries: [a, ...pair])), amountOf(3, 8));
    });

    test('E6 correcting a missing entry is refused', () {
      final c = ctx();
      expect(correct(c, make(c, dailySchedule(c)), 'x', 1).ok, isFalse);
    });

    test('E5 a second undo of the same entry is refused (a double tap)', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final done = mark(c, n).require;
      final u = undo(c, n, done.id, es: [done]).require;
      final again = undo(c, n, done.id, es: [done, u]);
      expect(again.ok, isFalse);
      expect(again.issues.single.rule, 'E5');
    });

    test('E5 E6 correcting an undone entry is refused, not brought back', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = mark(c, n, amount: 3).require;
      final u = undo(c, n, a.id, es: [a]).require;
      final r = correct(c, n, a.id, 5, es: [a, u]);
      expect(r.ok, isFalse);
      expect(r.issues.single.rule, 'E6');
    });

    test('E11 writes never alter an existing entry', () {
      final c = ctx();
      final n = make(c, dailySchedule(c), tracks: [countTrack(8)]);
      final a = mark(c, n, amount: 5).require;
      final before = Map<String, Object?>.from(a.toRow());
      correct(c, n, a.id, 3, es: [a]);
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

    test('L4 a dated pause resumed early ends then', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final p = pauseItem(c, item: n.item, until: d('2026-12-10'));
      expect(resumePause(p, d('2026-12-01')).to, d('2026-12-01'));
    });

    test('QS68 resuming one item out of a pause for every item keeps the '
        'others paused', () {
      final c = ctx();
      final a = make(c, dailySchedule(c)).item;
      final b = make(c, dailySchedule(c)).item;
      final all = pauseItem(c, from: d('2026-11-10'), until: d('2026-11-30'));
      final today = d('2026-11-16');
      expect(pausesCovering([all], a.id, today), [all]);

      final r = resumeItems(
        c,
        [all],
        items: [a],
        othersPaused: [a, b],
        today: today,
      );
      expect(r.ends, {a.id: d('2026-11-30')});
      expect(pausesCovering(r.pauses, a.id, today), isEmpty);
      final kept = pausesCovering(r.pauses, b.id, today).single;
      expect(kept.itemId, b.id);
      expect(kept.from, today);
      expect(kept.to, d('2026-11-30'));
      // The days before today stay paused for both.
      expect(pausesCovering(r.pauses, a.id, d('2026-11-15')), isNotEmpty);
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
        final v = make(
          ctx(),
          const Schedule(MonthDays({MonthDays.lastDay})),
          policy: const Policy(onMiss: OnMiss.fail, trackStreak: true),
        ).version;
        expect(v.policy.onMiss, OnMiss.fail);
        expect(v.policy.trackStreak, isTrue);
      },
    );

    test('QS54 an edit sets, keeps and clears warn-before', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final item = full(n);
      final schedule = item.versions.single.schedule;
      final warned = editVersion(
        c,
        item,
        schedule: schedule,
        extra: n.version.extraWithWarnBefore(5),
      ).require;
      expect(warned.warnBefore, 5);
      final withWarn = full(n, [n.version, warned]);
      // Null keeps it.
      expect(
        editVersion(c, withWarn, schedule: schedule).require.warnBefore,
        5,
      );
      // Empty clears it.
      final cleared = editVersion(
        c,
        withWarn,
        schedule: schedule,
        extra: warned.extraWithWarnBefore(null),
      ).require;
      expect(cleared.extra, isNull);
      expect(
        definitionChanged(
          warned,
          Structure.simple,
          schedule: schedule,
          extra: warned.extraWithWarnBefore(null),
          today: d('2026-11-17'),
        ),
        isTrue,
      );
      expect(
        definitionChanged(
          warned,
          Structure.simple,
          schedule: schedule,
          extra: warned.extraWithWarnBefore(5),
          today: d('2026-11-17'),
        ),
        isFalse,
      );
    });

    test('U6 an edit stores the behaviour too', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final v = editVersion(
        c,
        full(n),
        schedule: const Schedule(MonthDays({1})),
        policy: const Policy(),
      ).require;
      expect(v.policy.onMiss, OnMiss.overdue);
      expect(v.policy.trackStreak, isFalse);
    });

    test('QS37 U2 U5 a new schedule with no policy given is judged afresh, '
        'the rest of the policy kept', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final habit = full(n);
      expect(habit.versions.single.policy.trackStreak, isTrue);
      final withGrace = editVersion(
        c,
        habit,
        schedule: habit.versions.single.schedule,
        policy: habit.versions.single.policy.copyWith(graceDays: () => 2),
      ).require;
      final item = full(n, [n.version, withGrace]);

      final monthly = editVersion(
        c,
        item,
        schedule: const Schedule(MonthDays({1})),
      ).require;
      expect(monthly.policy.onMiss, OnMiss.overdue); // a chore now
      expect(monthly.policy.trackStreak, isFalse);
      expect(monthly.policy.graceDays, 2);

      // The same schedule: the stored behaviour is kept as it was.
      final same = editVersion(c, item, schedule: withGrace.schedule).require;
      expect(same.policy.trackStreak, isTrue);
    });
  });

  group('a unit change is a new track (V4)', () {
    Track glasses(num target, {String unit = 'glasses'}) =>
        count(target, type: MeasureType.quantity, unit: unit, step: 1);

    // Edits are saved a little after the item, as in real use, so the
    // newer version is never decided by a tie.
    final edit = ctx(at: DateTime.utc(2026, 11, 18, 12, 5));

    /// An item of 8 glasses a day, made at noon on 18 Nov.
    (WriteContext, NewItem) glassesItem() {
      final c = ctx(at: DateTime.utc(2026, 11, 18, 12));
      return (c, make(c, dailySchedule(c), tracks: [glasses(8)]));
    }

    ItemVersion editTracks(
      WriteContext at,
      NewItem n,
      List<ItemVersion> vs,
      Track track,
    ) => editVersion(
      at,
      full(n, vs),
      schedule: n.version.schedule,
      tracks: [track],
    ).require;

    test('V4 earlier amounts are never re-read in the new unit', () {
      final (c, n) = glassesItem();
      final es = <Entry>[];
      for (var i = 0; i < 3; i++) {
        es.add(mark(c, n, es: es).require);
      }
      // 8 glasses a day becomes 2 litres a day, from today.
      final v = editTracks(edit, n, [n.version], glasses(2, unit: 'litres'));
      expect(v.effectiveFrom, d('2026-11-18'));
      expect(v.tracks.single.id, isNot('main'));
      final view = buildItemView(
        full(n, [n.version, v]),
        entries: es,
        today: d('2026-11-18'),
      );
      // The 3 glasses stay glasses: today has 0 of 2 litres, not 3.
      expect(view.current!.result.progress, 0);
      expect(view.current!.result.state, PeriodState.open);
    });

    test('V4 changing only the target keeps the track and its entries', () {
      final (_, n) = glassesItem();
      expect(
        editTracks(edit, n, [n.version], glasses(10)).tracks.single.id,
        'main',
      );
    });

    test(
      'V4 a later edit keeps the renamed track, though the caller says main',
      () {
        final (_, n) = glassesItem();
        final litres = editTracks(edit, n, [
          n.version,
        ], glasses(2, unit: 'litres'));
        final more = editTracks(ctx(at: DateTime.utc(2026, 11, 19, 12)), n, [
          n.version,
          litres,
        ], glasses(3, unit: 'litres'));
        expect(more.tracks.single.id, litres.tracks.single.id);
      },
    );

    test('V4 a change of type is a new track too', () {
      final (_, n) = glassesItem();
      expect(
        editTracks(edit, n, [n.version], countTrack(8)).tracks.single.id,
        isNot('main'),
      );
    });
  });

  group('editing (V1 to V3)', () {
    final wednesday = DateTime.utc(2026, 11, 18, 12);

    test(
      'V3a daily to N times a week on a Wednesday: daily runs to the week end',
      () {
        final c = ctx(at: wednesday);
        final n = make(c, dailySchedule(c));
        final v = editVersion(
          c,
          full(n),
          schedule: weekly,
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

    // When an edit starts: (test name, clock, the item's schedule and
    // tracks, the new schedule and tracks, the expected first day).
    final startCases =
        <
          (
            String,
            DateTime?,
            Schedule?,
            List<Track>?,
            Schedule,
            List<Track>?,
            String,
          )
        >[
          (
            'V3a daily to monthly quota mid-month starts next month',
            wednesday,
            null,
            null,
            const Schedule(PeriodQuota(QuotaPeriod.month)),
            null,
            '2026-12-01',
          ),
          (
            'V3 daily to a one-off still starts today',
            wednesday,
            null,
            null,
            Schedule(OneTime(d('2026-11-30'))),
            null,
            '2026-11-18',
          ),
          (
            'V3 a weekly quota takes an edit from next week',
            null,
            weekly,
            [countTrack(3)],
            weekly,
            [countTrack(4)],
            '2026-11-23',
          ),
        ];
    for (final (name, at, from, tracks, to, newTracks, start) in startCases) {
      test(name, () {
        final c = ctx(at: at);
        final n = make(c, from ?? dailySchedule(c), tracks: tracks);
        final v = editVersion(
          c,
          full(n),
          schedule: to,
          tracks: newTracks,
        ).require;
        expect(v.effectiveFrom, d(start));
        if (newTracks != null) {
          expect(v.tracks.single.target!.value, newTracks.single.target!.value);
        }
      });
    }

    test('V3 a daily item takes an edit from today', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final v = editVersion(
        c,
        full(n),
        schedule: const Schedule(Weekdays({1, 3})),
      ).require;
      expect(v.effectiveFrom, d('2026-11-16'));
      expect(v.itemId, n.item.id);
      expect(v.id, isNot(n.version.id));
    });

    test('V3 the person may start the edit in the current period', () {
      final c = ctx();
      final n = make(c, weekly, tracks: [countTrack(3)]);
      final v = editVersion(
        c,
        full(n),
        schedule: weekly,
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
      final v = editVersion(
        c,
        full(n),
        schedule: const Schedule(Weekdays({1})),
      ).require;
      expect(v.tracks, n.version.tracks);
      expect(v.policy.graceDays, 2);
    });

    test('V1 an invalid edit is refused and nothing is appended', () {
      final c = ctx();
      final n = make(c, dailySchedule(c));
      final r = editVersion(c, full(n), schedule: const Schedule(Weekdays({})));
      expect(r.ok, isFalse);
    });

    test('V2 editing does not re-judge a closed period', () {
      final c = ctx();
      final n = make(c, daily());
      final edit = editVersion(
        c,
        full(n),
        schedule: const Schedule(Weekdays({1})),
      ).require;
      List<PeriodState> states(Item item) => [
        for (final p in evaluateItem(
          item: item,
          entries: const [],
          today: d('2026-11-16'),
          from: d('2026-11-10'),
          to: d('2026-11-14'),
        ))
          p.result.state,
      ];
      expect(states(full(n, [n.version, edit])), states(full(n)));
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
