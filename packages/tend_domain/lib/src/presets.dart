import 'local_date.dart';
import 'policy.dart';
import 'schedule.dart';
import 'track.dart';

/// What a preset fills in for a new item (11.2, PR1): a schedule, tracks and
/// the few policy switches that make it behave as people expect.
class PresetDefinition {
  const PresetDefinition({
    required this.schedule,
    required this.tracks,
    this.policy = const Policy(),
  });

  final Schedule schedule;
  final List<Track> tracks;
  final Policy policy;
}

/// A ready-made item. Data, kept in one file so the list is easy to edit.
class Preset {
  const Preset(
    this.id,
    this.name,
    this._make, {
    required this.colour,
    required this.icon,
  });

  final String id;
  final String name;

  /// The colour and icon a new item from this preset starts with (AP2).
  final String colour;
  final String icon;
  final PresetDefinition Function(LocalDate today) _make;

  PresetDefinition definition(LocalDate today) => _make(today);
}

PresetDefinition Function(LocalDate) _every(
  int n,
  EveryUnit unit, {
  Policy policy = const Policy(),
}) =>
    (today) => PresetDefinition(
      schedule: Schedule(Every(n, unit, today)),
      tracks: [Track.check()],
      policy: policy,
    );

PresetDefinition Function(LocalDate) _afterDone(int n, EveryUnit unit) =>
    (_) => PresetDefinition(
      schedule: Schedule(AfterCompletion(n, unit)),
      tracks: [Track.check()],
    );

PresetDefinition _daily(LocalDate today) => PresetDefinition(
  schedule: Schedule(Every(1, EveryUnit.day, today)),
  tracks: [Track.check()],
);

/// A weekly chore that is overdue when missed, not failed, with no streak
/// (U3: "Change bedsheets weekly" is a habit by the default rule, and its
/// preset sets `onMiss: overdue`).
const _choreLike = Policy(onMiss: OnMiss.overdue, trackStreak: false);

final presets = <Preset>[
  Preset(
    'bedsheets',
    'Change bedsheets',
    _afterDone(2, EveryUnit.week),
    colour: 'amber',
    icon: 'bed',
  ),
  Preset(
    'fridge',
    'Clean the fridge',
    _afterDone(1, EveryUnit.month),
    colour: 'blue',
    icon: 'fridge',
  ),
  Preset(
    'kettle',
    'Descale the kettle',
    _afterDone(2, EveryUnit.month),
    colour: 'amber',
    icon: 'kettle',
  ),
  Preset(
    'plants',
    'Water plants',
    _afterDone(3, EveryUnit.day),
    colour: 'teal',
    icon: 'plant',
  ),
  Preset(
    'trash',
    'Take out the trash',
    (_) => PresetDefinition(
      schedule: const Schedule(Weekdays({DateTime.monday, DateTime.thursday})),
      tracks: [Track.check()],
      policy: _choreLike,
    ),
    colour: 'teal',
    icon: 'bin',
  ),
  Preset(
    'vacuum',
    'Vacuum',
    _every(1, EveryUnit.week, policy: _choreLike),
    colour: 'violet',
    icon: 'vacuum',
  ),
  Preset(
    'bathroom',
    'Clean the bathroom',
    _every(1, EveryUnit.week, policy: _choreLike),
    colour: 'blue',
    icon: 'bath',
  ),
  Preset(
    'ac-filter',
    'Clean the AC filter',
    _every(3, EveryUnit.month),
    colour: 'amber',
    icon: 'aircon',
  ),
  Preset(
    'purifier',
    'Water purifier filter',
    _every(6, EveryUnit.month),
    colour: 'teal',
    icon: 'filter',
  ),
  Preset(
    'wash-car',
    'Wash the car',
    _every(2, EveryUnit.week),
    colour: 'blue',
    icon: 'car',
  ),
  Preset(
    'car-service',
    'Car service',
    _every(12, EveryUnit.month),
    colour: 'teal',
    icon: 'service',
  ),
  Preset(
    'electricity',
    'Pay electricity bill',
    _every(1, EveryUnit.month),
    colour: 'coral',
    icon: 'power',
  ),
  Preset(
    'insurance',
    'Renew insurance',
    _every(1, EveryUnit.year),
    colour: 'coral',
    icon: 'shield',
  ),
  Preset(
    'domain',
    'Renew a domain',
    _every(1, EveryUnit.year),
    colour: 'violet',
    icon: 'web',
  ),
  Preset(
    'backup',
    'Back up the phone',
    _every(1, EveryUnit.month),
    colour: 'blue',
    icon: 'backup',
  ),
  Preset(
    'water',
    'Drink water',
    (today) => PresetDefinition(
      schedule: Schedule(Every(1, EveryUnit.day, today)),
      tracks: [
        const Track(
          id: 'main',
          measurement: Measurement(
            MeasureType.quantity,
            unit: 'glasses',
            step: 1,
          ),
          target: Target(Comparator.atLeast, 8),
          inputMethod: InputMethod.increment,
        ),
      ],
    ),
    colour: 'blue',
    icon: 'drop',
  ),
  const Preset('read', 'Read', _daily, colour: 'green', icon: 'book'),
  Preset(
    'gym',
    'Go to the gym',
    (_) => const PresetDefinition(
      schedule: Schedule(PeriodQuota(QuotaPeriod.week)),
      tracks: [
        // Three different days (G2, worked example 16): a second tap on the
        // same day does not count again.
        Track(
          id: 'main',
          measurement: Measurement(MeasureType.count, step: 1),
          target: Target(
            Comparator.atLeast,
            3,
            aggregation: Aggregation.distinctDays,
          ),
          inputMethod: InputMethod.increment,
        ),
      ],
    ),
    colour: 'violet',
    icon: 'gym',
  ),
  const Preset('walk', 'Walk', _daily, colour: 'amber', icon: 'walk'),
  const Preset('stretch', 'Stretch', _daily, colour: 'teal', icon: 'stretch'),
  const Preset('vitamins', 'Vitamins', _daily, colour: 'rose', icon: 'pill'),
  Preset(
    'call-parent',
    'Call a parent',
    (_) => PresetDefinition(
      schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
      tracks: [Track.check()],
    ),
    colour: 'coral',
    icon: 'phone',
  ),
  Preset(
    'birthday',
    'Birthdays',
    _every(1, EveryUnit.year),
    colour: 'rose',
    icon: 'cake',
  ),
];

/// The preset with [id], or null for none or an unknown id.
Preset? presetById(String? id) {
  if (id == null) return null;
  for (final p in presets) {
    if (p.id == id) return p;
  }
  return null;
}

/// Presets whose name contains [query], case-insensitive. All if empty.
List<Preset> filterPresets(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return presets;
  return presets.where((p) => p.name.toLowerCase().contains(q)).toList();
}
