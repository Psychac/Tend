import 'item.dart';
import 'policy.dart';
import 'schedule.dart';

// ---------------------------------------------------------------------------
// Profile (4.3)

/// The behaviour an item has, derived from how it was created and from its
/// current schedule (U1, U2). The person never picks one.
enum Profile { habit, task, recurringTask, chore, routine, goal }

/// What a version turns on: the profile and the two switches it carries
/// (U2, U3). An explicit [Policy.onMiss] or [Policy.trackStreak] overrides
/// the profile's default.
class ProfileInfo {
  const ProfileInfo({
    required this.profile,
    required this.onMiss,
    required this.trackStreak,
    required this.hasPeriods,
  });

  final Profile profile;

  /// `fail` judges a miss as failed or partial; `overdue` only marks it
  /// overdue (U4).
  final OnMiss onMiss;

  /// Whether a streak is kept (K6).
  final bool trackStreak;

  /// False for `AsNeeded` items, which have no periods (HB3).
  final bool hasPeriods;
}

/// Approximate length in days of the period a schedule produces: a day for
/// calendar kinds, the step for `Every` and `AfterCompletion` (a month is 30
/// days, a year 365), and a week or month for a quota. Used for the habit
/// cut-off (U3) and to suggest a grace default (P1).
int approxPeriodDays(ScheduleRule rule) => switch (rule) {
  Every r => r.unit.nominalDays(r.n),
  AfterCompletion r => r.unit.nominalDays(r.n),
  PeriodQuota r => r.period == QuotaPeriod.week ? 7 : 30,
  Weekdays() ||
  MonthDays() ||
  NthWeekday() ||
  YearDates() ||
  SpecificDates() ||
  OneTime() ||
  AsNeeded() ||
  Usage() ||
  Triggered() ||
  AnyOf() => 1,
};

/// Roughly how many days apart the occurrences of [rule] fall. This, not
/// the one-day period, decides habit or task for calendar kinds (U2): "the
/// last day of each month" recurs monthly, so it is a recurring task.
int approxRecurrenceDays(ScheduleRule rule) => switch (rule) {
  Weekdays r => r.days.isEmpty ? 7 : 7 ~/ r.days.length,
  MonthDays r => r.days.isEmpty ? 30 : 30 ~/ r.days.length,
  NthWeekday() => 30,
  YearDates r => r.dates.isEmpty ? 365 : 365 ~/ r.dates.length,
  Every() ||
  SpecificDates() ||
  PeriodQuota() ||
  AfterCompletion() ||
  OneTime() ||
  AsNeeded() ||
  Usage() ||
  Triggered() ||
  AnyOf() => approxPeriodDays(rule),
};

/// Derives the profile and switches of [version] on [item] (4.3).
ProfileInfo profileOf(Item item, ItemVersion version) =>
    profileFor(item.structure, version);

/// [profileOf] for an item of [structure], before the item itself exists.
/// What a miss does for [version] of a [structure] item when the person has
/// not chosen: the profile's default (U2, D1), whatever the version stores.
OnMiss defaultOnMiss(Structure structure, ItemVersion version) => profileFor(
  structure,
  version.copyWith(policy: version.policy.withDerivedBehaviour()),
).onMiss;

ProfileInfo profileFor(Structure structure, ItemVersion version) {
  final policy = version.policy;
  final rule = version.schedule.rule;

  Profile profile;
  if (structure == Structure.routine) {
    profile = Profile.routine;
  } else if (structure == Structure.goal) {
    profile = Profile.goal;
  } else if (policy.behaviour != Behaviour.build) {
    profile = Profile.habit;
  } else {
    profile = switch (rule) {
      OneTime() => Profile.task,
      AfterCompletion() || Usage() || Triggered() || AnyOf() => Profile.chore,
      PeriodQuota() || AsNeeded() => Profile.habit,
      Every() ||
      Weekdays() ||
      MonthDays() ||
      NthWeekday() ||
      YearDates() ||
      SpecificDates() =>
        approxRecurrenceDays(rule) <= policy.habitMaxPeriodDays
            ? Profile.habit
            : Profile.recurringTask,
    };
  }

  final habitLike = profile == Profile.habit || profile == Profile.routine;
  final hasPeriods = rule is! AsNeeded;
  // U3, P3, CH1: a one-off, a chore and "Just log" always wait, and never
  // keep a streak (TK2, CH6); a stored `onMiss: fail` or `trackStreak: true`
  // (from a preset or an import) never changes that.
  final waits = alwaysWaits(rule);
  return ProfileInfo(
    profile: profile,
    onMiss: waits
        ? OnMiss.overdue
        : policy.onMiss ?? (habitLike ? OnMiss.fail : OnMiss.overdue),
    trackStreak:
        !waits &&
        (policy.trackStreak ??
            (habitLike &&
                hasPeriods &&
                policy.behaviour != Behaviour.avoidCounter)),
    hasPeriods: hasPeriods,
  );
}

/// Whether an item on [rule] always waits until it is done, so a miss never
/// fails it and it keeps no streak (U3, P3, CH1, TK2, CH6): a one-off, a
/// chore and "Just log". A stored `onMiss: fail` or `trackStreak: true`
/// (from a preset or an import) never changes that.
bool alwaysWaits(ScheduleRule rule) => switch (rule) {
  OneTime() ||
  AfterCompletion() ||
  Usage() ||
  Triggered() ||
  AnyOf() ||
  AsNeeded() => true,
  Every() ||
  Weekdays() ||
  MonthDays() ||
  NthWeekday() ||
  YearDates() ||
  SpecificDates() ||
  PeriodQuota() => false,
};
