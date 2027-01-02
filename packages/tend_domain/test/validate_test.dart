import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

final now = DateTime.utc(2026, 11, 19, 8, 0);
final today = d('2026-11-19');

final version = ItemVersion(
  id: 'v1',
  itemId: 'i1',
  effectiveFrom: today,
  tracks: const [
    Track(
      id: 'main',
      measurement: Measurement(MeasureType.duration),
      target: Target(Comparator.atLeast, 1800),
      minimumTarget: Target(Comparator.atLeast, 300),
    ),
    Track(id: 'mood', measurement: Measurement(MeasureType.rating)),
    Track(
      id: 'wide',
      measurement: Measurement(MeasureType.rating, scaleMin: 1, scaleMax: 10),
    ),
  ],
  schedule: const Schedule(AsNeeded()),
  createdAt: now,
  createdBy: 'u1',
);

/// An add of 1 today, recorded at [now], unless told otherwise.
Entry entry({
  EntryOp op = EntryOp.add,
  num? amount = 1,
  String? trackId,
  String on = '2026-11-19',
  DateTime? occurredAt,
  DateTime? recordedAt,
  String? key,
  String? voids,
  String? id,
  EntryLevel? level,
}) => en(
  op,
  amount: amount,
  trackId: trackId,
  on: on,
  at: occurredAt,
  recordedAt: recordedAt ?? now,
  key: key,
  voids: voids,
  id: id,
  level: level,
);

/// A rating of [amount] on [trackId].
Entry rate(num amount, {String trackId = 'mood', EntryLevel? level}) =>
    entry(op: EntryOp.set, trackId: trackId, amount: amount, level: level);

List<ValidationIssue> check(
  Entry e, {
  EntryLog? log,
  bool archived = false,
  UserSettings? settings,
  ItemVersion? v,
}) => validateEntry(
  e,
  version: v ?? version,
  log: log ?? EntryLog(const []),
  now: now,
  today: today,
  settings: settings ?? UserSettings(),
  archived: archived,
);

/// One test per case: the rules [check] reports, empty for a pass.
void cases(List<(String, List<ValidationIssue> Function(), Set<String>)> cs) {
  for (final (name, run, want) in cs) {
    test(name, () => expect(rules(run()), want));
  }
}

void main() {
  test('CU1 a cue is kept with the schedule, and is 1 to 60 letters', () {
    Schedule s(String? cue) => Schedule(
      const AfterCompletion(3, EveryUnit.day),
      slots: const ['morning'],
      cue: cue,
    );
    List<ValidationIssue> issues(String? cue) => validateVersion(
      draftVersion(
        itemId: 'i',
        from: LocalDate(2026, 12, 10),
        schedule: s(cue),
        tracks: [Track.check()],
      ),
    );
    expect(issues('after breakfast'), isEmpty);
    expect(issues(null), isEmpty);
    expect(issues(' ').single.rule, 'CU1');
    expect(issues('a' * 61).single.rule, 'CU1');
    expect(Schedule.fromJson(s('after tea').toJson()).cue, 'after tea');
    expect(s(null).toJson().containsKey('cue'), isFalse);
  });

  group('tracking date (T1 to T5)', () {
    test('T1 the date is the local date in the item zone', () {
      final late = DateTime.utc(2026, 11, 19, 20, 0); // 01:30 next day in IST
      expect(
        occurredOnFor(late, 'Asia/Kolkata', zones, UserSettings()),
        d('2026-11-20'),
      );
      expect(
        occurredOnFor(late, 'America/New_York', zones, UserSettings()),
        d('2026-11-19'),
      );
    });

    test('T1 Q5 dayStartHour 4 keeps 02:00 on the previous tracking day', () {
      final s = UserSettings(dayStartHour: 4);
      final night = DateTime.utc(2026, 11, 20, 2, 0);
      expect(occurredOnFor(night, 'UTC', zones, s), d('2026-11-19'));
      final morning = DateTime.utc(2026, 11, 20, 4, 0);
      expect(occurredOnFor(morning, 'UTC', zones, s), d('2026-11-20'));
    });

    test('T1 the day rolls over exactly at the day start', () {
      final s = UserSettings(dayStartHour: 4);
      expect(
        occurredOnFor(
          DateTime.utc(2026, 11, 20, 3, 59, 59, 999),
          'UTC',
          zones,
          s,
        ),
        d('2026-11-19'),
      );
    });

    test('T1 dayStartHour combines with the zone offset', () {
      final s = UserSettings(dayStartHour: 4);
      // 22:00 UTC is 03:30 IST on the 20th: before the 4am start, so the 19th.
      expect(
        occurredOnFor(DateTime.utc(2026, 11, 19, 22), 'Asia/Kolkata', zones, s),
        d('2026-11-19'),
      );
    });

    test('T1 midnight rollover across a month and a year end', () {
      expect(
        occurredOnFor(
          DateTime.utc(2026, 12, 31, 20),
          'Asia/Kolkata',
          zones,
          UserSettings(),
        ),
        d('2027-01-01'),
      );
    });

    test('T1 a local DateTime input is treated as the same instant', () {
      final local = DateTime.fromMillisecondsSinceEpoch(
        DateTime.utc(2026, 11, 19, 20).millisecondsSinceEpoch,
      );
      expect(
        occurredOnFor(local, 'Asia/Kolkata', zones, UserSettings()),
        d('2026-11-20'),
      );
    });
  });

  group('amounts (E4)', () {
    cases([
      ('E4 zero is allowed', () => check(entry(amount: 0)), {}),
      (
        'E4 a rating is bounded by its scale, not by the amount limits',
        () => check(rate(5)),
        {},
      ),
      (
        'E4 a negative amount is rejected',
        () => check(entry(amount: -1)),
        {'E4'},
      ),
      ('E4 NaN is rejected', () => check(entry(amount: double.nan)), {'E4'}),
    ]);

    test('E4 one duration entry holds at most 24 hours by default', () {
      expect(check(entry(amount: 86400)), isEmpty);
      expect(rules(check(entry(amount: 86401))), {'E4'});
      // A set is bounded too.
      expect(rules(check(entry(op: EntryOp.set, amount: 90000))), {'E4'});
    });

    test('E4 the upper bounds are settings (X8)', () {
      final wide = UserSettings(maxDurationSeconds: 2 * 86400);
      expect(check(entry(amount: 90000), settings: wide), isEmpty);
      expect(() => UserSettings(maxCountAmount: 0), throwsArgumentError);
      final back = UserSettings.fromKeyValues(
        UserSettings(maxQuantityAmount: 50).toKeyValues(),
      );
      expect(back.maxQuantityAmount, 50);
      expect(UserSettings.fromKeyValues(const {}).maxCountAmount, 10000);
    });

    test('E4 add, set and reading need an amount', () {
      for (final op in [EntryOp.add, EntryOp.set, EntryOp.reading]) {
        expect(rules(check(entry(op: op, amount: null))), {
          'E4',
        }, reason: op.name);
      }
    });

    test('E4 complete, skip and fail need no amount', () {
      for (final op in [EntryOp.complete, EntryOp.skip, EntryOp.fail]) {
        expect(check(entry(op: op, amount: null)), isEmpty, reason: op.name);
      }
    });
  });

  group('future entries (E7, TX37)', () {
    DateTime after(int minutes) => now.add(Duration(minutes: minutes));
    cases([
      (
        'E7 a past date is accepted (retrospective logging)',
        () => check(entry(on: '2026-10-01')),
        {},
      ),
      (
        'E7 a future date is rejected',
        () => check(entry(on: '2026-11-20')),
        {'E7'},
      ),
      (
        'E7 a time within the tolerance of the clock is accepted',
        () => check(entry(occurredAt: after(4))),
        {},
      ),
      (
        'E7 a time beyond the tolerance is rejected',
        () => check(entry(occurredAt: after(6))),
        {'E7'},
      ),
      (
        'E7 the tolerance is a setting',
        () => check(
          entry(occurredAt: after(8)),
          settings: UserSettings(futureTolerance: const Duration(minutes: 10)),
        ),
        {},
      ),
      (
        'E7 a date just past midnight is accepted when within tolerance',
        () => check(entry(on: '2026-11-20', occurredAt: after(3))),
        {},
      ),
      (
        'TX37 recordedAt ahead of the clock beyond tolerance is rejected',
        () => check(entry(recordedAt: after(60))),
        {'TX37'},
      ),
    ]);
  });

  group('voids (E5)', () {
    final target = entry();
    final log = EntryLog([target]);
    Entry undo(String? of) => entry(op: EntryOp.void_, amount: null, voids: of);

    cases([
      (
        'E5 a void of an existing entry passes',
        () => check(undo(target.id), log: log),
        {},
      ),
      ('E5 a void must name an entry', () => check(undo(null)), {'E5'}),
      (
        'E5 a void of a missing entry is rejected',
        () => check(undo('zz'), log: log),
        {'E5'},
      ),
      (
        'E5 a void cannot be voided',
        () => check(
          undo('v1'),
          log: EntryLog([
            target,
            entry(op: EntryOp.void_, amount: null, id: 'v1', voids: target.id),
          ]),
        ),
        {'E5'},
      ),
      (
        'E5 only a void entry may carry voids',
        () => check(entry(voids: target.id), log: log),
        {'E5'},
      ),
    ]);
  });

  group('idempotency (E8)', () {
    cases([
      (
        'E8 a repeated key is rejected',
        () => check(
          entry(key: 'same'),
          log: EntryLog([entry(key: 'same')]),
        ),
        {'E8'},
      ),
      (
        'E8 a new key passes',
        () => check(
          entry(key: 'two'),
          log: EntryLog([entry(key: 'one')]),
        ),
        {},
      ),
    ]);
  });

  group('lifecycle (L1)', () {
    cases([
      (
        'L1 an archived item accepts no new entries',
        () => check(entry(), archived: true),
        {'L1'},
      ),
    ]);
  });

  group('tracks (5.3, RT1)', () {
    cases([
      (
        '5.3 an unknown track is rejected',
        () => check(entry(trackId: 'nope')),
        {'5.3'},
      ),
      ('5.3 a known track passes', () => check(entry(trackId: 'main')), {}),
      ('RT1 a rating must be a whole number', () => check(rate(2.5)), {'RT1'}),
      (
        'RT1 a rating is recorded with set, not add',
        () => check(entry(trackId: 'mood', amount: 3)),
        {'RT1'},
      ),
    ]);

    test('RT1 a rating out of range is rejected', () {
      for (final a in [0, 6]) {
        expect(rules(check(rate(a))), {'RT1'}, reason: '$a');
      }
    });

    test('RT1 a custom scale sets the range', () {
      expect(check(rate(9, trackId: 'wide')), isEmpty);
      expect(rules(check(rate(11, trackId: 'wide'))), {'RT1'});
    });
  });

  group('minimum level (MV6)', () {
    cases([
      (
        'MV6 a minimum entry on an at-least track with a minimum passes',
        () => check(entry(trackId: 'main', level: EntryLevel.minimum)),
        {},
      ),
      (
        'MV6 a rating track cannot have a minimum',
        () => check(rate(3, level: EntryLevel.minimum)),
        {'MV6'},
      ),
      (
        'MV6 a track without a minimum target is rejected',
        () => check(
          entry(op: EntryOp.complete, amount: null, level: EntryLevel.minimum),
          v: ver(const Schedule(AsNeeded()), from: '2026-11-19'),
        ),
        {'MV6'},
      ),
      (
        'MV6 a full-level entry is always fine',
        () => check(entry(level: EntryLevel.full)),
        {},
      ),
    ]);
  });

  test('every issue carries a rule id and a message', () {
    final issues = check(entry(amount: -1, on: '2026-11-25'));
    expect(issues, isNotEmpty);
    for (final i in issues) {
      expect(i.rule, isNotEmpty);
      expect(i.message, isNotEmpty);
      expect(i.toString(), startsWith('[${i.rule}]'));
    }
  });
}
