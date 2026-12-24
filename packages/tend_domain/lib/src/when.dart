import 'schedule.dart';
import 'sentence.dart';

/// What the person picks under "When": a rule, and for "N times a week" the N,
/// which lives in the item's target rather than its schedule (spec S2).
class When {
  const When(this.rule, {this.times});
  final ScheduleRule rule;
  final int? times;

  /// Plain words for the pick: "Every week on Tuesday", "3 times a week".
  String get sentence {
    final r = rule;
    if (r is PeriodQuota && times != null) {
      return quotaSentence(r.period, times!);
    }
    return scheduleSentence(Schedule(r));
  }

  bool get isQuota => rule is PeriodQuota;
}
