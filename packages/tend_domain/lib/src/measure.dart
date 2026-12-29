import 'entry.dart';
import 'local_date.dart';
import 'track.dart';

/// The entries of one item that count (E5, E8, E10).
///
/// - A `void` entry retracts the entry named in `voids`; a `void` cannot
///   itself be voided (E5), so a void that names another void is ignored.
///   A void only retracts an entry by the same person (SY3): on a shared
///   item another member's void of your entry is ignored.
/// - Entries with the same idempotency key are one entry (E8); the first in
///   fold order is kept.
/// - [asOf] ignores entries recorded later, so past results can be explained
///   and tested (E10).
class EntryLog {
  factory EntryLog(Iterable<Entry> entries, {DateTime? asOf}) {
    bool late(Entry e) => asOf != null && e.recordedAt.isAfter(asOf);
    // A noted copy keeps its original's time (E12), so before the note was
    // written it is known by the original's void, which comes later.
    final notYet = {
      for (final e in asOf == null ? const <Entry>[] : entries)
        if (e.op == EntryOp.void_ && late(e)) e.voids,
    };
    final sorted = [
      for (final e in entries)
        if (!late(e) &&
            (e.supersedes == null || !notYet.contains(e.supersedes)))
          e,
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
      if (target != null &&
          target.op != EntryOp.void_ &&
          target.userId == e.userId) {
        voided.add(target.id);
      }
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
  /// whose `occurredOn` is inside the period. In fold order.
  List<Entry> forPeriod(LocalDate start, LocalDate end) {
    final index = _index ??= _PeriodIndex(effective);
    final named = index.named[start] ?? const <int>[];
    final lo = index.firstOnOrAfter(start);
    final hi = index.firstOnOrAfter(end, after: true);
    if (lo >= hi && named.isEmpty) return [];
    final picked = [if (lo < hi) ...index.dated.getRange(lo, hi), ...named]
      ..sort();
    return [for (final i in picked) effective[i]];
  }

  /// Effective entries whose `forPeriod` is [key], in fold order.
  List<Entry> namedFor(LocalDate key) {
    final index = _index ??= _PeriodIndex(effective);
    return [for (final i in index.named[key] ?? const <int>[]) effective[i]];
  }

  // Built on first use, so a log that never asks for a period pays nothing.
  _PeriodIndex? _index;
}

/// The effective entries of a log by date, so a period's entries are found
/// without scanning them all. Holds positions in the effective list.
class _PeriodIndex {
  _PeriodIndex(List<Entry> effective) {
    for (var i = 0; i < effective.length; i++) {
      final p = effective[i].forPeriod;
      if (p != null) {
        named.putIfAbsent(p, () => []).add(i);
      } else {
        dated.add(i);
      }
    }
    dated.sort((a, b) {
      final c = effective[a].occurredOn.compareTo(effective[b].occurredOn);
      return c != 0 ? c : a.compareTo(b);
    });
    days = [for (final i in dated) effective[i].occurredOn];
  }

  /// Entries with a `forPeriod`, by that date, in fold order.
  final named = <LocalDate, List<int>>{};

  /// Entries with no `forPeriod`, by `occurredOn`.
  final dated = <int>[];
  late final List<LocalDate> days;

  /// The first position in [dated] whose day is on or after [d], or after
  /// it when [after] is set.
  int firstOnOrAfter(LocalDate d, {bool after = false}) {
    var lo = 0, hi = days.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      final c = days[mid].compareTo(d);
      if (c < 0 || (after && c == 0)) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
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
  final onDay = [
    for (final e in entries)
      if (e.occurredOn == day &&
          _isProgress(e) &&
          _onTrack(e, trackId, defaultTrackId))
        e,
  ]..sort(Entry.compareForFold);
  return _fold(onDay);
}

/// Every day with at least one `add` or `set` for the track, with that day's
/// progress, in date order.
Map<LocalDate, num> dailyProgress(
  Iterable<Entry> entries, {
  required String trackId,
  required String defaultTrackId,
}) {
  // One pass to bucket by day; each day then folds as [dayProgress] does.
  final byDay = <LocalDate, List<Entry>>{};
  for (final e in entries) {
    if (_isProgress(e) && _onTrack(e, trackId, defaultTrackId)) {
      byDay.putIfAbsent(e.occurredOn, () => []).add(e);
    }
  }
  final days = byDay.keys.toList()..sort();
  return {
    for (final d in days) d: _fold(byDay[d]!..sort(Entry.compareForFold)),
  };
}

/// The E1 fold over one day's progress entries, already in fold order.
num _fold(List<Entry> onDay) {
  num total = 0;
  for (final e in onDay) {
    final amount = e.amount ?? 0;
    total = e.op == EntryOp.add ? total + amount : amount;
  }
  return total;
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
