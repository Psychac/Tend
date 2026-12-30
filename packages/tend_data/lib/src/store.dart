import 'package:tend_domain/tend_domain.dart';

import 'account_move.dart' as accounts;
import 'database.dart';
import 'local_state.dart';
import 'opening.dart';
import 'outbox.dart';
import 'purge.dart' as purge;
import 'reads.dart';
import 'rebase.dart';
import 'scheduled_notifications.dart';
import 'schema.dart';
import 'social.dart';
import 'table_writes.dart';
import 'v01_move.dart';
import 'violation.dart';
import 'write_rules.dart';

/// Stores Tend's data in the local database and enforces the rules the schema
/// cannot (tech spec TX12, TX17, TX23, TX31, TX32).
///
/// It reads and writes the same [TendBackup] the app and the export use, so
/// the app can swap its store without changing a screen. [save] takes the
/// whole next state and applies only what changed, in one transaction:
///
/// - **Append-only tables** (entries, versions, events, overrides): new rows
///   are inserted; an existing row may not change or disappear.
/// - **Pauses** may only have their end set or moved earlier (L4).
/// - **Last-write-wins tables** (items, reminders, categories, tags,
///   settings) are updated in place. An item's structure, zone, creator and
///   creation time are fixed for life (U1, T5), and an item is removed only by
///   [purgeItem].
/// - **Idempotency keys are unique** (E8), and every row must point at
///   something that exists.
///
/// A refused save throws [StorageViolation] and writes nothing.
///
/// This class is the one door to the data; the work is done in focused
/// files: [openStore] (opening), [readBackup] (reading), [rebase] (stale
/// saves), [checkSave] and [AppendRules] (write rules), [applyBackup] (table
/// writers), `account_move.dart`, `purge.dart`, `social.dart` and
/// `scheduled_notifications.dart`.
class TendDataStore {
  TendDataStore(this.db, {required this.newId, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final TendDatabase db;
  final IdGenerator newId;
  final DateTime Function() _clock;

  // ---- Opening and local state -------------------------------------------

  /// Prepares the database: brings its tables up to [tendSchema] (the schema
  /// step), records the data version and device id on first use, and runs any
  /// data migrations (TX21). Refuses data written by a newer app (TX22).
  ///
  /// [v01] gives the rows of a v0.1 database on this phone, or null without
  /// one; they are moved in one transaction right after the schema step,
  /// before the device id is read or made (TX87). Returns what the move did;
  /// a failed move throws, and the next open tries again.
  Future<V01Move> open({Future<V01Rows?> Function()? v01}) =>
      openStore(db, newId: newId, clock: _clock, v01: v01);

  /// The signed-in account, or null while signed out. Changes are recorded
  /// in the outbox only while there is one (TX70).
  Future<String?> account() => localState(accountIdKey);

  /// The unsent changes, oldest first (TX46).
  Future<List<OutboxChange>> outbox() async => [
    for (final row in await db.getAll('SELECT * FROM sync_outbox ORDER BY seq'))
      OutboxChange.fromRow(row),
  ];

  /// Whether anything of [itemId] waits to be uploaded, or was refused
  /// (TX85): before an invite, the server must have the item (9.10).
  Future<bool> unsent(String itemId) async => (await db.getAll(
    'SELECT 1 FROM sync_outbox WHERE item_id = ? LIMIT 1',
    [itemId],
  )).isNotEmpty;

  /// This device's id, which every entry it writes carries.
  Future<String> deviceId() async => (await localState(deviceIdKey))!;

  /// One local-state value, or null.
  Future<String?> localState(String key) => readLocalState(db, key);

  // ---- Reading ------------------------------------------------------------

  /// Everything in the database.
  Future<TendBackup> load() => readBackup(db);

  /// What the phone holds about other people: the received tables (tech
  /// spec 9.2, 9.4), never written here.
  Future<SocialData> loadSocial() => db.transaction(readSocial);

  /// Other people's shared entries (TX71), which a shared item's results
  /// are worked out from too (SC1). Never part of [load], so they are never
  /// saved, exported or uploaded as the person's own.
  Future<List<Entry>> othersEntries() => readOthersEntries(db);

  /// Who is and was on the Shared items, which whose turn it is goes by
  /// (SO3). Received only, like [loadSocial].
  Future<List<ItemMember>> itemMembers() => readItemMembers(db);

  /// Records a cheer the person sends (SO11) and queues it to upload, in
  /// one transaction. Only while signed in: a cheer goes to someone, so it
  /// means nothing on this phone alone. A repeat of the same cheer adds
  /// nothing; the server checks who may send it (TX29a).
  Future<void> addCheer(Cheer cheer) =>
      db.transaction((tx) async => recordCheer(tx, cheer, await _outbox(tx)));

  // ---- Writing ------------------------------------------------------------

  /// Writes a change, all in one transaction (TX31). Throws
  /// [StorageViolation], writing nothing, if it would break a rule (see the
  /// class comment).
  ///
  /// With [base], the state the caller loaded and changed into [next], only
  /// that change is applied to the database as it is now (TX82):
  ///
  /// - rows the caller added are added, and rows it removed are removed
  ///   (where the table allows it);
  /// - in a row the caller changed, only the columns it changed are written,
  ///   so a column changed underneath (by sync, or by a background isolate)
  ///   keeps its new value;
  /// - rows the caller never saw, added since it loaded, are kept.
  ///
  /// The rules are checked on the result. Without [base], the database is
  /// made to hold exactly [next]: for a first fill and for tests.
  Future<void> save(TendBackup next, {TendBackup? base}) =>
      db.transaction((tx) async {
        final current = await readBackup(tx);
        final target = base == null ? next : rebase(current, base, next);
        await checkSave(current, target, clock: _clock);
        await applyBackup(tx, current, target, await _outbox(tx));
      });

  /// Adds [entries] without reading the rest of the data back: the fast path
  /// for a tap (tech spec section 1, under 100 ms). The same rules as [save]
  /// apply to the new rows (TX12, TX17, E4 to E8 and the domain's check),
  /// read from the database only for what they touch. All or none are
  /// written. An entry already stored with the same id and content is
  /// skipped, so a retry is harmless.
  Future<void> appendEntries(Iterable<Entry> entries) =>
      db.transaction((tx) async {
        final out = await _outbox(tx);
        final batch = entries.toList();
        final rules = await AppendRules.start(tx, batch, clock: _clock);
        for (final e in batch) {
          if (await rules.check(e)) {
            await insertRow(tx, 'entries', e.toRow(), out);
          }
        }
      });

  /// The outbox for the transaction [tx], or null while signed out (TX70).
  Future<OutboxWriter?> _outbox(SqlRunner tx) =>
      OutboxWriter.open(tx, txId: newId(), now: _clock());

  // ---- Accounts (9.9, TX49, TX86) -----------------------------------------

  /// Makes this phone's data [accountId]'s, on signing in (9.9, TX49), in
  /// one transaction:
  ///
  /// - with no account yet, every row's person becomes [accountId] (the one
  ///   change append-only rows allow, TX12), the account is recorded, and
  ///   every row is queued to upload, parents first, so a first round sends
  ///   it all. Rows keep their ids, so a second phone of an account that
  ///   already has data adds its own rows and duplicates nothing;
  /// - signed in to [accountId] before (and signed out since), nothing
  ///   changes: sync carries on with what is unsent (TX86);
  /// - holding another account's data, it is refused with [StorageViolation]
  ///   `TX86`, writing nothing: two accounts are never merged. The way out is
  ///   to export, then [erase].
  Future<AccountMove> moveToAccount(String accountId) => db.transaction(
    (tx) => accounts.moveToAccount(tx, accountId, openOutbox: _outbox),
  );

  /// Erases everything this phone holds, its account included, keeping only
  /// the device id and data version: the way out of TX86, after an export.
  /// Unsent changes are lost, so the app asks first.
  Future<void> erase() => db.transaction(accounts.eraseAll);

  // ---- Purge (L3, TX23, TX24) ---------------------------------------------

  /// Deletes an item and everything that belongs to it, in one transaction.
  /// This is the only way history is destroyed (L3). On a shared item only
  /// its creator may purge it. Leaves an audit line with no content (TX24).
  Future<PurgeRecord> purgeItem(String itemId, {required String userId}) =>
      db.transaction(
        (tx) => purge.purgeItem(
          tx,
          itemId,
          userId: userId,
          openOutbox: _outbox,
          clock: _clock,
        ),
      );

  /// Every purge so far, oldest first.
  Future<List<PurgeRecord>> purgeLog() => readPurgeLog(db);

  // ---- Scheduled notifications (TX40) -------------------------------------

  /// What the OS was last told to schedule. The plan is diffed against this,
  /// never against the OS itself.
  Future<List<ScheduledNotification>> scheduledNotifications() =>
      readScheduledNotifications(db);

  /// Records that [remove] were cancelled and [add] were scheduled (a changed
  /// one replaces the old row), in one transaction.
  Future<void> recordScheduled({
    Iterable<ScheduledNotification> add = const [],
    Iterable<ScheduledNotification> remove = const [],
  }) => db.transaction(
    (tx) => recordScheduledNotifications(tx, add: add, remove: remove),
  );
}
