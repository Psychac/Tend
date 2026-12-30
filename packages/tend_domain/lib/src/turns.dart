import 'dart:math' as math;

import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'schedule.dart';
import 'shared_item.dart';
import 'social.dart';
import 'write.dart';

// Take turns on a Shared item (12.2, SO3). Only where the turns start is
// stored; whose turn it is follows from who did it last, so two phones that
// have the same entries always agree.

/// What was last said about [item]'s turns (SO3a): the newest over all its
/// versions, not the one in effect today. Saying whose turn it is works at
/// once, and an edit made from an older screen cannot bring old turns back.
/// Null when nothing ever was: anyone does it.
TurnStart? turnStartOf(Item item) => _starts(item).lastOrNull;

/// Whether the members of [item] take turns.
bool takesTurns(Item item) =>
    item.mode == ItemMode.shared && turnStartOf(item)?.first != null;

/// Whether [version] can be taken in turns: it has to come round again.
bool canTakeTurns(ItemVersion version) => version.schedule.rule is! OneTime;

/// Every start [item]'s versions carry, oldest first. An edit copies the one
/// it had, so many say the same.
List<TurnStart> _starts(Item item) {
  final all = <TurnStart>[for (final v in item.versions) ?v.turns];
  all.sort((a, b) {
    final c = a.at.compareTo(b.at);
    return c != 0 ? c : (a.first ?? '').compareTo(b.first ?? '');
  });
  return all;
}

/// A Shared item's turns as they stand (SO3).
class Turns {
  Turns._(this._order, this.now, this.heldBy);

  /// Everyone who is or was on the item, in the order the turn goes round:
  /// by when they joined. Those who left keep their place, so the turn after
  /// theirs is still the next person's.
  final List<ItemMember> _order;

  /// Whose turn it is.
  final String now;

  /// Whose turn it was, by the id of the entry that did it. Nothing for what
  /// was done while anyone could.
  final Map<String, String> heldBy;

  /// Everyone on it now, in turn order.
  List<String> get people => [
    for (final m in _order)
      if (m.active) m.userId,
  ];

  /// Whose turn comes after [userId]'s.
  String after(String userId) => _after(_order, userId);

  /// Whose turn each of [periods] still to do is, by its key, taking for
  /// granted that each is done by the one whose turn it is: what reminders
  /// are planned from. Everything up to [today] waits for the same person,
  /// since missing one does not pass the turn on.
  Map<LocalDate, String> ahead(
    Iterable<EvaluatedPeriod> periods,
    LocalDate today,
  ) {
    final out = <LocalDate, String>{};
    var holder = now;
    var waiting = false;
    for (final p in periods) {
      final o = p.occurrence;
      if (p.creditedTo case final who?) {
        out[o.key] = who;
      } else if (!p.result.isClosed) {
        if (o.periodStart.isAfter(today)) {
          if (waiting) holder = after(holder);
          waiting = true;
          out[o.key] = holder;
        } else {
          waiting = true;
          out[o.key] = now;
        }
      }
    }
    return out;
  }
}

/// The next person on the item after [userId] in [order], at [at] or now.
/// [userId] again when nobody else is.
String _after(List<ItemMember> order, String userId, [DateTime? at]) {
  bool on(ItemMember m) => at == null
      ? m.active
      : !m.joinedAt.isAfter(at) && (m.leftAt?.isAfter(at) ?? true);
  final from = order.indexWhere((m) => m.userId == userId);
  for (var i = 1; i <= order.length; i++) {
    final m = order[(math.max(from, -1) + i) % order.length];
    if (on(m)) return m.userId;
  }
  return userId;
}

/// [view]'s turns, or null when its members do not take turns or nobody else
/// is on it. [members] may be of any items.
Turns? turnsOf(ItemView view, Iterable<ItemMember> members) => turnsIn(
  view.item,
  log: view.log,
  periods: view.periods,
  today: view.today,
  members: members,
);

/// [turnsOf] from what the reminder planner has instead of a view.
Turns? turnsIn(
  Item item, {
  required EntryLog log,
  required List<EvaluatedPeriod> periods,
  required LocalDate today,
  required Iterable<ItemMember> members,
}) {
  if (!takesTurns(item)) return null;
  final version = currentVersion(item, today);
  if (!canTakeTurns(version)) return null;
  final order = [
    for (final m in members)
      if (m.itemId == item.id) m,
  ];
  if (order.where((m) => m.active).length < 2) return null;
  order.sort(_byJoining);

  /// [userId], or who comes after them if they are not on it.
  String present(String userId, [DateTime? at]) =>
      order.any((m) => m.userId == userId && (at != null || m.active))
      ? userId
      : _after(order, userId, at);

  final starts = _starts(item);
  // "3 times a week" passes the turn on each time, not once a week.
  final times = version.schedule.rule is PeriodQuota
      ? _inDayOrder(log.effective.where(countsAsDone))
      : timesDone(version, log, periods);

  final heldBy = <String, String>{};
  TurnStart? under;
  String? next;
  for (final e in times) {
    final start = starts.where((s) => s.covers(e)).lastOrNull;
    if (start == null || start.first == null) {
      under = null;
      continue;
    }
    if (under == null || !under.sameAs(start)) {
      next = present(start.first!, e.recordedAt);
    }
    under = start;
    heldBy[e.id] = next!;
    next = _after(order, e.userId, e.recordedAt);
  }

  final start = starts.last;
  final last = times.where(start.covers).lastOrNull;
  return Turns._(
    order,
    last == null ? present(start.first!) : _after(order, last.userId),
    heldBy,
  );
}

/// Who goes first when [view]'s members start taking turns (SO3a): whoever
/// comes after the one who did it last, or [me] when nobody did.
String firstTurn(
  ItemView view,
  Iterable<ItemMember> members, {
  required String me,
}) {
  final last = whoDidIt(view).firstOrNull?.userId;
  final order = [
    for (final m in members)
      if (m.itemId == view.item.id) m,
  ]..sort(_byJoining);
  return last == null || order.isEmpty ? me : _after(order, last);
}

int _byJoining(ItemMember a, ItemMember b) {
  final c = a.joinedAt.compareTo(b.joinedAt);
  return c != 0 ? c : a.userId.compareTo(b.userId);
}

List<Entry> _inDayOrder(Iterable<Entry> entries) {
  final indexed = entries.indexed.toList()
    ..sort((a, b) {
      final c = a.$2.occurredOn.compareTo(b.$2.occurredOn);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, e) in indexed) e];
}

/// Makes it [first]'s turn from now on, or with null lets anyone do it
/// (SO3a). A version that says only that: it starts with the one it is made
/// from, so no day is judged differently.
WriteResult<ItemVersion> startTurns(
  WriteContext ctx,
  Item item, {
  required String? first,
}) {
  final today = ctx.todayFor(item.timezone);
  final from = editedVersion(item, today);
  return editVersion(
    ctx,
    item,
    schedule: from.schedule,
    tracks: from.tracks,
    policy: from.policy,
    extra: {
      ...?from.extra,
      ItemVersion.turnsKey: TurnStart(
        first: first,
        on: today,
        at: ctx.now,
      ).toJson(),
    },
    effectiveFrom: from.effectiveFrom,
  );
}
