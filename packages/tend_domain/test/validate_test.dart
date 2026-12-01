import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

final now = DateTime.utc(2026, 11, 19, 8, 0);
LocalDate d(String iso) => LocalDate.parse(iso);
final today = d('2026-11-19');

/// A fixed-offset resolver. Real zones come from the app (TX35).
class FakeZones implements ZoneResolver {
  FakeZones(this.offsets);
  final Map<String, Duration> offsets;

  @override
  Duration offsetAt(String zone, DateTime instant) =>
      offsets[zone] ?? Duration.zero;
}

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

int _n = 0;

Entry entry({
  EntryOp op = EntryOp.add,
  num? amount = 1,
  String? trackId,
  String on = '2026-11-19',
  DateTime? occurredAt,
  DateTime? recordedAt,
  String? key,
  String? voids,
  EntryLevel? level,
}) {
  final n = ++_n;
  return Entry(
    id: 'e$n',
    userId: 'u1',
    deviceId: 'd1',
    itemId: 'i1',
    trackId: trackId,
    op: op,
    amount: amount,
    occurredOn: d(on),
    occurredAt: occurredAt,
    recordedAt: recordedAt ?? now,
    tz: 'UTC',
    idempotencyKey: key ?? 'k$n',
    voids: voids,
    level: level,
  );
}

List<ValidationIssue> check(
  Entry e, {
  EntryLog? log,
  bool archived = false,
  UserSettings? settings,
}) => validateEntry(
  e,
  version: version,
  log: log ?? EntryLog(const []),
  now: now,
  today: today,
  settings: settings ?? UserSettings(),
  archived: archived,
);

Set<String> rules(List<ValidationIssue> i) => i.map((x) => x.rule).toSet();

void main() {
  group('tracking date (T1 to T5)', () {
    final zones = FakeZones({
      'Asia/Kolkata': const Duration(hours: 5, minutes: 30),
      'America/New_York': const Duration(hours: -5),
    });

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

    test('T2 a stored date is not re-bucketed when settings change', () {
      final at = DateTime.utc(2026, 11, 20, 2, 0);
      final stored = occurredOnFor(at, 'UTC', zones, UserSettings());
      occurredOnFor(at, 'UTC', zones, UserSettings(dayStartHour: 4));
      expect(stored, d('2026-11-20'));
    });
  });

  group('amounts (E4)', () {
    test('E4 a valid add passes', () {
      expect(check(entry(amount: 2)), isEmpty);
    });

    test('E4 zero is allowed', () {
      expect(check(entry(amount: 0)), isEmpty);
    });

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

    test('E4 a rating is bounded by its scale, not by the amount limits', () {
      expect(
        check(entry(op: EntryOp.set, amount: 5, trackId: 'mood')),
        isEmpty,
      );
    });

    test('E4 a negative amount is rejected', () {
      expect(rules(check(entry(amount: -1))), {'E4'});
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

    test('E4 NaN is rejected', () {
      expect(rules(check(entry(amount: double.nan))), {'E4'});
    });
  });

  group('future entries (E7, TX37)', () {
    test('E7 a past date is accepted (retrospective logging)', () {
      expect(check(entry(on: '2026-10-01')), isEmpty);
    });

    test('E7 a future date is rejected', () {
      expect(rules(check(entry(on: '2026-11-20'))), {'E7'});
    });

    test('E7 a time within the tolerance of the clock is accepted', () {
      final at = now.add(const Duration(minutes: 4));
      expect(check(entry(occurredAt: at)), isEmpty);
    });

    test('E7 a time beyond the tolerance is rejected', () {
      final at = now.add(const Duration(minutes: 6));
      expect(rules(check(entry(occurredAt: at))), {'E7'});
    });

    test('E7 the tolerance is a setting', () {
      final at = now.add(const Duration(minutes: 8));
      final s = UserSettings(futureTolerance: const Duration(minutes: 10));
      expect(check(entry(occurredAt: at), settings: s), isEmpty);
    });

    test('E7 a date just past midnight is accepted when within tolerance', () {
      final at = now.add(const Duration(minutes: 3));
      expect(check(entry(on: '2026-11-20', occurredAt: at)), isEmpty);
    });

    test('TX37 recordedAt ahead of the clock beyond tolerance is rejected', () {
      final e = entry(recordedAt: now.add(const Duration(hours: 1)));
      expect(rules(check(e)), {'TX37'});
    });
  });

  group('voids (E5)', () {
    final target = entry();
    final log = EntryLog([target]);

    test('E5 a void of an existing entry passes', () {
      expect(
        check(
          entry(op: EntryOp.void_, amount: null, voids: target.id),
          log: log,
        ),
        isEmpty,
      );
    });

    test('E5 a void must name an entry', () {
      expect(rules(check(entry(op: EntryOp.void_, amount: null))), {'E5'});
    });

    test('E5 a void of a missing entry is rejected', () {
      expect(
        rules(
          check(
            entry(op: EntryOp.void_, amount: null, voids: 'zz'),
            log: log,
          ),
        ),
        {'E5'},
      );
    });

    test('E5 a void cannot be voided', () {
      final v = Entry(
        id: 'v1',
        userId: 'u1',
        deviceId: 'd1',
        itemId: 'i1',
        op: EntryOp.void_,
        occurredOn: today,
        recordedAt: now,
        tz: 'UTC',
        idempotencyKey: 'kv',
        voids: target.id,
      );
      final l = EntryLog([target, v]);
      expect(
        rules(
          check(
            entry(op: EntryOp.void_, amount: null, voids: 'v1'),
            log: l,
          ),
        ),
        {'E5'},
      );
    });

    test('E5 only a void entry may carry voids', () {
      expect(rules(check(entry(voids: target.id), log: log)), {'E5'});
    });
  });

  group('idempotency (E8)', () {
    test('E8 a repeated key is rejected', () {
      final first = entry(key: 'same');
      expect(rules(check(entry(key: 'same'), log: EntryLog([first]))), {'E8'});
    });

    test('E8 a new key passes', () {
      final first = entry(key: 'one');
      expect(check(entry(key: 'two'), log: EntryLog([first])), isEmpty);
    });
  });

  group('lifecycle (L1)', () {
    test('L1 an archived item accepts no new entries', () {
      expect(rules(check(entry(), archived: true)), {'L1'});
    });
  });

  group('tracks (5.3, RT1)', () {
    test('5.3 an unknown track is rejected', () {
      expect(rules(check(entry(trackId: 'nope'))), {'5.3'});
    });

    test('5.3 a known track passes', () {
      expect(check(entry(trackId: 'main')), isEmpty);
    });

    test('RT1 a rating in range passes', () {
      expect(
        check(entry(op: EntryOp.set, trackId: 'mood', amount: 3)),
        isEmpty,
      );
    });

    test('RT1 a rating out of range is rejected', () {
      for (final a in [0, 6]) {
        expect(
          rules(check(entry(op: EntryOp.set, trackId: 'mood', amount: a))),
          {'RT1'},
          reason: '$a',
        );
      }
    });

    test('RT1 a rating must be a whole number', () {
      expect(
        rules(check(entry(op: EntryOp.set, trackId: 'mood', amount: 2.5))),
        {'RT1'},
      );
    });

    test('RT1 a custom scale sets the range', () {
      expect(
        check(entry(op: EntryOp.set, trackId: 'wide', amount: 9)),
        isEmpty,
      );
      expect(
        rules(check(entry(op: EntryOp.set, trackId: 'wide', amount: 11))),
        {'RT1'},
      );
    });

    test('RT1 a rating is recorded with set, not add', () {
      expect(rules(check(entry(op: EntryOp.add, trackId: 'mood', amount: 3))), {
        'RT1',
      });
    });
  });

  group('minimum level (MV6)', () {
    test('MV6 a minimum entry on an at-least track with a minimum passes', () {
      expect(check(entry(trackId: 'main', level: EntryLevel.minimum)), isEmpty);
    });

    test('MV6 a rating track cannot have a minimum', () {
      expect(
        rules(
          check(
            entry(
              op: EntryOp.set,
              trackId: 'mood',
              amount: 3,
              level: EntryLevel.minimum,
            ),
          ),
        ),
        {'MV6'},
      );
    });

    test('MV6 a track without a minimum target is rejected', () {
      final v = ItemVersion(
        id: 'v',
        itemId: 'i1',
        effectiveFrom: today,
        tracks: [Track.check()],
        schedule: const Schedule(AsNeeded()),
        createdAt: now,
        createdBy: 'u1',
      );
      final issues = validateEntry(
        entry(op: EntryOp.complete, amount: null, level: EntryLevel.minimum),
        version: v,
        log: EntryLog(const []),
        now: now,
        today: today,
        settings: UserSettings(),
      );
      expect(rules(issues), {'MV6'});
    });

    test('MV6 a full-level entry is always fine', () {
      expect(check(entry(level: EntryLevel.full)), isEmpty);
    });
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
