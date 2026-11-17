import 'local_date.dart';
import 'model.dart';
import 'slots.dart';

const exportVersion = 1;

/// Everything a person owns, as plain data.
class TendData {
  const TendData({
    this.items = const [],
    this.pauses = const [],
    this.facts = const [],
  });
  final List<Item> items;
  final List<Pause> pauses;
  final List<Fact> facts;
}

Map<String, Object?> _scheduleToJson(Schedule s) => switch (s) {
  IntervalSchedule() => {
    'kind': 'interval',
    'every': s.every,
    'unit': s.unit.name,
    'countFrom': s.countFrom.name,
    'start': s.start.toIso(),
  },
  WeekdaysSchedule() => {'kind': 'weekdays', 'days': (s.days.toList()..sort())},
  PerPeriodSchedule() => {
    'kind': 'perPeriod',
    'times': s.times,
    'period': s.period.name,
  },
  NoSchedule() => {'kind': 'none'},
};

Schedule _scheduleFromJson(Map<String, dynamic> j) => switch (j['kind']) {
  'interval' => IntervalSchedule(
    every: j['every'] as int,
    unit: IntervalUnit.values.byName(j['unit'] as String),
    countFrom: CountFrom.values.byName(j['countFrom'] as String),
    start: LocalDate.parse(j['start'] as String),
  ),
  'weekdays' => WeekdaysSchedule(Set<int>.from(j['days'] as List)),
  'perPeriod' => PerPeriodSchedule(
    times: j['times'] as int,
    period: Period.values.byName(j['period'] as String),
  ),
  'none' => const NoSchedule(),
  final k => throw FormatException('Unknown schedule kind: $k'),
};

Map<String, Object?> _measureToJson(Measure m) => switch (m) {
  CheckMeasure() => {'kind': 'check'},
  CountMeasure() => {'kind': 'count', 'target': m.target, 'unit': m.unit},
};

Measure _measureFromJson(Map<String, dynamic> j) => switch (j['kind']) {
  'check' => const CheckMeasure(),
  'count' => CountMeasure(
    target: j['target'] as num,
    unit: j['unit'] as String,
  ),
  final k => throw FormatException('Unknown measure kind: $k'),
};

Map<String, Object?> itemToJson(Item i) => {
  'id': i.id,
  'name': i.name,
  'schedule': _scheduleToJson(i.schedule),
  'measure': _measureToJson(i.measure),
  'slots': i.slots,
  'graceDays': i.graceDays,
  'timezone': i.timezone,
  'mode': i.mode.name,
  'createdBy': i.createdBy,
  'createdAt': i.createdAt.toUtc().toIso8601String(),
  'archivedAt': i.archivedAt?.toUtc().toIso8601String(),
  'presetId': i.presetId,
};

Item itemFromJson(Map<String, dynamic> j) => Item(
  id: j['id'] as String,
  name: j['name'] as String,
  schedule: _scheduleFromJson(j['schedule'] as Map<String, dynamic>),
  measure: _measureFromJson(j['measure'] as Map<String, dynamic>),
  // Older exports kept one optional "HH:mm" reminder time.
  slots: normalizeSlots([
    ...((j['slots'] as List?) ?? const []).cast<String>(),
    if (j['slots'] == null && j['reminderTime'] is String)
      j['reminderTime'] as String,
  ]),
  graceDays: j['graceDays'] as int?,
  timezone: j['timezone'] as String,
  mode: ItemMode.values.byName(j['mode'] as String),
  createdBy: j['createdBy'] as String,
  createdAt: DateTime.parse(j['createdAt'] as String),
  archivedAt: j['archivedAt'] == null
      ? null
      : DateTime.parse(j['archivedAt'] as String),
  presetId: j['presetId'] as String?,
);

Map<String, Object?> factToJson(Fact f) => {
  'id': f.id,
  'itemId': f.itemId,
  'windowKey': f.windowKey.toIso(),
  'slot': f.slot,
  'userId': f.userId,
  'kind': f.kind.name,
  'amount': f.amount,
  'at': f.at.toUtc().toIso8601String(),
  'tz': f.tz,
  'undoes': f.undoes,
};

Fact factFromJson(Map<String, dynamic> j) => Fact(
  id: j['id'] as String,
  itemId: j['itemId'] as String,
  windowKey: LocalDate.parse(j['windowKey'] as String),
  slot: j['slot'] as String?,
  userId: j['userId'] as String,
  kind: FactKind.values.byName(j['kind'] as String),
  amount: j['amount'] as num?,
  at: DateTime.parse(j['at'] as String),
  tz: j['tz'] as String,
  undoes: j['undoes'] as String?,
);

Map<String, Object?> pauseToJson(Pause p) => {
  'id': p.id,
  'itemId': p.itemId,
  'from': p.from.toIso(),
  'to': p.to?.toIso(),
};

Pause pauseFromJson(Map<String, dynamic> j) => Pause(
  id: j['id'] as String,
  itemId: j['itemId'] as String,
  from: LocalDate.parse(j['from'] as String),
  to: j['to'] == null ? null : LocalDate.parse(j['to'] as String),
);

/// A JSON-encodable map of all data. Valid even with zero items.
Map<String, Object?> exportData(
  TendData data, {
  required DateTime exportedAt,
}) => {
  'app': 'tend',
  'version': exportVersion,
  'exportedAt': exportedAt.toUtc().toIso8601String(),
  'items': data.items.map(itemToJson).toList(),
  'pauses': data.pauses.map(pauseToJson).toList(),
  'facts': data.facts.map(factToJson).toList(),
};

TendData importData(Map<String, dynamic> json) {
  if (json['app'] != 'tend') throw const FormatException('Not a Tend export');
  final v = json['version'];
  if (v is! int || v > exportVersion) {
    throw FormatException('Unsupported export version: $v');
  }
  List<T> read<T>(String key, T Function(Map<String, dynamic>) f) => [
    for (final e in (json[key] as List? ?? const []))
      f(e as Map<String, dynamic>),
  ];
  return TendData(
    items: read('items', itemFromJson),
    pauses: read('pauses', pauseFromJson),
    facts: read('facts', factFromJson),
  );
}
