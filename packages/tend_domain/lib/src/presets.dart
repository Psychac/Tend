import 'local_date.dart';
import 'model.dart';

/// A ready-made item. Kept in one file so the list is easy to edit.
class Preset {
  const Preset(
    this.id,
    this.name,
    this._schedule, {
    this.measure = const CheckMeasure(),
  });

  final String id;
  final String name;
  final Measure measure;
  final Schedule Function(LocalDate today) _schedule;

  Schedule schedule(LocalDate today) => _schedule(today);
}

Schedule Function(LocalDate) _every(
  int n,
  IntervalUnit u, {
  CountFrom from = CountFrom.fixed,
}) =>
    (today) =>
        IntervalSchedule(every: n, unit: u, countFrom: from, start: today);

Schedule _daily(LocalDate _) => const WeekdaysSchedule({0, 1, 2, 3, 4, 5, 6});

final presets = <Preset>[
  Preset(
    'bedsheets',
    'Change bedsheets',
    _every(2, IntervalUnit.week, from: CountFrom.lastDone),
  ),
  Preset(
    'fridge',
    'Clean the fridge',
    _every(1, IntervalUnit.month, from: CountFrom.lastDone),
  ),
  Preset(
    'kettle',
    'Descale the kettle',
    _every(2, IntervalUnit.month, from: CountFrom.lastDone),
  ),
  Preset(
    'plants',
    'Water plants',
    _every(3, IntervalUnit.day, from: CountFrom.lastDone),
  ),
  Preset('trash', 'Take out the trash', (_) => const WeekdaysSchedule({1, 4})),
  Preset('vacuum', 'Vacuum', _every(1, IntervalUnit.week)),
  Preset('bathroom', 'Clean the bathroom', _every(1, IntervalUnit.week)),
  Preset('ac-filter', 'Clean the AC filter', _every(3, IntervalUnit.month)),
  Preset('purifier', 'Water purifier filter', _every(6, IntervalUnit.month)),
  Preset('wash-car', 'Wash the car', _every(2, IntervalUnit.week)),
  Preset('car-service', 'Car service', _every(12, IntervalUnit.month)),
  Preset('electricity', 'Pay electricity bill', _every(1, IntervalUnit.month)),
  Preset('insurance', 'Renew insurance', _every(1, IntervalUnit.year)),
  Preset('domain', 'Renew a domain', _every(1, IntervalUnit.year)),
  Preset('backup', 'Back up the phone', _every(1, IntervalUnit.month)),
  Preset(
    'water',
    'Drink water',
    _daily,
    measure: const CountMeasure(target: 8, unit: 'glasses'),
  ),
  Preset('read', 'Read', _daily),
  Preset(
    'gym',
    'Go to the gym',
    (_) => const PerPeriodSchedule(times: 3, period: Period.week),
  ),
  Preset('walk', 'Walk', _daily),
  Preset('stretch', 'Stretch', _daily),
];

/// Presets whose name contains [query], case-insensitive. All if empty.
List<Preset> filterPresets(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return presets;
  return presets.where((p) => p.name.toLowerCase().contains(q)).toList();
}

/// Builds a new item from a preset.
Item itemFromPreset(
  Preset preset, {
  required String id,
  required String timezone,
  required String createdBy,
  required DateTime now,
  required LocalDate today,
}) => Item(
  id: id,
  name: preset.name,
  schedule: preset.schedule(today),
  measure: preset.measure,
  timezone: timezone,
  createdBy: createdBy,
  createdAt: now,
  presetId: preset.id,
);
