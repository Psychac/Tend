import 'dart:convert';

import 'appearance.dart';
import 'core.dart';
import 'entry.dart';
import 'icons.dart';
import 'local_date.dart';
import 'policy.dart';
import 'presets.dart';
import 'schedule.dart';
import 'track.dart';

/// How an item was created (U1). Fixed for life; the profile is derived.
enum Structure { simple, routine, goal }

/// Who an item is for (12.1). Wire names are `just_me`, `shared`, `together`.
enum ItemMode {
  justMe('just_me'),
  shared('shared'),
  together('together');

  const ItemMode(this.wire);
  final String wire;

  static ItemMode fromWire(Object? wire) {
    for (final m in values) {
      if (m.wire == wire) return m;
    }
    throw FormatException('Unknown item mode: $wire');
  }
}

/// A thing the person tracks (4.1): identity and presentational metadata.
/// What it expects, and how that is judged, is in its [versions].
class Item {
  Item({
    required this.id,
    this.structure = Structure.simple,
    required this.name,
    this.notes,
    this.categoryId,
    this.tags = const [],
    required this.timezone,
    this.mode = ItemMode.justMe,
    required this.createdBy,
    required this.createdAt,
    this.presetId,
    String? colour,
    String? icon,
    this.versions = const [],
    this.events = const [],
  }) : colour = colour ?? presetById(presetId)?.colour ?? colourForOldItem(id),
       icon = icon ?? presetById(presetId)?.icon ?? iconForName(name);

  final String id;
  final Structure structure;
  final String name;
  final String? notes;
  final String? categoryId;

  /// Tag ids. Stored in `item_tags`, not in the item row.
  final List<String> tags;

  /// IANA zone, fixed at creation (T5).
  final String timezone;
  final ItemMode mode;
  final String createdBy;
  final DateTime createdAt;
  final String? presetId;

  /// Palette key (AP1). An unknown key is kept as it is and drawn with the
  /// fallback (AP3). An item saved before items had one gets its preset's
  /// colour, or one picked from its id, the same every time.
  final String colour;

  /// Icon key (AP1, AP3). Missing on older items: the preset's icon, or one
  /// matched from the name (AP2).
  final String icon;

  /// Append-only, ordered by `effectiveFrom` (4.2). Stored in `item_versions`.
  final List<ItemVersion> versions;

  /// The first day any version applies from: when the item started.
  /// An item always has a version.
  LocalDate get firstStart => versions
      .map((v) => v.effectiveFrom)
      .reduce((a, b) => a.isBefore(b) ? a : b);

  /// Append-only lifecycle events (4.4). Stored in `item_events`.
  final List<ItemEvent> events;

  /// The row for the `items` table. Versions, events and tags have their own.
  Map<String, Object?> toRow() => {
    'id': id,
    'structure': structure.name,
    'name': name,
    'notes': notes,
    'category_id': categoryId,
    'timezone': timezone,
    'mode': mode.wire,
    'created_by': createdBy,
    'created_at': formatInstant(createdAt),
    'preset_id': presetId,
    'colour': colour,
    'icon': icon,
  };

  /// This item with some fields changed. Versions, events and tags are kept
  /// unless given. [notes] and [categoryId] take a function, so
  /// `notes: () => null` clears them.
  Item copyWith({
    String? name,
    String? Function()? notes,
    String? Function()? categoryId,
    String? colour,
    String? icon,
    List<String>? tags,
    List<ItemVersion>? versions,
    List<ItemEvent>? events,
  }) => Item(
    id: id,
    structure: structure,
    name: name ?? this.name,
    notes: notes == null ? this.notes : notes(),
    categoryId: categoryId == null ? this.categoryId : categoryId(),
    tags: tags ?? this.tags,
    timezone: timezone,
    mode: mode,
    createdBy: createdBy,
    createdAt: createdAt,
    presetId: presetId,
    colour: colour ?? this.colour,
    icon: icon ?? this.icon,
    versions: versions ?? this.versions,
    events: events ?? this.events,
  );

  factory Item.fromRow(
    Map<String, Object?> row, {
    List<ItemVersion> versions = const [],
    List<ItemEvent> events = const [],
    List<String> tags = const [],
  }) => Item(
    id: field<String>(row, 'id'),
    structure: enumByName(Structure.values, row['structure'], 'structure'),
    name: field<String>(row, 'name'),
    notes: row['notes'] as String?,
    categoryId: row['category_id'] as String?,
    tags: tags,
    timezone: field<String>(row, 'timezone'),
    mode: ItemMode.fromWire(row['mode']),
    createdBy: field<String>(row, 'created_by'),
    createdAt: parseInstant(field<String>(row, 'created_at')),
    presetId: row['preset_id'] as String?,
    colour: row['colour'] as String?,
    icon: row['icon'] as String?,
    versions: versions,
    events: events,
  );
}

/// Where the turns of a Shared item start (SO3a): with [first], for what is
/// done on [on] or later and recorded from [at]. A null [first] says that
/// anyone does it again, from [at].
class TurnStart {
  const TurnStart({required this.first, required this.on, required this.at});

  final String? first;
  final LocalDate on;
  final DateTime at;

  /// Whether [e] was done under these turns. A day before them, filled in
  /// late, does not pass on a turn that was just given to someone.
  bool covers(Entry e) =>
      !e.recordedAt.isBefore(at) && !e.occurredOn.isBefore(on);

  /// An edit copies the start it had.
  bool sameAs(TurnStart other) => other.first == first && other.at == at;

  Map<String, Object?> toJson() => {
    'first': first,
    'on': on.toIso(),
    'at': formatInstant(at),
  };

  /// Null for anything that cannot be read: then anyone does it.
  static TurnStart? tryParse(Object? json) {
    if (json case {'on': final String on, 'at': final String at}
        when json['first'] is String?) {
      try {
        return TurnStart(
          first: json['first'] as String?,
          on: LocalDate.parse(on),
          at: parseInstant(at),
        );
      } on FormatException {
        return null;
      }
    }
    return null;
  }
}

/// An immutable definition of an item from [effectiveFrom] (4.2). Editing
/// appends a version; old ones never change (V1).
class ItemVersion {
  const ItemVersion({
    required this.id,
    required this.itemId,
    required this.effectiveFrom,
    required this.tracks,
    required this.schedule,
    this.policy = const Policy(),
    this.extra,
    required this.createdAt,
    required this.createdBy,
  });

  final String id;
  final String itemId;
  final LocalDate effectiveFrom;
  final List<Track> tracks;
  final Schedule schedule;
  final Policy policy;

  /// Profile-specific data: task rules, chore interval, routine steps, goal
  /// links. Opaque here; each profile defines its own shape, read through a
  /// typed getter such as [warnBefore].
  final Map<String, Object?>? extra;

  /// The key of [warnBefore] in [extra].
  static const warnBeforeKey = 'warnBefore';

  /// For a chore: how many days before it is due it shows as due soon
  /// (CH2). Null uses the `dueSoonDays` setting.
  int? get warnBefore => switch (extra?[warnBeforeKey]) {
    final int n => n,
    _ => null,
  };

  /// [extra] with [warnBefore] set to [days], or taken out when null. Empty
  /// rather than null when nothing is left, so an edit can clear it.
  Map<String, Object?> extraWithWarnBefore(int? days) {
    final next = {...?extra}..remove(warnBeforeKey);
    if (days != null) next[warnBeforeKey] = days;
    return next;
  }

  /// The key of [turns] in [extra].
  static const turnsKey = 'turns';

  /// On a Shared item, where its turns start (SO3a), as far as this version
  /// knows; `turnStartOf` gives the item's. Null when nothing was said.
  TurnStart? get turns => TurnStart.tryParse(extra?[turnsKey]);

  final DateTime createdAt;
  final String createdBy;

  /// A copy with the given fields changed. Versions are never changed once saved
  /// (V1); this builds a new one, or a draft.
  ItemVersion copyWith({
    String? id,
    String? itemId,
    LocalDate? effectiveFrom,
    List<Track>? tracks,
    Schedule? schedule,
    Policy? policy,
    Map<String, Object?>? extra,
    DateTime? createdAt,
    String? createdBy,
  }) => ItemVersion(
    id: id ?? this.id,
    itemId: itemId ?? this.itemId,
    effectiveFrom: effectiveFrom ?? this.effectiveFrom,
    tracks: tracks ?? this.tracks,
    schedule: schedule ?? this.schedule,
    policy: policy ?? this.policy,
    extra: extra ?? this.extra,
    createdAt: createdAt ?? this.createdAt,
    createdBy: createdBy ?? this.createdBy,
  );

  /// The row for the `item_versions` table. The four JSON columns are text.
  Map<String, Object?> toRow() => {
    'id': id,
    'item_id': itemId,
    'effective_from': effectiveFrom.toIso(),
    'schedule': jsonEncode(schedule.toJson()),
    'tracks': jsonEncode([for (final t in tracks) t.toJson()]),
    'policy': jsonEncode(policy.toJson()),
    'extra': extra == null ? null : jsonEncode(extra),
    'created_at': formatInstant(createdAt),
    'created_by': createdBy,
  };

  factory ItemVersion.fromRow(Map<String, Object?> row) {
    final extra = row['extra'] as String?;
    return ItemVersion(
      id: field<String>(row, 'id'),
      itemId: field<String>(row, 'item_id'),
      effectiveFrom: LocalDate.parse(field<String>(row, 'effective_from')),
      schedule: Schedule.fromJson(
        decodeJsonMap(field<String>(row, 'schedule'), 'schedule'),
      ),
      tracks: [
        for (final t in decodeJsonList(field<String>(row, 'tracks'), 'tracks'))
          Track.fromJson(t as Map<String, Object?>),
      ],
      policy: Policy.fromJson(
        decodeJsonMap(field<String>(row, 'policy'), 'policy'),
      ),
      extra: extra == null ? null : decodeJsonMap(extra, 'extra'),
      createdAt: parseInstant(field<String>(row, 'created_at')),
      createdBy: field<String>(row, 'created_by'),
    );
  }
}

/// What happened to an item's life (4.4, L5).
enum ItemEventKind { archive, restore, achieved, abandoned, paused, resumed }

/// An append-only lifecycle event. Archived intervals come from consecutive
/// `archive` and `restore` events (L1).
class ItemEvent {
  const ItemEvent({
    required this.id,
    required this.itemId,
    required this.kind,
    required this.onDate,
    required this.recordedAt,
    required this.userId,
  });

  final String id;
  final String itemId;
  final ItemEventKind kind;

  /// The tracking date the event applies from.
  final LocalDate onDate;
  final DateTime recordedAt;
  final String userId;

  Map<String, Object?> toRow() => {
    'id': id,
    'item_id': itemId,
    'kind': kind.name,
    'on_date': onDate.toIso(),
    'recorded_at': formatInstant(recordedAt),
    'user_id': userId,
  };

  factory ItemEvent.fromRow(Map<String, Object?> row) => ItemEvent(
    id: field<String>(row, 'id'),
    itemId: field<String>(row, 'item_id'),
    kind: enumByName(ItemEventKind.values, row['kind'], 'event kind'),
    onDate: LocalDate.parse(field<String>(row, 'on_date')),
    recordedAt: parseInstant(field<String>(row, 'recorded_at')),
    userId: field<String>(row, 'user_id'),
  );
}

/// A pause covers [from] to [to] inclusive; a null [to] is open-ended (L2).
/// A null [itemId] pauses every item (vacation). [to] only moves earlier (L4).
/// On a Shared item it is for everyone on it, whoever [createdBy] is (L2c).
class Pause {
  const Pause({
    required this.id,
    this.itemId,
    required this.from,
    this.to,
    required this.createdAt,
    required this.createdBy,
  });

  final String id;
  final String? itemId;
  final LocalDate from;
  final LocalDate? to;
  final DateTime createdAt;
  final String createdBy;

  /// Whether the pause is for the item [itemId]: its own, or one for
  /// everything (L2).
  bool appliesTo(String itemId) => this.itemId == null || this.itemId == itemId;

  /// Whether [date] falls inside the pause.
  bool covers(LocalDate date) =>
      !date.isBefore(from) && (to == null || !to!.isBefore(date));

  /// Ends the pause on [end] (inclusive). The end only moves earlier: an end
  /// later than the current one changes nothing, so the earliest end wins
  /// whatever order two devices' ends arrive in (L4). An end before [from]
  /// leaves a pause that covers no days.
  Pause close(LocalDate end) => to != null && !end.isBefore(to!)
      ? this
      : Pause(
          id: id,
          itemId: itemId,
          from: from,
          to: end,
          createdAt: createdAt,
          createdBy: createdBy,
        );

  Map<String, Object?> toRow() => {
    'id': id,
    'item_id': itemId,
    'from_date': from.toIso(),
    'to_date': to?.toIso(),
    'created_at': formatInstant(createdAt),
    'created_by': createdBy,
  };

  factory Pause.fromRow(Map<String, Object?> row) {
    final to = row['to_date'] as String?;
    return Pause(
      id: field<String>(row, 'id'),
      itemId: row['item_id'] as String?,
      from: LocalDate.parse(field<String>(row, 'from_date')),
      to: to == null ? null : LocalDate.parse(to),
      createdAt: parseInstant(field<String>(row, 'created_at')),
      createdBy: field<String>(row, 'created_by'),
    );
  }
}

/// What an override does to one occurrence (6.5).
enum OverrideAction { move, exclude }

/// Moves or removes one occurrence without touching any entry (6.5).
class OccurrenceOverride {
  const OccurrenceOverride({
    required this.id,
    required this.itemId,
    required this.originalPeriodStart,
    required this.action,
    this.newDate,
    required this.createdAt,
    required this.createdBy,
  });

  final String id;
  final String itemId;
  final LocalDate originalPeriodStart;
  final OverrideAction action;

  /// Where a `move` puts the occurrence; null for `exclude`.
  final LocalDate? newDate;
  final DateTime createdAt;
  final String createdBy;

  Map<String, Object?> toRow() => {
    'id': id,
    'item_id': itemId,
    'original_period_start': originalPeriodStart.toIso(),
    'action': action.name,
    'new_date': newDate?.toIso(),
    'created_at': formatInstant(createdAt),
    'created_by': createdBy,
  };

  factory OccurrenceOverride.fromRow(Map<String, Object?> row) {
    final newDate = row['new_date'] as String?;
    return OccurrenceOverride(
      id: field<String>(row, 'id'),
      itemId: field<String>(row, 'item_id'),
      originalPeriodStart: LocalDate.parse(
        field<String>(row, 'original_period_start'),
      ),
      action: enumByName(OverrideAction.values, row['action'], 'action'),
      newDate: newDate == null ? null : LocalDate.parse(newDate),
      createdAt: parseInstant(field<String>(row, 'created_at')),
      createdBy: field<String>(row, 'created_by'),
    );
  }
}

/// The first required track that has a target: the one the status line and
/// the quick actions are about.
Track? mainTrack(ItemVersion v) {
  for (final t in v.tracks) {
    if (t.required && t.target != null) return t;
  }
  return null;
}
