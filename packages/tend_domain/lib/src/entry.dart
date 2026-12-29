import 'core.dart';
import 'local_date.dart';

/// What an entry does (5.2).
enum EntryOp {
  add,
  set,
  reading,
  complete,
  skip,
  fail,
  snooze,
  cancel,
  trigger,
  void_('void');

  const EntryOp([this._wire]);
  final String? _wire;

  /// The stored name. `void` is a Dart keyword, so the constant is `void_`.
  String get wire => _wire ?? name;

  static EntryOp fromWire(Object? wire) {
    for (final op in values) {
      if (op.wire == wire) return op;
    }
    throw FormatException('Unknown entry op: $wire');
  }
}

/// Where an entry came from (5.1).
enum EntrySource { manual, increment, timer, calendar, import, integration }

/// Whether a result met the full target or the minimum one (5.5).
enum EntryLevel { full, minimum }

/// Who may see an entry (PV1).
enum EntryVisibility { private, shared }

/// Everything the person did (5.1). Append-only: an entry is never edited;
/// a correction is a `void` plus a new entry that supersedes it (E6).
class Entry {
  const Entry({
    required this.id,
    required this.userId,
    required this.deviceId,
    required this.itemId,
    this.trackId,
    this.subItemId,
    this.meterId,
    required this.op,
    this.amount,
    this.slot,
    this.lineId,
    this.forPeriod,
    this.level,
    this.visibility = EntryVisibility.private,
    required this.occurredOn,
    this.occurredAt,
    required this.recordedAt,
    required this.tz,
    this.source = EntrySource.manual,
    this.voids,
    this.supersedes,
    this.timerSessionId,
    this.blockId,
    required this.idempotencyKey,
    this.note,
    this.performedBy,
    this.durationSeconds,
    this.cost,
  });

  final String id;
  final String userId;
  final String deviceId;
  final String itemId;
  final String? trackId;
  final String? subItemId;
  final String? meterId;
  final EntryOp op;

  /// In the track's unit, or the rating. Never negative (E4).
  final num? amount;

  /// Which time-of-day slot this was for (6.4).
  final String? slot;

  /// Which line of the item's list was done (VR7); null for an item without
  /// one, and on entries from versions before lists.
  final String? lineId;

  /// Start date of the period it counts for, when not the one containing
  /// [occurredOn] (FP1).
  final LocalDate? forPeriod;

  /// Null means full.
  final EntryLevel? level;
  final EntryVisibility visibility;

  /// The tracking date, computed once at write time (T1).
  final LocalDate occurredOn;

  /// The instant, if a time of day is known.
  final DateTime? occurredAt;

  /// When it was written. The device clock is trusted (TX37).
  final DateTime recordedAt;

  /// The writer's device zone, for display only (T5).
  final String tz;
  final EntrySource source;

  /// The entry this one retracts (E5).
  final String? voids;

  /// The entry this one replaces (E6).
  final String? supersedes;
  final String? timerSessionId;
  final String? blockId;

  /// Makes a double tap or a retried sync write one entry (E8).
  final String idempotencyKey;
  final String? note;

  /// Maintenance record details (CH3): who did it ("the plumber"), how long
  /// it took, and what it cost. Recorded and shown only; never an input to
  /// evaluation.
  final String? performedBy;
  final int? durationSeconds;
  final num? cost;

  /// A copy with the given fields changed. A field can't be set back to
  /// null this way. Entries are never edited (E6): this builds the new
  /// entry of a correction.
  Entry copyWith({
    String? id,
    String? userId,
    String? deviceId,
    String? itemId,
    String? trackId,
    String? subItemId,
    String? meterId,
    EntryOp? op,
    num? amount,
    String? slot,
    String? lineId,
    LocalDate? forPeriod,
    EntryLevel? level,
    EntryVisibility? visibility,
    LocalDate? occurredOn,
    DateTime? occurredAt,
    DateTime? recordedAt,
    String? tz,
    EntrySource? source,
    String? voids,
    String? supersedes,
    String? timerSessionId,
    String? blockId,
    String? idempotencyKey,
    String? note,
    String? performedBy,
    int? durationSeconds,
    num? cost,
  }) => Entry(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    deviceId: deviceId ?? this.deviceId,
    itemId: itemId ?? this.itemId,
    trackId: trackId ?? this.trackId,
    subItemId: subItemId ?? this.subItemId,
    meterId: meterId ?? this.meterId,
    op: op ?? this.op,
    amount: amount ?? this.amount,
    slot: slot ?? this.slot,
    lineId: lineId ?? this.lineId,
    forPeriod: forPeriod ?? this.forPeriod,
    level: level ?? this.level,
    visibility: visibility ?? this.visibility,
    occurredOn: occurredOn ?? this.occurredOn,
    occurredAt: occurredAt ?? this.occurredAt,
    recordedAt: recordedAt ?? this.recordedAt,
    tz: tz ?? this.tz,
    source: source ?? this.source,
    voids: voids ?? this.voids,
    supersedes: supersedes ?? this.supersedes,
    timerSessionId: timerSessionId ?? this.timerSessionId,
    blockId: blockId ?? this.blockId,
    idempotencyKey: idempotencyKey ?? this.idempotencyKey,
    note: note ?? this.note,
    performedBy: performedBy ?? this.performedBy,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    cost: cost ?? this.cost,
  );

  /// The order entries are folded in (E1, SY6): `(recordedAt, id)`. A tie
  /// is broken by the id, which every phone holds; not by the device, which
  /// another member's entry arrives without (TX27, fix list SH1).
  static int compareForFold(Entry a, Entry b) {
    // To the millisecond, as stored (TX14): finer detail would be lost on a
    // round trip and change the order, and so the result.
    final byTime = a.recordedAt.millisecondsSinceEpoch.compareTo(
      b.recordedAt.millisecondsSinceEpoch,
    );
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  /// The row for the `entries` table.
  Map<String, Object?> toRow() => {
    'id': id,
    'item_id': itemId,
    'user_id': userId,
    'device_id': deviceId,
    'track_id': trackId,
    'sub_item_id': subItemId,
    'meter_id': meterId,
    'op': op.wire,
    'amount': amount?.toDouble(),
    'occurred_on': occurredOn.toIso(),
    'occurred_at': occurredAt == null ? null : formatInstant(occurredAt!),
    'recorded_at': formatInstant(recordedAt),
    'tz': tz,
    'source': source.name,
    'for_period': forPeriod?.toIso(),
    'level': level?.name,
    'slot': slot,
    'line_id': lineId,
    'visibility': visibility.name,
    'voids': voids,
    'supersedes': supersedes,
    'timer_session_id': timerSessionId,
    'block_id': blockId,
    'idempotency_key': idempotencyKey,
    'note': note,
    'performed_by': performedBy,
    'duration_seconds': durationSeconds,
    'cost': cost?.toDouble(),
  };

  factory Entry.fromRow(Map<String, Object?> row) {
    final forPeriod = row['for_period'] as String?;
    final occurredAt = row['occurred_at'] as String?;
    final level = row['level'] as String?;
    return Entry(
      id: field<String>(row, 'id'),
      userId: field<String>(row, 'user_id'),
      deviceId: field<String>(row, 'device_id'),
      itemId: field<String>(row, 'item_id'),
      trackId: row['track_id'] as String?,
      subItemId: row['sub_item_id'] as String?,
      meterId: row['meter_id'] as String?,
      op: EntryOp.fromWire(row['op']),
      amount: row['amount'] as num?,
      slot: row['slot'] as String?,
      lineId: row['line_id'] as String?,
      forPeriod: forPeriod == null ? null : LocalDate.parse(forPeriod),
      level: level == null
          ? null
          : enumByName(EntryLevel.values, level, 'entry level'),
      visibility: enumByName(
        EntryVisibility.values,
        row['visibility'] ?? 'private',
        'visibility',
      ),
      occurredOn: LocalDate.parse(field<String>(row, 'occurred_on')),
      occurredAt: occurredAt == null ? null : parseInstant(occurredAt),
      recordedAt: parseInstant(field<String>(row, 'recorded_at')),
      tz: field<String>(row, 'tz'),
      source: enumByName(EntrySource.values, row['source'], 'entry source'),
      voids: row['voids'] as String?,
      supersedes: row['supersedes'] as String?,
      timerSessionId: row['timer_session_id'] as String?,
      blockId: row['block_id'] as String?,
      idempotencyKey: field<String>(row, 'idempotency_key'),
      note: row['note'] as String?,
      performedBy: row['performed_by'] as String?,
      durationSeconds: (row['duration_seconds'] as num?)?.toInt(),
      cost: row['cost'] as num?,
    );
  }
}

/// Whether [e] is the person doing the thing (QS16): the item marked done
/// (not one step of a checklist), or an amount added or set above zero.
/// "Last done", "days since" (AV1, HB3), done today (DV1a), a Together
/// session (SO8) and the done days all use this one rule, so they agree.
/// Check that [e] is effective (E5) first.
bool countsAsDone(Entry e) => switch (e.op) {
  EntryOp.complete => e.subItemId == null,
  EntryOp.add || EntryOp.set => (e.amount ?? 0) > 0,
  _ => false,
};

/// [entries] grouped by item id, each list in the order given.
Map<String, List<Entry>> entriesByItem(Iterable<Entry> entries) {
  final byItem = <String, List<Entry>>{};
  for (final e in entries) {
    byItem.putIfAbsent(e.itemId, () => []).add(e);
  }
  return byItem;
}
