import 'dart:convert';
import 'dart:math' as math;

import 'counting.dart';
import 'item.dart';
import 'item_view.dart';
import 'limits.dart';
import 'local_date.dart';
import 'occurrences.dart';
import 'period.dart';
import 'profile.dart';
import 'schedule.dart';
import 'settings.dart';
import 'slots.dart';
import 'track.dart';
import 'validate.dart';
import 'write.dart';

// Growing a target (DV4a): after a good stretch, an offer of a little more.
// Shown, never applied; nothing here changes an item.

/// An offer to raise a target.
class RaiseOffer {
  const RaiseOffer({
    required this.inARow,
    required this.from,
    required this.to,
    required this.startsOn,
  });

  /// How many periods in a row were done in full.
  final int inARow;

  /// The track now, and with the raised target.
  final Track from;
  final Track to;

  /// The first day the new target would count: after the period today is in,
  /// so nothing done already comes undone.
  final LocalDate startsOn;
}

/// The offer to make on [view]'s item now, or null (DV4a, DV4b).
RaiseOffer? raiseOfferOf(ItemView view, UserSettings settings) {
  final after = settings.suggestRaiseAfter;
  final v = view.version;
  final from = mainTrack(v);
  if (after == 0 || from == null || view.archived || !canGrow(view.item, v)) {
    return null;
  }
  // One is waiting to start already.
  final next = mainTrack(editedVersion(view.item, view.today));
  if (next == null || !_sameTarget(from, next)) return null;
  final now = periodNow(view);
  if (now != null && now.result.isSilenced) return null;

  final inARow = _inARow(view, from, settings.raiseNotNow[view.item.id]);
  if (inARow < after) return null;
  final to = raisedTrack(from, v.schedule, settings.suggestRaiseBy);
  if (_tooMany(v.schedule.rule, to.target!.value)) return null;
  final end = now?.occurrence.periodEnd;
  final offer = RaiseOffer(
    inARow: inARow,
    from: from,
    to: to,
    startsOn: end == null ? view.today : end.addDays(1),
  );
  return validateVersion(v.copyWith(tracks: withTrack(v, to))).isEmpty
      ? offer
      : null;
}

/// Whether [v] asks for an amount that could be a little more: a count, an
/// amount or time on something kept up as a habit. Not a tick, a limit, a
/// count of the times of day it is done, or medicine.
bool canGrow(Item item, ItemVersion v) {
  final t = mainTrack(v);
  final target = t?.target;
  if (t == null || target == null) return false;
  if (!profileOf(item, v).trackStreak ||
      kindOf(v) != HabitKind.build ||
      target.comparator != Comparator.atLeast ||
      (target.aggregation != Aggregation.sum &&
          target.aggregation != Aggregation.distinctDays)) {
    return false;
  }
  final m = t.measurement;
  final perTime =
      m.type == MeasureType.count &&
      m.unit == null &&
      (v.schedule.slots.isNotEmpty || ticksPerTime(v));
  return !perTime &&
      !_isDose(m.unit) &&
      switch (m.type) {
        MeasureType.count ||
        MeasureType.quantity ||
        MeasureType.duration => true,
        _ => false,
      };
}

/// Units medicine is counted in. More of it is never this app's idea.
final _dose = RegExp(
  r'^(pill|tablet|tab|capsule|cap|dose|drop|puff|spray|unit|injection|shot|'
  r'patch(e)?|sachet|supplement|vitamin|mg|mcg|µg|iu)s?$',
  caseSensitive: false,
);

bool _isDose(String? unit) => unit != null && _dose.hasMatch(unit.trim());

/// "8 times a week" of something done on days is more than there are.
bool _tooMany(ScheduleRule rule, num times) => switch (rule) {
  PeriodQuota(period: QuotaPeriod.week) => times > 7,
  PeriodQuota(period: QuotaPeriod.month) => times > 28,
  _ => false,
};

/// Done in full in a row, latest first, with [track]'s target: a skip is
/// neutral (K2), anything short ends it, and so does a "Not now" said on
/// [notNow] or a target that was another.
int _inARow(ItemView view, Track track, LocalDate? notNow) {
  final same = {
    for (final v in view.item.versions)
      v.id:
          v.schedule.rule == view.version.schedule.rule &&
          switch (mainTrack(v)) {
            final t? => _sameTarget(t, track),
            null => false,
          },
  };
  var n = 0;
  for (final p in view.periods.reversed) {
    final o = p.occurrence;
    if (!(same[o.versionId] ?? false)) break;
    if (notNow != null && !o.periodStart.isAfter(notNow)) break;
    switch (p.result.state) {
      case PeriodState.completed:
        n++;
      case PeriodState.failed || PeriodState.partial:
        return n;
      case PeriodState.open:
        // Still to be done, today or in its grace.
        if (!o.contains(view.today)) return n;
      default:
        break;
    }
  }
  return n;
}

bool _sameTarget(Track a, Track b) =>
    sameMeasure(a, b) &&
    jsonEncode(a.target?.toJson()) == jsonEncode(b.target?.toJson());

/// How much one step of [track]'s target is.
num stepOf(Track track) {
  final m = track.measurement;
  final step = m.step;
  if (step != null && step > 0) return step;
  // A time with no unit is in seconds (5.3).
  return m.type == MeasureType.duration && m.unit == null ? 60 : 1;
}

/// The amounts [track] asks for under [schedule], by what each is for: null
/// for the usual one, a weekday (G3), or the id of a list's line (G3c).
/// Amounts nothing uses are left out.
Map<Object?, num> amountsOf(Track track, Schedule schedule) {
  final target = track.target!;
  final lines = schedule.variations?.lines ?? const <VariationLine>[];
  if (lines.isNotEmpty) {
    return {
      if (lines.any((l) => !target.lineValues.containsKey(l.id)))
        null: target.value,
      for (final l in lines) l.id: ?target.lineValues[l.id],
    };
  }
  final days = weekdaysOf(schedule.rule);
  if (target.dayOverrides.isEmpty || days.isEmpty) return {null: target.value};
  return {
    if (days.any((d) => !target.dayOverrides.containsKey(d)))
      null: target.value,
    for (final d in days.toList()..sort()) d: ?target.dayOverrides[d],
  };
}

/// [track] asking for [amounts], keyed as [amountsOf] gives them. The rest
/// stay as they are.
Track withAmounts(Track track, Map<Object?, num> amounts) {
  final was = track.target!;
  return Track.fromJson({
    ...track.toJson(),
    'target': Target(
      was.comparator,
      amounts[null] ?? was.value,
      aggregation: was.aggregation,
      dayOverrides: {
        for (final e in was.dayOverrides.entries)
          e.key: amounts[e.key] ?? e.value,
      },
      lineValues: {
        for (final e in was.lineValues.entries)
          e.key: amounts[e.key] ?? e.value,
      },
    ).toJson(),
  });
}

/// [track] with every amount raised by [percent] of itself, to whole steps:
/// the same proportion for each, enough that the largest goes up by one step
/// at least, and none goes down (DV4a).
Track raisedTrack(Track track, Schedule schedule, num percent) {
  final step = stepOf(track);
  final amounts = amountsOf(track, schedule);
  final largest = amounts.values.reduce(math.max);
  if (largest <= 0) return track;
  final share = math.max(percent / 100, step / largest);
  return withAmounts(track, {
    for (final MapEntry(:key, :value) in amounts.entries)
      key: value + (value * share / step).round() * step,
  });
}

/// [v]'s tracks with its main one replaced by [track].
List<Track> withTrack(ItemVersion v, Track track) => [
  for (final t in v.tracks) t.id == track.id ? track : t,
];

/// Accepts a raise (DV4a): an edit of the target alone, to [to], from
/// [startsOn].
WriteResult<ItemVersion> raiseTarget(
  WriteContext ctx,
  Item item, {
  required Track to,
  required LocalDate startsOn,
}) {
  final now = editedVersion(item, ctx.todayFor(item.timezone));
  return editVersion(
    ctx,
    item,
    schedule: now.schedule,
    tracks: withTrack(now, to),
    policy: now.policy,
    effectiveFrom: startsOn,
  );
}
