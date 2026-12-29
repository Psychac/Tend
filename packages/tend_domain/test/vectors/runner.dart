// The reference-vector runner (tech TX61). It reads one vector, evaluates
// it, and returns the results in the same shape as the vector's `expect`
// block. Another implementation (a server-side check) ports this file and
// must produce byte-for-byte the same `expect` for every vector.
import 'package:tend_domain/tend_domain.dart';

/// Where the vector files live, from the package root (where `dart test`
/// runs).
const vectorsDir = '../../reference-vectors';

/// What [vector] evaluates to, shaped like its `expect` block.
Map<String, Object?> outcome(Map<String, Object?> vector) {
  final data = readExportData((vector['data'] as Map).cast<String, Object?>());
  final settings = SettingRow.toSettings(
    vector['user'] as String,
    data.settings,
  );
  final today = LocalDate.parse(vector['today'] as String);
  final from = LocalDate.parse(vector['from'] as String);
  final to = LocalDate.parse(vector['to'] as String);
  final asOfText = vector['asOf'] as String?;
  final asOf = asOfText == null ? null : parseInstant(asOfText);
  final items = [...data.assembledItems]..sort((a, b) => a.id.compareTo(b.id));

  List<EvaluatedPeriod> periods(Item item) => evaluateItem(
    item: item,
    entries: data.entries,
    today: today,
    from: from,
    to: to,
    settings: settings,
    pauses: data.pauses,
    overrides: data.overrides,
    asOf: asOf,
  );

  return {
    'items': {
      for (final item in items)
        item.id: {
          'periods': [
            for (final p in periods(item))
              _period(p, item, data.entries, asOf, today),
          ],
          // Completed periods per member in the range (SO6), shared only.
          if (item.mode == ItemMode.shared)
            'doneCounts': _sorted(doneCounts(periods(item))),
          // The view and Today read every entry known now; asOf applies to
          // the periods only (E10).
          'view': _view(
            buildItemView(
              item,
              entries: data.entries,
              today: today,
              pauses: data.pauses,
              overrides: data.overrides,
              settings: settings,
            ),
          ),
        },
    },
    'today': [
      for (final r in buildToday(
        items,
        entries: data.entries,
        today: today,
        pauses: data.pauses,
        overrides: data.overrides,
        settings: settings,
      ))
        _dropNulls({
          'item': r.view.item.id,
          'slot': r.slot,
          'group': r.group.name,
          'overdueCount': r.overdueCount,
          'overdueSince': r.overdueSince?.toIso(),
          'severity': r.severity.name,
          'status': statusOf(r.view).toJson(),
        }),
    ],
  };
}

Map<String, Object?> _period(
  EvaluatedPeriod p,
  Item item,
  List<Entry> entries,
  DateTime? asOf,
  LocalDate today,
) {
  final o = p.occurrence;
  final r = p.result;
  final version = item.versions.firstWhere((v) => v.id == o.versionId);
  final log = EntryLog(entries.where((e) => e.itemId == item.id), asOf: asOf);
  // An open-ended period (a chore waiting to be done) runs up to today.
  final counted = log.forPeriod(o.periodStart, o.periodEnd ?? today);
  return _dropNulls({
    'start': o.periodStart.toIso(),
    'end': o.periodEnd?.toIso(),
    'due': o.dueOn?.toIso(),
    'name': o.name,
    'line': o.lineId,
    'state': r.state.name,
    'progress': _number(r.progress),
    'target': r.target == null ? null : _number(r.target!),
    'ratio': _number(double.parse(r.ratio.toStringAsFixed(4))),
    'skipReason': r.skipReason?.name,
    'overdue': r.overdue,
    'daysLate': r.daysLate,
    'severity': r.severity.name,
    'creditedTo': p.creditedTo,
    // Every track's value for the period (E1, E2, RT2), optional ones too.
    'tracks': {
      for (final t in version.tracks)
        t.id: _number(
          periodProgress(
            counted,
            trackId: t.id,
            defaultTrackId: version.tracks.first.id,
            aggregation: t.target?.aggregation ?? Aggregation.sum,
          ),
        ),
    },
  });
}

Map<String, Object?> _view(ItemView v) => _dropNulls({
  'status': statusOf(v).toJson(),
  'current': v.current?.occurrence.periodStart.toIso(),
  'streak': {'current': v.streak.current, 'best': v.streak.best},
  'nextDue': v.nextDue?.toIso(),
  'lastDone': v.lastDone?.toIso(),
  'daysSince': v.daysSince,
  'overdueCount': v.overdueCount,
  'overdueSince': v.overdueSince?.toIso(),
  'severity': v.severity.name,
  'done': v.done,
  'dropped': v.dropped,
  'choreStatus': v.choreStatus?.name,
  'unmatchedLogs': v.unmatchedLogs,
});

/// Whole numbers as integers, so 2 and 2.0 read the same in every language.
num _number(num n) => n is double && n == n.truncateToDouble() ? n.toInt() : n;

/// [m] with its keys in order, so the file is the same on every run.
Map<String, Object?> _sorted(Map<String, int> m) => {
  for (final k in m.keys.toList()..sort()) k: m[k],
};

Map<String, Object?> _dropNulls(Map<String, Object?> m) => {
  for (final e in m.entries)
    if (e.value != null) e.key: e.value,
};
