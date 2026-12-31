import 'entry.dart';
import 'item.dart';
import 'lifecycle.dart';
import 'list_walk.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'period.dart';
import 'profile.dart';
import 'settings.dart';
import 'shared_item.dart';

// ---------------------------------------------------------------------------
// Whole item

/// An occurrence with its result.
class EvaluatedPeriod {
  const EvaluatedPeriod(this.occurrence, this.result, {this.credit});
  final Occurrence occurrence;
  final PeriodResult result;

  /// On a shared item, the entry that first made a completed period met
  /// (SY2); null otherwise, and always null on other items.
  final Entry? credit;

  /// The member credited with the period: [credit]'s writer.
  String? get creditedTo => credit?.userId;
}

/// Evaluates every occurrence of [item] overlapping `from` to `to`, each
/// under the version in effect when it started (V2). Pure (Q2): the inputs
/// are the definitions, the entries, the settings and today.
///
/// [asOf] ignores entries recorded later, to explain a past result (E10).
/// [log], when given, is the item's entries already folded; [entries] and
/// [asOf] are then not read.
///
/// For a shared item, [entries] are every member's (SC1), and each completed
/// period says who is credited with it (SY2).
List<EvaluatedPeriod> evaluateItem({
  required Item item,
  required Iterable<Entry> entries,
  required LocalDate today,
  required LocalDate from,
  required LocalDate to,
  UserSettings? settings,
  List<Pause> pauses = const [],
  List<OccurrenceOverride> overrides = const [],
  DateTime? asOf,
  EntryLog? log,
}) {
  final s = settings ?? UserSettings();
  final folded =
      log ?? EntryLog(entries.where((e) => e.itemId == item.id), asOf: asOf);
  final itemPauses = [
    for (final p in pauses)
      if (p.appliesTo(item.id)) p,
  ];
  final spans = archivedSpans(item.events);
  final versionsById = {for (final v in item.versions) v.id: v};

  // A list's place depends on everything before (VR5), so it is walked from
  // the start whatever was asked for.
  final walk = ListWalk.of(item, today);
  final start = walk != null && item.firstStart.isBefore(from)
      ? item.firstStart
      : from;
  final occs = occurrences(
    itemId: item.id,
    versions: item.versions,
    from: start,
    to: to,
    overrides: overrides,
    completions: chainDates(folded.effective),
    effective: folded.effective,
    weeks: s.weeksOf(item),
  );

  final profiles = <String, ProfileInfo>{};
  final shared = item.mode == ItemMode.shared;
  EvaluatedPeriod evaluate(Occurrence planned) {
    var o = planned;
    final v = versionsById[o.versionId]!;
    final entries = entriesForOccurrence(folded, o);
    PeriodResult judge(List<Entry> es, [Occurrence? as]) => evaluatePeriod(
      occurrence: as ?? o,
      version: v,
      entries: es,
      today: today,
      profile: profiles.putIfAbsent(v.id, () => profileOf(item, v)),
      pauses: itemPauses,
      archived: spans,
    );
    final PeriodResult result;
    if (walk == null) {
      result = judge(entries);
    } else {
      // Which line it is for depends on how those before it went (VR5).
      (o, result) = walk.take(o, entries, (as) => judge(entries, as));
    }
    return EvaluatedPeriod(
      o,
      result,
      credit: shared ? creditFor(entries, result, judge) : null,
    );
  }

  final first = [
    for (final p in [for (final o in occs) evaluate(o)])
      if (p.occurrence.periodEnd == null ||
          !p.occurrence.periodEnd!.isBefore(from))
        p,
  ];

  // The overdue count only changes severity (S4a), so with several overdue
  // periods only their severity is worked out again, not the whole period.
  final overdue = first.where((p) => p.result.overdue).length;
  if (overdue <= 1) return first;
  return [
    for (final p in first)
      if (!p.result.overdue)
        p
      else
        EvaluatedPeriod(
          p.occurrence,
          p.result.withSeverity(
            severityFor(
              versionsById[p.occurrence.versionId]!.policy,
              p.result.daysLate,
              overdue,
            ),
          ),
          credit: p.credit,
        ),
  ];
}

LocalDate _farFuture() => LocalDate(9999, 12, 31);

/// [version] with its behaviour written in (U6): `onMiss` and `trackStreak`
/// set to what they resolve to now, so a later change to the default rule
/// (U2, `habitMaxPeriodDays`) never re-judges its periods. A version that
/// already has both set is returned as it is.
ItemVersion frozenVersion(Structure structure, ItemVersion version) {
  final p = version.policy;
  if (p.onMiss != null && p.trackStreak != null) return version;
  final info = profileFor(structure, version);
  return version.copyWith(
    policy: p.copyWith(
      onMiss: () => info.onMiss,
      trackStreak: () => info.trackStreak,
    ),
  );
}

/// The dates that anchor an `AfterCompletion` chain: completions, and every
/// way of dropping this time (skip, cancel, and fail, which a chore treats
/// as dropping it), since "not needed this time" restarts the interval from
/// that date (CH4, S6). Without that, a dropped chore would have no next due.
List<LocalDate> chainDates(Iterable<Entry> effective) => ({
  for (final e in effective)
    if ((e.op == EntryOp.complete && e.subItemId == null) ||
        e.op == EntryOp.skip ||
        e.op == EntryOp.cancel ||
        e.op == EntryOp.fail)
      e.occurredOn,
}.toList()..sort());

/// The effective entries counting for [o] (FP1). An occurrence an override
/// moved is still named by its original start in `forPeriod` (6.5), so those
/// entries count for it too.
List<Entry> entriesForOccurrence(EntryLog log, Occurrence o) {
  final base = log.forPeriod(o.periodStart, o.periodEnd ?? _farFuture());
  if (o.key == o.periodStart) return base;
  return [...base, ...log.namedFor(o.key)];
}
