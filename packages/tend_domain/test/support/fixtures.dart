// Shared builders for tend_domain tests. Each builder's defaults are the
// common case, so a test passes only what it is about. Ids and recordedAt
// come from one counter, so every builder call is distinct and in order.
import 'package:tend_domain/tend_domain.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

/// The default start of time: createdAt of items and versions, and the base
/// of every entry's recordedAt.
final t0 = DateTime.utc(2026, 11, 1);

// Monday 16 Nov 2026 is the reference week.
const mon = '2026-11-16';
const tue = '2026-11-17';
const wed = '2026-11-18';

int _n = 0;

/// The next value of the shared counter.
int nextN() => ++_n;

/// Fixed offsets: Asia/Kolkata +05:30, America/New_York -05:00, and
/// Europe/Test, which springs forward at 2026-03-29 01:00 UTC (+1h before,
/// +2h after). [offsets] adds zones or replaces these; any other zone is UTC.
class FakeZones implements ZoneResolver {
  const FakeZones([this.offsets = const {}]);
  final Map<String, Duration> offsets;

  @override
  Duration offsetAt(String zone, DateTime instant) =>
      offsets[zone] ??
      switch (zone) {
        'Asia/Kolkata' => const Duration(hours: 5, minutes: 30),
        'America/New_York' => const Duration(hours: -5),
        'Europe/Test' =>
          instant.isBefore(DateTime.utc(2026, 3, 29, 1))
              ? const Duration(hours: 1)
              : const Duration(hours: 2),
        // Falls back at 2026-10-25 01:00 UTC: 03:00 local becomes 02:00.
        'Europe/Back' =>
          instant.isBefore(DateTime.utc(2026, 10, 25, 1))
              ? const Duration(hours: 2)
              : const Duration(hours: 1),
        // Springs forward at 2026-03-08 07:00 UTC: 02:00 local becomes 03:00.
        'America/Test' =>
          instant.isBefore(DateTime.utc(2026, 3, 8, 7))
              ? const Duration(hours: -5)
              : const Duration(hours: -4),
        _ => Duration.zero,
      };
}

const zones = FakeZones();

/// A write context for user u1 on device d1, at [at].
WriteContext ctx({
  DateTime? at,
  String user = 'u1',
  String device = 'd1',
  String deviceZone = 'UTC',
  UserSettings? settings,
  Map<String, Duration> offsets = const {},
}) => WriteContext(
  userId: user,
  deviceId: device,
  deviceZone: deviceZone,
  clock: FixedClock(at ?? DateTime.utc(2026, 11, 16, 9)),
  zones: FakeZones(offsets),
  newId: () => 'id${nextN()}',
  settings: settings,
);

/// Every day from [anchor].
Schedule daily([String anchor = '2026-11-01', List<String> slots = const []]) =>
    Schedule(Every(1, EveryUnit.day, d(anchor)), slots: slots);

/// Any number of times a week.
const weekly = Schedule(PeriodQuota(QuotaPeriod.week));

/// A counted track: at least [target] (or [c]) per period.
Track count(
  num target, {
  String id = 'main',
  Comparator c = Comparator.atLeast,
  Aggregation agg = Aggregation.sum,
  MeasureType type = MeasureType.count,
  String? unit,
  num? step,
  InputMethod input = InputMethod.increment,
  bool required = true,
}) => Track(
  id: id,
  measurement: Measurement(type, unit: unit, step: step),
  target: Target(c, target, aggregation: agg),
  inputMethod: input,
  required: required,
);

/// One version of item [itemId]. Without [id], each call gets its own id
/// and a later createdAt.
ItemVersion ver(
  Schedule schedule, {
  String from = '2026-11-01',
  List<Track>? tracks,
  Policy policy = const Policy(),
  String? id,
  String itemId = 'i1',
  DateTime? createdAt,
  String createdBy = 'u1',
}) {
  final n = nextN();
  return ItemVersion(
    id: id ?? 'v$n',
    itemId: itemId,
    effectiveFrom: d(from),
    tracks: tracks ?? [Track.check()],
    schedule: schedule,
    policy: policy,
    createdAt: createdAt ?? t0.add(Duration(seconds: n)),
    createdBy: createdBy,
  );
}

/// An item made of [versions].
Item item(
  List<ItemVersion> versions, {
  String id = 'i1',
  String name = 'Thing',
  String zone = 'UTC',
  Structure structure = Structure.simple,
  ItemMode mode = ItemMode.justMe,
  List<ItemEvent> events = const [],
  String createdBy = 'u1',
}) => Item(
  id: id,
  structure: structure,
  name: name,
  timezone: zone,
  mode: mode,
  createdBy: createdBy,
  createdAt: t0,
  versions: versions,
  events: events,
);

/// An item with one version on [schedule]. Without [id], each call gets its
/// own id.
Item itemOn(
  Schedule schedule, {
  String? id,
  String name = 'Thing',
  String zone = 'UTC',
  String from = '2026-11-01',
  List<Track>? tracks,
  Policy policy = const Policy(),
  Structure structure = Structure.simple,
  List<ItemEvent> events = const [],
}) {
  final itemId = id ?? 'i${nextN()}';
  return item(
    [ver(schedule, from: from, tracks: tracks, policy: policy, itemId: itemId)],
    id: itemId,
    name: name,
    zone: zone,
    structure: structure,
    events: events,
  );
}

/// An entry. recordedAt is t0 plus the counter, plus [sec].
Entry en(
  EntryOp op, {
  String on = mon,
  String itemId = 'i1',
  num? amount,
  String? trackId,
  String? slot,
  String? forPeriod,
  String? voids,
  String? id,
  String user = 'u1',
  String device = 'd1',
  String tz = 'UTC',
  int sec = 0,
  DateTime? recordedAt,
  DateTime? at,
  EntrySource source = EntrySource.manual,
  EntryLevel? level,
  String? key,
}) {
  final n = nextN();
  return Entry(
    id: id ?? 'e$n',
    userId: user,
    deviceId: device,
    itemId: itemId,
    trackId: trackId,
    op: op,
    amount: amount,
    slot: slot,
    forPeriod: forPeriod == null ? null : d(forPeriod),
    voids: voids,
    level: level,
    occurredOn: d(on),
    occurredAt: at,
    recordedAt: recordedAt ?? t0.add(Duration(seconds: n + sec)),
    tz: tz,
    source: source,
    idempotencyKey: key ?? 'k$n',
  );
}

/// An add of [amount].
Entry add(
  num amount, {
  String on = mon,
  String itemId = 'i1',
  String? slot,
  String? trackId,
  EntrySource source = EntrySource.increment,
}) => en(
  EntryOp.add,
  amount: amount,
  on: on,
  itemId: itemId,
  slot: slot,
  trackId: trackId,
  source: source,
);

/// A completion on [on].
Entry done(String on, {String itemId = 'i1', String? id}) =>
    en(EntryOp.complete, on: on, itemId: itemId, id: id);

/// A pause from [from], open-ended without [to]. Without [itemId] it
/// pauses every item.
Pause pause(String from, {String? to, String? itemId, String id = 'p'}) =>
    Pause(
      id: id,
      itemId: itemId,
      from: d(from),
      to: to == null ? null : d(to),
      createdAt: t0,
      createdBy: 'u1',
    );

/// A lifecycle event of [kind] on [on], recorded [sec] seconds after t0.
ItemEvent event(
  ItemEventKind kind,
  String on, {
  String itemId = 'i1',
  String? id,
  int sec = 0,
}) => ItemEvent(
  id: id ?? 'ev${nextN()}',
  itemId: itemId,
  kind: kind,
  onDate: d(on),
  recordedAt: t0.add(Duration(seconds: sec)),
  userId: 'u1',
);

/// An archive on [on].
ItemEvent archived(String on, {String itemId = 'i1', int sec = 0}) =>
    event(ItemEventKind.archive, on, itemId: itemId, sec: sec);

/// The occurrence starting [original], moved to [to], or excluded without
/// [to]. Recorded [sec] seconds after t0; a later one wins.
OccurrenceOverride overrideOf(
  String original, {
  String? to,
  String itemId = 'i1',
  String? id,
  int sec = 0,
}) => OccurrenceOverride(
  id: id ?? 'o$sec$original',
  itemId: itemId,
  originalPeriodStart: d(original),
  action: to == null ? OverrideAction.exclude : OverrideAction.move,
  newDate: to == null ? null : d(to),
  createdAt: t0.add(Duration(seconds: sec)),
  createdBy: 'u1',
);

/// The rules named by a validation's issues.
Set<String> rules(List<ValidationIssue> issues) => {
  for (final i in issues) i.rule,
};
