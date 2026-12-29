import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'period.dart';
import 'track.dart';

/// The days of [view]'s item on which something was done but not all of it,
/// and how much is left: 6 of 8 glasses leaves 2. Only where a day is judged
/// by itself, so not for "3 times a week", and never for a limit.
Map<LocalDate, num> partlyDoneDays(ItemView view) {
  if (mainTrack(view.version)?.target?.comparator == Comparator.atMost) {
    return const {};
  }
  return {
    for (final EvaluatedPeriod(:occurrence, :result) in view.periods)
      if (occurrence.lengthDays == 1 &&
          (result.state == PeriodState.partial ||
              result.state == PeriodState.open) &&
          result.progress > 0 &&
          result.target != null &&
          result.target! > result.progress)
        // To the thousandth, so that 0.3 less 0.1 is 0.2.
        occurrence.periodStart:
            ((result.target! - result.progress) * 1000).round() / 1000,
  };
}
