import 'dart:convert';

import 'database.dart';
import 'local_state.dart';
import 'sync_server.dart';

/// The sync lease in `local_state` (TX84). Isolates share the database, so
/// only the isolate holding the lease runs a round; one that finds it held
/// leaves a request for the holder to run again.
class SyncLease {
  SyncLease(
    this.db, {
    required this.owner,
    required this.leaseFor,
    required this._clock,
  });

  final TendDatabase db;

  /// Names this isolate in the lease.
  final String owner;

  /// How long a lease lasts without being renewed.
  final Duration leaseFor;
  final DateTime Function() _clock;

  static const key = 'sync_lease';
  static const requestedKey = 'sync_requested';

  /// Takes the lease, unless another isolate holds one that has not run
  /// out: then leaves a request for it and returns false.
  Future<bool> take() => db.transaction((tx) async {
    final now = _clock().toUtc();
    final held = await readLocalState(tx, key);
    if (held != null) {
      final lease = jsonDecode(held) as Map<String, Object?>;
      final until = DateTime.parse(lease['until'] as String);
      if (lease['owner'] != owner && until.isAfter(now)) {
        await writeLocalState(tx, requestedKey, '1');
        return false;
      }
    }
    await _write(tx, now);
    await deleteLocalState(tx, requestedKey);
    _took = true;
    return true;
  });

  /// This isolate took the lease and has not released it.
  bool _took = false;

  Future<void> _write(SqlRunner tx, DateTime now) => writeLocalState(
    tx,
    key,
    jsonEncode({'owner': owner, 'until': now.add(leaseFor).toIso8601String()}),
  );

  /// Keeps the lease for another [leaseFor] (each page, TX84). If another
  /// isolate holds it now (this round outlived its lease and was taken
  /// over), throws a transient [SyncError] instead, rolling back the
  /// transaction it is in, so two isolates never push at once (QS23).
  Future<void> renew(SqlRunner tx) async {
    if (!await holds(tx)) throw _lost;
    await _write(tx, _clock().toUtc());
  }

  /// [renew] in a transaction of its own.
  Future<void> renewNow() => db.transaction(renew);

  static const _lost = SyncError.transient(
    'the sync lease was taken over by another isolate',
  );

  /// Whether no other isolate holds the lease: this one does, or it is
  /// free (released, so nobody else is running). Gone while this isolate
  /// had taken it means the phone was erased meanwhile: lost, so the round
  /// writes nothing back into the erased database (QS83).
  Future<bool> holds(SqlRunner tx) async {
    final held = await readLocalState(tx, key);
    if (held == null) return !_took;
    return (jsonDecode(held) as Map)['owner'] == owner;
  }

  /// Gives the lease up, if this isolate still holds it.
  Future<void> release() => db.transaction((tx) async {
    _took = false;
    final held = await readLocalState(tx, key);
    if (held != null && (jsonDecode(held) as Map)['owner'] == owner) {
      await deleteLocalState(tx, key);
    }
  });

  /// Whether another isolate asked for a round while this one ran; clears
  /// the request and renews the lease. Taken over meanwhile: the request
  /// stays for the new holder.
  Future<bool> takeRequest() => db.transaction((tx) async {
    final asked = await readLocalState(tx, requestedKey) != null;
    if (!asked || !await holds(tx)) return false;
    await deleteLocalState(tx, requestedKey);
    await renew(tx);
    return true;
  });
}
