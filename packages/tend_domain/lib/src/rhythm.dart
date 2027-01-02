import 'entry.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'occurrences.dart';
import 'schedule.dart';
import 'settings.dart';
import 'track.dart';
import 'write.dart';

// A chore's real rhythm (DV4d): when it is always done sooner or later than
// it asks, an offer to ask for that instead. Shown, never applied.

/// An offer to change how often something comes round.
class RhythmOffer {
  const RhythmOffer({required this.from, required this.to});
  final AfterCompletion from;
  final AfterCompletion to;
}

/// How many gaps between two times done the offer looks at, and the fewest
/// that say anything.
const rhythmWithin = 5;
const _rhythmSample = 4;

/// The rhythm to offer on [view]'s item now, or null (DV4d).
RhythmOffer? rhythmOfferOf(ItemView view, UserSettings settings) {
  final item = view.item;
  final from = view.version.schedule.rule;
  if (from is! AfterCompletion ||
      view.archived ||
      _medicine.contains(item.icon)) {
    return null;
  }
  // Part of an amount is not a time done.
  if (mainTrack(view.version)?.measurement.type != MeasureType.boolean) {
    return null;
  }
  // One is waiting to start already.
  final next = editedVersion(item, view.today).schedule.rule;
  if (!_same(next, from)) return null;

  final done = _doneDays(view, from, settings.rhythmNotNow[item.id]);
  final gaps = [
    for (var i = 1; i < done.length; i++) done[i].daysUntil(done[i - 1]),
  ]..sort();
  if (gaps.length < _rhythmSample) return null;
  // All but one the same way: otherwise it is not a rhythm, only life.
  final asked = _daysIn(from);
  final sooner = gaps.where((g) => g < asked).length;
  final later = gaps.where((g) => g > asked).length;
  if (sooner < gaps.length - 1 && later < gaps.length - 1) return null;

  final to = _everyAbout(gaps[gaps.length ~/ 2]);
  // A day on "every 3 days" is worth saying; a day on "every month" is not.
  final off = (_daysIn(to) - asked).abs();
  return off < 1 || off * 4 < asked ? null : RhythmOffer(from: from, to: to);
}

/// The latest days [view]'s item was done while it asked for [rule], newest
/// first, back to "Not now" said on [notNow]. From the log, not the rounds:
/// what is done early counts inside the round before it.
List<LocalDate> _doneDays(
  ItemView view,
  AfterCompletion rule,
  LocalDate? notNow,
) {
  LocalDate? since;
  for (final v in view.item.versions.reversed) {
    if (v.effectiveFrom.isAfter(view.today)) continue;
    if (!_same(v.schedule.rule, rule)) break;
    since = v.effectiveFrom;
  }
  final days = {
    for (final e in view.log.effective)
      if (e.op == EntryOp.complete &&
          since != null &&
          !e.occurredOn.isBefore(since) &&
          (notNow == null || e.occurredOn.isAfter(notNow)))
        e.occurredOn,
  }.toList()..sort((a, b) => b.compareTo(a));
  return days.take(rhythmWithin + 1).toList();
}

bool _same(ScheduleRule a, AfterCompletion b) =>
    a is AfterCompletion && a.n == b.n && a.unit == b.unit;

/// How often medicine is taken is never the app's idea, as with how much
/// (DV4a). A tick has no unit to tell it by, only its icon.
const _medicine = {'pill', 'vaccine'};

int _daysIn(AfterCompletion r) => switch (r.unit) {
  EveryUnit.day => r.n,
  EveryUnit.week => r.n * 7,
  EveryUnit.month => (r.n * 30.44).round(),
  _ => (r.n * 365.25).round(),
};

/// [days] as a person would say it: in days while short, then whole weeks
/// where that is close, then months.
AfterCompletion _everyAbout(int days) {
  if (days < 1) return const AfterCompletion(1, EveryUnit.day);
  if (days > 56) {
    return AfterCompletion((days / 30.44).round(), EveryUnit.month);
  }
  final weeks = (days / 7).round();
  final near = days < 12 ? 0 : 2;
  return weeks > 0 && (days - weeks * 7).abs() <= near
      ? AfterCompletion(weeks, EveryUnit.week)
      : AfterCompletion(days, EveryUnit.day);
}

/// Accepts an offer (DV4d): an edit of how often alone, to [to].
WriteResult<ItemVersion> changeRhythm(
  WriteContext ctx,
  Item item, {
  required AfterCompletion to,
}) {
  final now = editedVersion(item, ctx.todayFor(item.timezone));
  return editVersion(
    ctx,
    item,
    schedule: Schedule.fromJson({
      ...now.schedule.toJson(),
      'rule': to.toJson(),
    }),
    tracks: now.tracks,
    policy: now.policy,
  );
}
