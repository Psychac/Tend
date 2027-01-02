import 'dart:convert';

import 'core.dart';
import 'entry.dart';
import 'item.dart';
import 'item_view.dart';
import 'limits.dart';
import 'local_date.dart';
import 'measure.dart';
import 'names.dart';
import 'pair_streak.dart';
import 'profile.dart';
import 'schedule.dart';
import 'settings.dart';

/// Social (domain spec 12): the people a person shares with, and what the
/// server tells the phone about them. These rows are only ever received
/// (tech spec 9.2, 9.4); the phone never writes them, but for the cheers
/// the person sends.

/// Someone the person shares something with, or the person themself.
class Person {
  const Person({required this.id, required this.displayName});

  factory Person.fromRow(Map<String, Object?> row) => Person(
    id: field<String>(row, 'id'),
    displayName: field<String>(row, 'display_name'),
  );

  final String id;
  final String displayName;
}

/// How a pair plays it (SO8, SO9). Only collaborate is offered in v0.2.
enum PairingStyle { collaborate, compete }

/// A pair's shared goal (SO8): sessions between them in a calendar month.
/// Stored as `{"perMonth": n}` in `pairings.goal`.
class PairGoal {
  const PairGoal(this.perMonth);

  final int perMonth;

  Map<String, Object?> toJson() => {'perMonth': perMonth};

  /// The goal in [json], or null if there is none or it cannot be read: a
  /// pair without a goal still works, with counts and no total.
  static PairGoal? fromJson(Object? json) {
    if (json is String) {
      try {
        json = jsonDecode(json);
      } on FormatException {
        return null;
      }
    }
    if (json is! Map) return null;
    final n = json['perMonth'];
    return n is num && n > 0 ? PairGoal(n.toInt()) : null;
  }
}

/// A Together link (SO7): it links two people's own copies and a goal, never
/// their schedules.
class Pairing {
  const Pairing({
    required this.id,
    this.style = PairingStyle.collaborate,
    this.goal,
    required this.createdAt,
  });

  factory Pairing.fromRow(Map<String, Object?> row) => Pairing(
    id: field<String>(row, 'id'),
    style: enumByName(PairingStyle.values, row['style'], 'pairing style'),
    goal: PairGoal.fromJson(row['goal']),
    createdAt: parseInstant(field<String>(row, 'created_at')),
  );

  final String id;
  final PairingStyle style;
  final PairGoal? goal;
  final DateTime createdAt;
}

/// One person's own copy in a pairing. Leaving sets [leftAt] (SO10).
class PairingMember {
  const PairingMember({
    required this.id,
    required this.pairingId,
    required this.userId,
    required this.itemId,
    required this.joinedAt,
    this.leftAt,
  });

  factory PairingMember.fromRow(Map<String, Object?> row) {
    final left = row['left_at'] as String?;
    return PairingMember(
      id: field<String>(row, 'id'),
      pairingId: field<String>(row, 'pairing_id'),
      userId: field<String>(row, 'user_id'),
      itemId: field<String>(row, 'item_id'),
      joinedAt: parseInstant(field<String>(row, 'joined_at')),
      leftAt: left == null ? null : parseInstant(left),
    );
  }

  final String id;
  final String pairingId;
  final String userId;
  final String itemId;
  final DateTime joinedAt;
  final DateTime? leftAt;

  bool get active => leftAt == null;
}

/// A cheer from one member of a pairing to the other (SO11). Its own record,
/// never an entry: it never changes a result, a streak or the pair's total.
class Cheer {
  const Cheer({
    required this.id,
    required this.pairingId,
    required this.fromUserId,
    required this.toUserId,
    required this.sentAt,
  });

  factory Cheer.fromRow(Map<String, Object?> row) => Cheer(
    id: field<String>(row, 'id'),
    pairingId: field<String>(row, 'pairing_id'),
    fromUserId: field<String>(row, 'from_user_id'),
    toUserId: field<String>(row, 'to_user_id'),
    sentAt: parseInstant(field<String>(row, 'sent_at')),
  );

  final String id;
  final String pairingId;
  final String fromUserId;
  final String toUserId;
  final DateTime sentAt;

  Map<String, Object?> toRow() => {
    'id': id,
    'pairing_id': pairingId,
    'from_user_id': fromUserId,
    'to_user_id': toUserId,
    'sent_at': formatInstant(sentAt),
  };
}

/// A member's part in a Shared item (12.2): who made it, or who joined.
enum MemberRole { creator, member }

/// A member of a Shared item (12.2). The creator has a `creator` row once
/// the item is shared. Leaving sets [leftAt] (SO2).
class ItemMember {
  const ItemMember({
    required this.id,
    required this.itemId,
    required this.userId,
    required this.role,
    required this.joinedAt,
    this.leftAt,
  });

  factory ItemMember.fromRow(Map<String, Object?> row) {
    final left = row['left_at'] as String?;
    return ItemMember(
      id: field<String>(row, 'id'),
      itemId: field<String>(row, 'item_id'),
      userId: field<String>(row, 'user_id'),
      role: enumByName(MemberRole.values, row['role'], 'role'),
      joinedAt: parseInstant(field<String>(row, 'joined_at')),
      leftAt: left == null ? null : parseInstant(left),
    );
  }

  final String id;
  final String itemId;
  final String userId;

  final MemberRole role;
  final DateTime joinedAt;
  final DateTime? leftAt;

  bool get active => leftAt == null;
}

/// A partner's copy of a Together item, as received: no notes (TX27), and
/// versions without policy and extra, so they read with the defaults.
Item partnerItemFromRows(
  Map<String, Object?> row,
  Iterable<Map<String, Object?>> versionRows,
) {
  final versions = [
    for (final v in versionRows)
      ItemVersion.fromRow({...v, 'policy': '{}', 'extra': null}),
  ]..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
  return Item.fromRow(row, versions: versions);
}

/// Another person's shared entry, as received: only the columns safe to
/// share (TX27, PV2). The missing ones read as harmless defaults, and the
/// id stands in for the idempotency key.
Entry sharedEntryFromRow(Map<String, Object?> row) => Entry.fromRow({
  ...row,
  'device_id': '',
  'tz': 'UTC',
  'source': EntrySource.manual.name,
  'visibility': EntryVisibility.shared.name,
  'idempotency_key': 'shared:${row['id']}',
});

/// Everything the phone holds about other people (tech spec 9.2), read
/// from the received tables.
class SocialData {
  const SocialData({
    this.people = const [],
    this.pairings = const [],
    this.pairingMembers = const [],
    this.itemMembers = const [],
    this.partnerItems = const [],
    this.sharedEntries = const [],
    this.cheers = const [],
  });

  static const empty = SocialData();

  final List<Person> people;
  final List<Pairing> pairings;
  final List<PairingMember> pairingMembers;
  final List<ItemMember> itemMembers;

  /// Partners' copies of Together items.
  final List<Item> partnerItems;

  /// Other people's shared entries, on their copies and on shared items.
  final List<Entry> sharedEntries;

  /// Cheers the person sent and received, past pairings included (SO11).
  final List<Cheer> cheers;

  /// [userId]'s shared entries on [itemId], oldest first as stored. Grouped
  /// once per list of shared entries, not filtered per item (QS99).
  List<Entry> sharedEntriesOf(String userId, String itemId) =>
      (_sharedBy[sharedEntries] ??= _group(sharedEntries))[(userId, itemId)] ??
      const [];

  static final _sharedBy = Expando<Map<(String, String), List<Entry>>>(
    'shared entries by person and item',
  );

  static Map<(String, String), List<Entry>> _group(List<Entry> entries) {
    final by = <(String, String), List<Entry>>{};
    for (final e in entries) {
      (by[(e.userId, e.itemId)] ??= []).add(e);
    }
    return by;
  }

  /// [id]'s name, or null for someone the phone has no name for.
  String? nameOf(String id) {
    for (final p in people) {
      if (p.id == id) return p.displayName;
    }
    return null;
  }

  Pairing? pairing(String id) {
    for (final p in pairings) {
      if (p.id == id) return p;
    }
    return null;
  }

  Item? partnerItem(String id) {
    for (final i in partnerItems) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// The people [me] shares something with now, by name.
  List<Person> peopleOf(String me) => [
    for (final p in people)
      if (p.id != me) p,
  ]..sort((a, b) => compareNames(a.displayName, b.displayName));
}

// ---- Shared (12.2) ----------------------------------------------------------

/// A Shared item's people as its screens show them (SO2, SO5).
class SharedView {
  const SharedView({required this.item, required this.others});

  final Item item;

  /// The other current members, by name.
  final List<Person> others;

  /// Nobody has joined yet, or everyone else left.
  bool get waiting => others.isEmpty;
}

/// [item] as a Shared item, if it is one and [me] is in it; otherwise null.
SharedView? sharedView({
  required String me,
  required Item item,
  required SocialData social,
}) {
  if (item.mode != ItemMode.shared) return null;
  final members = {
    for (final m in social.itemMembers)
      if (m.itemId == item.id && m.active) m.userId,
  };
  if (!members.contains(me)) return null;
  return SharedView(
    item: item,
    others: [
      for (final p in social.peopleOf(me))
        if (members.contains(p.id)) p,
    ],
  );
}

// ---- Together (12.3) --------------------------------------------------------

/// How a pair stands against its goal this month (SO8).
enum PairPace { ahead, onPace, behind }

/// A Together item as its screen shows it (SO7, SO8): the person's own copy,
/// the partner and theirs, and the month's sessions.
class TogetherView {
  const TogetherView({
    required this.pairing,
    required this.item,
    required this.partnerId,
    required this.partnerName,
    required this.partnerItem,
    required this.myDays,
    required this.theirDays,
    required this.month,
    required this.today,
    this.streak = 0,
  });

  /// Weeks going that both kept (SO7a).
  final int streak;

  final Pairing pairing;

  /// The person's own copy.
  final Item item;

  /// The partner, or null while the invite waits for an answer.
  final String? partnerId;
  final String? partnerName;

  /// The partner's copy, once the phone has it.
  final Item? partnerItem;

  /// Days each did it (an effective completion), in any month.
  final Set<LocalDate> myDays;
  final Set<LocalDate> theirDays;

  /// The first day of the month being counted, and today.
  final LocalDate month;
  final LocalDate today;

  bool get waiting => partnerId == null;
  PairGoal? get goal => pairing.goal;

  int _inMonth(Set<LocalDate> days) =>
      days.where((d) => d.year == month.year && d.month == month.month).length;

  /// Sessions this month: each day one of them did it counts once for that
  /// person (SO8).
  int get mine => _inMonth(myDays);
  int get theirs => _inMonth(theirDays);
  int get total => mine + theirs;

  int get daysInMonth => month.addMonths(1).addDays(-1).day;

  /// Days left in the month, today included.
  int get daysLeft => daysInMonth - today.day + 1;

  /// Where the pair should be by the end of today, for an even pace.
  double? get expected =>
      goal == null ? null : goal!.perMonth * today.day / daysInMonth;

  /// Ahead or behind by a whole session or more; null without a goal.
  PairPace? get pace {
    final e = expected;
    if (e == null) return null;
    final diff = total - e;
    return diff >= 1
        ? PairPace.ahead
        : diff <= -1
        ? PairPace.behind
        : PairPace.onPace;
  }
}

/// About how many sessions a month [version] asks of one person: a weekly
/// quota of n is 4n, a monthly one n, and otherwise a month of its
/// recurrences (at least 1).
int sessionsPerMonth(ItemVersion version) {
  final rule = version.schedule.rule;
  // The item's own target, as everywhere else (QS75).
  final quota = mainTrack(version)?.target?.value;
  final n = quota == null || quota < 1 ? 1 : quota.round();
  return switch (rule) {
    PeriodQuota(period: QuotaPeriod.week) => n * 4,
    PeriodQuota() => n,
    _ => (30 / approxRecurrenceDays(rule)).round().clamp(1, 31),
  };
}

/// The goal Add someone suggests for a pair (UX 3.9): [mine] for each of
/// the two, until the partner's schedule is known.
PairGoal suggestedPairGoal(ItemVersion mine) =>
    PairGoal(sessionsPerMonth(mine) * 2);

Set<LocalDate> _sessionDays(Iterable<Entry> entries) => {
  for (final e in EntryLog(entries).effective)
    if (countsAsDone(e)) e.occurredOn,
};

/// [item] as a Together item, if [me] is in a pairing with it (SO7);
/// otherwise null. With [view], what the person's own copy shows, it also has
/// their streak as a pair (SO7a). [entries] are the person's own; the partner's come from
/// [social].
TogetherView? togetherView({
  required String me,
  required Item item,
  required Iterable<Entry> entries,
  required SocialData social,
  required LocalDate today,
  ItemView? view,
  UserSettings? settings,
}) {
  PairingMember? mine;
  for (final m in social.pairingMembers) {
    if (m.itemId == item.id && m.userId == me && m.active) mine = m;
  }
  if (mine == null) return null;
  final pairing = social.pairing(mine.pairingId);
  if (pairing == null) return null;

  PairingMember? theirs;
  for (final m in social.pairingMembers) {
    if (m.pairingId == pairing.id && m.userId != me && m.active) theirs = m;
  }
  final partnerItem = theirs == null ? null : social.partnerItem(theirs.itemId);
  final theirEntries = theirs == null
      ? const <Entry>[]
      : social.sharedEntriesOf(theirs.userId, theirs.itemId);
  var streak = 0;
  if (view != null && theirs != null && partnerItem != null) {
    final joined = mine.joinedAt.isAfter(theirs.joinedAt)
        ? mine.joinedAt
        : theirs.joinedAt;
    streak = pairStreakOf(
      view,
      buildItemView(
        partnerItem,
        entries: theirEntries,
        today: today,
        settings: settings,
      ),
      from: LocalDate(joined.year, joined.month, joined.day),
      grid: (settings ?? UserSettings()).weekGrid,
    );
  }
  return TogetherView(
    streak: streak,
    pairing: pairing,
    item: item,
    partnerId: theirs?.userId,
    partnerName: theirs == null ? null : social.nameOf(theirs.userId),
    partnerItem: partnerItem,
    myDays: _sessionDays(entries.where((e) => e.itemId == item.id)),
    theirDays: _sessionDays(theirEntries),
    month: LocalDate(today.year, today.month, 1),
    today: today,
  );
}

// ---- Lately (UX 3.9) --------------------------------------------------------

/// One line of the People tab's Lately list: someone did something, or
/// someone cheered someone on (SO11).
class LatelyLine {
  const LatelyLine({
    required this.personId,
    required this.personName,
    required this.itemId,
    required this.itemName,
    required this.on,
    required this.recordedAt,
    this.cheeredId,
    this.cheeredName,
  });

  /// Who did it, or who sent the cheer.
  final String personId;
  final String? personName;

  /// The item it was done on, or for a cheer the person's own copy: names
  /// can change, this does not.
  final String itemId;
  final String itemName;
  final LocalDate on;
  final DateTime recordedAt;

  /// For a cheer, who it was for; null for a session.
  final String? cheeredId;
  final String? cheeredName;

  bool get isCheer => cheeredId != null;
}

/// What happened lately, newest first: others' sessions, once a day per
/// item, on items the person can see (PV2: never anything private), and the
/// cheers [me] sent and received (SO11). [dayOf] gives an instant's day on
/// this phone; without it, the UTC day.
List<LatelyLine> lately({
  required SocialData social,
  required Iterable<Item> myItems,
  String? me,
  LocalDate Function(DateTime)? dayOf,
  int limit = 5,
}) {
  final names = {
    for (final i in myItems) i.id: i.name,
    for (final i in social.partnerItems) i.id: i.name,
  };
  // A slip is never news (AV5).
  final avoided = {
    for (final i in [...myItems, ...social.partnerItems])
      if (isAvoided(i)) i.id,
  };
  final byPersonItem = <(String, String), List<Entry>>{};
  for (final e in social.sharedEntries) {
    byPersonItem.putIfAbsent((e.userId, e.itemId), () => []).add(e);
  }
  final lines = <LatelyLine>[];
  for (final MapEntry(key: (person, itemId), value: entries)
      in byPersonItem.entries) {
    final name = names[itemId];
    if (name == null || avoided.contains(itemId)) continue;
    final firstEachDay = <LocalDate, Entry>{};
    for (final e in EntryLog(entries).effective) {
      if (countsAsDone(e)) firstEachDay.putIfAbsent(e.occurredOn, () => e);
    }
    for (final e in firstEachDay.values) {
      lines.add(
        LatelyLine(
          personId: person,
          personName: social.nameOf(person),
          itemId: itemId,
          itemName: name,
          on: e.occurredOn,
          recordedAt: e.recordedAt,
        ),
      );
    }
  }

  if (me != null) {
    final day =
        dayOf ??
        (DateTime t) {
          final u = t.toUtc();
          return LocalDate(u.year, u.month, u.day);
        };
    for (final c in social.cheers) {
      if (c.fromUserId != me && c.toUserId != me) continue;
      // Named after the person's own copy in that pairing.
      String? itemId;
      for (final m in social.pairingMembers) {
        if (m.pairingId == c.pairingId && m.userId == me) itemId = m.itemId;
      }
      final itemName = names[itemId];
      if (itemId == null || itemName == null) continue;
      lines.add(
        LatelyLine(
          personId: c.fromUserId,
          personName: social.nameOf(c.fromUserId),
          itemId: itemId,
          itemName: itemName,
          on: day(c.sentAt),
          recordedAt: c.sentAt,
          cheeredId: c.toUserId,
          cheeredName: social.nameOf(c.toUserId),
        ),
      );
    }
  }
  lines.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
  return lines.take(limit).toList();
}
