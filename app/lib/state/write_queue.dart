import 'package:tend_domain/tend_domain.dart';

import '../data/store.dart';

/// Saves the controller's changes to the [TendStore], one after another in
/// the order they were made, and keeps what a failed save left unsaved so
/// the next save sends it again.
class WriteQueue {
  WriteQueue(this.store, {required this.onFailedChanged});

  final TendStore store;

  /// Called when [failed] changes, so the screens can show or hide the
  /// "not saved" notice.
  final void Function() onFailedChanged;

  /// True when the last write to storage failed.
  bool get failed => _failed;
  bool _failed = false;

  /// After a failed save: the state the store last held for sure. The next
  /// save sends the whole change from there, so nothing that failed is
  /// lost. Null while every change is saved.
  TendBackup? _unsavedFrom;

  /// The writes under way, one after another, in the order they were made.
  Future<void> _writing = Future.value();

  /// Reads the store once the writes already under way are done, so it sees
  /// them. Later writes wait for the read.
  Future<TendBackup> read() {
    final reading = _writing.then((_) => store.load());
    _writing = reading.then((_) {}, onError: (_) {});
    return reading;
  }

  /// Purges an item once the writes already under way are done. Unlike a
  /// save, a failure is the caller's to show: nothing is kept to try again.
  Future<void> purge(String itemId, {required String userId}) {
    final purging = _writing.then(
      (_) => store.purgeItem(itemId, userId: userId),
    );
    _writing = purging.then((_) {}, onError: (_) {});
    return purging;
  }

  /// Forgets what a failed save left unsaved: what was on screen was just
  /// replaced by what is stored, so there is no failure left to show
  /// (QS28).
  void dropUnsaved() {
    _unsavedFrom = null;
    if (_failed) {
      _failed = false;
      onFailedChanged();
    }
  }

  /// Writes the change from [from] to [data] (tech spec TX82): the store
  /// applies just that change, so rows it gained meanwhile (a reminder's
  /// Done from a background isolate; sync later) are kept. With
  /// [onlyEntries], just those new entries are added. After a failed save,
  /// the change since the last good one is sent instead.
  Future<void> write(
    TendBackup data, {
    required TendBackup from,
    List<Entry>? onlyEntries,
  }) {
    final done = _writing.then((_) => _writeNow(data, from, onlyEntries));
    _writing = done;
    return done;
  }

  Future<void> _writeNow(
    TendBackup data,
    TendBackup from,
    List<Entry>? onlyEntries,
  ) async {
    final base = _unsavedFrom ?? from;
    try {
      if (onlyEntries != null && _unsavedFrom == null) {
        if (onlyEntries.isNotEmpty) {
          await store.appendEntries(onlyEntries, data);
        }
      } else {
        await store.save(data, base: base);
      }
      _unsavedFrom = null;
      if (_failed) {
        _failed = false;
        onFailedChanged();
      }
    } catch (_) {
      _unsavedFrom = base;
      _failed = true;
      onFailedChanged();
    }
  }
}
