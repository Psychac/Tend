import 'core.dart';
import 'schedule.dart';

/// What the person picks under "When": a rule, and for "N times a week" the N,
/// which lives in the item's target rather than its schedule (spec S2).
class When with JsonEquality {
  const When(this.rule, {this.times});
  final ScheduleRule rule;
  final int? times;

  @override
  Map<String, Object?> toJson() => {'rule': rule.toJson(), 'times': ?times};

  bool get isQuota => rule is PeriodQuota;
}
