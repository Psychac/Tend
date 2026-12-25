import 'core.dart';

/// How an item's misses and limits are treated (7.1).
enum Behaviour { build, avoidCounter, avoidLimit }

/// What a partly met period does to a streak (K3).
enum PartialPolicy { neutral, miss, done }

/// Whether slots are only planning data or each need meeting (S8).
enum SlotEvaluation { total, perSlot }

/// What happens to a limit period the person did not confirm (7.3).
enum LimitResolution { confirm, auto }

/// How a miss is judged (U3, U4): `fail` uses period evaluation, `overdue`
/// only marks it overdue.
enum OnMiss { fail, overdue }

/// What overdue severity is measured in (S4a).
enum SeverityBasis { daysLate, occurrences }

/// Whether days in a pause count as days late (L2b): `waits` leaves them
/// out, `keepsDeadline` counts from the real due date. Either way a pause
/// hides the item while it lasts.
enum PauseLateness { waits, keepsDeadline }

/// Everything in an item version that changes how a period is judged
/// (4.6). Changing any of it is a new version, never a rewrite (V1).
///
/// Null means "derive it": [graceDays] from the period length (P1),
/// [onMiss] and [trackStreak] from the profile (U2).
class Policy with JsonEquality {
  const Policy({
    this.behaviour = Behaviour.build,
    this.partialPolicy = PartialPolicy.neutral,
    this.graceDays,
    this.missTolerance = 1,
    this.slotEvaluation = SlotEvaluation.total,
    this.limitResolution = LimitResolution.confirm,
    this.minimumWeight = 0.5,
    this.strengthHalfLife,
    this.habitMaxPeriodDays = 7,
    this.onMiss,
    this.trackStreak,
    this.severityBasis = SeverityBasis.daysLate,
    this.severityThresholds = const [1, 3, 7, 14],
    this.pauseLateness = PauseLateness.waits,
  });

  final Behaviour behaviour;
  final PartialPolicy partialPolicy;

  /// Days after a period ends that it can still be met (P1).
  final int? graceDays;

  /// Misses in a row a streak survives (K4). 1 is "never miss twice".
  final int missTolerance;
  final SlotEvaluation slotEvaluation;
  final LimitResolution limitResolution;

  /// Weight of a minimum-level period in strength (MV3). Used from v2.
  final double minimumWeight;

  /// Half-life of habit strength in periods (H2); null uses the default.
  /// Strength is not shown in v0.1.
  final int? strengthHalfLife;

  /// Longest calendar period that still counts as a habit (U3).
  final int habitMaxPeriodDays;
  final OnMiss? onMiss;
  final bool? trackStreak;
  final SeverityBasis severityBasis;

  /// Four thresholds for mild, elevated, high and critical (S4a).
  final List<int> severityThresholds;

  /// Whether paused days count as days late (L2b).
  final PauseLateness pauseLateness;

  /// A copy with the given fields changed. The fields where null means
  /// "derive it" take a function, so `graceDays: () => null` clears one.
  Policy copyWith({
    Behaviour? behaviour,
    PartialPolicy? partialPolicy,
    int? Function()? graceDays,
    int? missTolerance,
    SlotEvaluation? slotEvaluation,
    LimitResolution? limitResolution,
    double? minimumWeight,
    int? Function()? strengthHalfLife,
    int? habitMaxPeriodDays,
    OnMiss? Function()? onMiss,
    bool? Function()? trackStreak,
    SeverityBasis? severityBasis,
    List<int>? severityThresholds,
    PauseLateness? pauseLateness,
  }) => Policy(
    behaviour: behaviour ?? this.behaviour,
    partialPolicy: partialPolicy ?? this.partialPolicy,
    graceDays: graceDays == null ? this.graceDays : graceDays(),
    missTolerance: missTolerance ?? this.missTolerance,
    slotEvaluation: slotEvaluation ?? this.slotEvaluation,
    limitResolution: limitResolution ?? this.limitResolution,
    minimumWeight: minimumWeight ?? this.minimumWeight,
    strengthHalfLife: strengthHalfLife == null
        ? this.strengthHalfLife
        : strengthHalfLife(),
    habitMaxPeriodDays: habitMaxPeriodDays ?? this.habitMaxPeriodDays,
    onMiss: onMiss == null ? this.onMiss : onMiss(),
    trackStreak: trackStreak == null ? this.trackStreak : trackStreak(),
    severityBasis: severityBasis ?? this.severityBasis,
    severityThresholds: severityThresholds ?? this.severityThresholds,
    pauseLateness: pauseLateness ?? this.pauseLateness,
  );

  /// This policy with [onMiss] and [trackStreak] left to the profile (U2).
  Policy withDerivedBehaviour() =>
      copyWith(onMiss: () => null, trackStreak: () => null);

  /// The defaults, written once in the constructor; [Policy.fromJson] fills
  /// missing keys from them.
  static const defaults = Policy();

  factory Policy.fromJson(Map<String, Object?> json) {
    const d = defaults;
    T pick<T extends Enum>(
      List<T> values,
      String key,
      T fallback,
      String what,
    ) => json[key] == null ? fallback : enumByName(values, json[key], what);
    return Policy(
      behaviour: pick(Behaviour.values, 'behaviour', d.behaviour, 'behaviour'),
      partialPolicy: pick(
        PartialPolicy.values,
        'partialPolicy',
        d.partialPolicy,
        'partial policy',
      ),
      graceDays: json['graceDays'] as int?,
      missTolerance: json['missTolerance'] as int? ?? d.missTolerance,
      slotEvaluation: pick(
        SlotEvaluation.values,
        'slotEvaluation',
        d.slotEvaluation,
        'slot evaluation',
      ),
      limitResolution: pick(
        LimitResolution.values,
        'limitResolution',
        d.limitResolution,
        'limit resolution',
      ),
      minimumWeight:
          (json['minimumWeight'] as num?)?.toDouble() ?? d.minimumWeight,
      strengthHalfLife: json['strengthHalfLife'] as int?,
      habitMaxPeriodDays:
          json['habitMaxPeriodDays'] as int? ?? d.habitMaxPeriodDays,
      onMiss: json['onMiss'] == null
          ? null
          : enumByName(OnMiss.values, json['onMiss'], 'on miss'),
      trackStreak: json['trackStreak'] as bool?,
      severityBasis: pick(
        SeverityBasis.values,
        'severityBasis',
        d.severityBasis,
        'severity basis',
      ),
      severityThresholds: switch (json['severityThresholds']) {
        null => d.severityThresholds,
        final list => [for (final t in list as List<Object?>) t as int],
      },
      pauseLateness: pick(
        PauseLateness.values,
        'pauseLateness',
        d.pauseLateness,
        'pause lateness',
      ),
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'behaviour': behaviour.name,
    'partialPolicy': partialPolicy.name,
    if (graceDays != null) 'graceDays': graceDays,
    'missTolerance': missTolerance,
    'slotEvaluation': slotEvaluation.name,
    'limitResolution': limitResolution.name,
    'minimumWeight': minimumWeight,
    if (strengthHalfLife != null) 'strengthHalfLife': strengthHalfLife,
    'habitMaxPeriodDays': habitMaxPeriodDays,
    if (onMiss != null) 'onMiss': onMiss!.name,
    if (trackStreak != null) 'trackStreak': trackStreak,
    'severityBasis': severityBasis.name,
    'severityThresholds': severityThresholds,
    'pauseLateness': pauseLateness.name,
  };
}
