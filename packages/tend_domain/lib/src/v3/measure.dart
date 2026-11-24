import '../local_date.dart';
import 'entry.dart';
import 'track.dart';

/// The entries of one item that count (E5, E8, E10).
///
/// - A `void` entry retracts the entry named in `voids`; a `void` cannot
///   itself be voided (E5), so a void that names another void is ignored.
/// - Entries with the same idempotency key are one entry (E8); the first in
///   fold order is kept.
/// - [asOf] ignores entries recorded later, so past results can be explained
///   and tested (E10).
class EntryLog {
  factory EntryLog(Iterable<Entry> entries, {DateTime? asOf}) {
    final sorted = [
      for (final e in entries)
        if (asOf == null || !e.recordedAt.isAfter(asOf)) e,
    ]..sort(Entry.compareForFold);
    final seen = <String>{};
    final all = [
      for (final e in sorted)
        if (seen.add(e.idempotencyKey)) e,
    ];
    final byId = {for (final e in all) e.id: e};
    final voided = <String>{};
    for (final e in all) {
      if (e.op != EntryOp.void_) continue;
      final target = byId[e.voids];
      if (target != null && target.op != EntryOp.void_) voided.add(target.id);
    }
    return EntryLog._(
      List.unmodifiable(all),
      List.unmodifiable([
        for (final e in all)
          if (e.op != EntryOp.void_ && !voided.contains(e.id)) e,
      ]),
    );
  }

  EntryLog._(this.all, this.effective);

  /// Every entry after de-duplication, in fold order, voids included.
  final List<Entry> all;

  /// Entries that count: not a void and not voided, in fold order.
  final List<Entry> effective;

  /// Whether [entryId] exists in the log.
  bool contains(String entryId) => all.any((e) => e.id == entryId);

  /// Whether [entryId] is a `void` entry.
  bool isVoid(String entryId) =>
      all.any((e) => e.id == entryId && e.op == EntryOp.void_);

  /// Effective entries counting for the period [start] to [end] inclusive
  /// (FP1): those whose `forPeriod` is [start], or with no `forPeriod`, those
  /// whose `occurredOn` is inside the period.
  List<Entry> forPeriod(LocalDate start, LocalDate end) => [
    for (final e in effective)
      if (e.forPeriod != null
          ? e.forPeriod == start
          : !e.occurredOn.isBefore(start) && !e.occurredOn.isAfter(end))
        e,
  ];
}

/// Whether [e] belongs to the track [trackId]. An entry with no track belongs
/// to the item's first (default) track.
bool _onTrack(Entry e, String trackId, String defaultTrackId) =>
    (e.trackId ?? defaultTrackId) == trackId;

bool _isProgress(Entry e) => e.op == EntryOp.add || e.op == EntryOp.set;

/// Progress for one track on one day (E1): a left fold over that day's `add`
/// and `set` entries in fold order. `add` increments, `set` replaces, and
/// `set 0` clears. [entries] must already be effective (use [EntryLog]).
num dayProgress(
  Iterable<Entry> entries,
  LocalDate day, {
  required String trackId,
  required String defaultTrackId,
}) {
  num total = 0;
  final onDay = [
    for (final e in entries)
      if (e.occurredOn == day &&
          _isProgress(e) &&
          _onTrack(e, trackId, defaultTrackId))
        e,
  ]..sort(Entry.compareForFold);
  for (final e in onDay) {
    final amount = e.amount ?? 0;
    total = e.op == EntryOp.add ? total + amount : amount;
  }
  return total;
}

/// Every day with at least one `add` or `set` for the track, with that day's
/// progress, in date order.
Map<LocalDate, num> dailyProgress(
  Iterable<Entry> entries, {
  required String trackId,
  required String defaultTrackId,
}) {
  final days = {
    for (final e in entries)
      if (_isProgress(e) && _onTrack(e, trackId, defaultTrackId)) e.occurredOn,
  }.toList()..sort();
  return {
    for (final d in days)
      d: dayProgress(
        entries,
        d,
        trackId: trackId,
        defaultTrackId: defaultTrackId,
      ),
  };
}

/// Progress for a track over a period (E2). [entries] are those counting for
/// the period (see [EntryLog.forPeriod]). `sum` adds the day values;
/// `distinctDays` counts days with progress above zero (G2); `latest` and
/// `average` are for ratings and use the days that have a value (RT2).
num periodProgress(
  Iterable<Entry> entries, {
  required String trackId,
  required String defaultTrackId,
  Aggregation aggregation = Aggregation.sum,
}) {
  final days = dailyProgress(
    entries,
    trackId: trackId,
    defaultTrackId: defaultTrackId,
  );
  num sum() => days.values.fold<num>(0, (a, b) => a + b);
  switch (aggregation) {
    case Aggregation.sum:
      return sum();
    case Aggregation.distinctDays:
      return days.values.where((v) => v > 0).length;
    case Aggregation.latest:
      return days.isEmpty ? 0 : days.values.last;
    case Aggregation.average:
      return days.isEmpty ? 0 : sum() / days.length;
  }
}

/// Whether [value] meets [target] (G1).
bool targetMet(Target target, num value) => switch (target.comparator) {
  Comparator.atLeast => value >= target.value,
  Comparator.atMost => value <= target.value,
};

/// Whether an effective `complete` entry makes the period meet its target
/// whatever the numbers say (E3). Sub-item completions (C1) are not whole
/// completions.
bool hasComplete(Iterable<Entry> entries, {String? trackId}) => entries.any(
  (e) =>
      e.op == EntryOp.complete &&
      e.subItemId == null &&
      (trackId == null || e.trackId == null || e.trackId == trackId),
);

/// The latest effective resolution in a period (E9): `skip`, `fail` or
/// `cancel`, or null. A met target beats it; the caller applies that.
Entry? latestResolution(Iterable<Entry> entries) {
  Entry? latest;
  for (final e in entries) {
    final isResolution =
        e.op == EntryOp.skip || e.op == EntryOp.fail || e.op == EntryOp.cancel;
    if (isResolution &&
        (latest == null || Entry.compareForFold(e, latest) > 0)) {
      latest = e;
    }
  }
  return latest;
}
