/// A write the storage layer refused because it would break a rule the schema
/// cannot enforce itself (tech spec TX17): an append-only row changed or
/// removed, a duplicate idempotency key, a row pointing at something that does
/// not exist, or an invalid definition.
///
/// Nothing is written when this is thrown: the whole save is rolled back.
class StorageViolation implements Exception {
  const StorageViolation(this.rule, this.message);

  /// The rule it comes from, such as `TX12` or `E8`.
  final String rule;
  final String message;

  @override
  String toString() => 'StorageViolation([$rule] $message)';
}
