import 'evaluate.dart';
import 'item.dart';
import 'local_date.dart';

/// What a write needs to know about the item it acts on: the item, the
/// version in effect, the period the person can act on, and whether the item
/// is archived. `ItemView` is one; writes depend on this, not on views, so a
/// write never needs a whole screen's worth of derived data.
abstract interface class WriteTarget {
  Item get item;
  ItemVersion get version;

  /// The open period the person can act on, or null if nothing is due now.
  EvaluatedPeriod? get current;

  /// The date the target was built for, in the item's zone.
  LocalDate get today;
  bool get archived;
}
