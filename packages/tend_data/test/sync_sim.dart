import 'dart:math';

import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:test/test.dart';

import 'sqlite_database.dart';
import 'support/fixtures.dart' show nid, t0;

/// The sync simulation harness (TX62): phones with real SQLite databases and
/// [SyncEngine]s, talking to one [FakeSyncServer] over a network that can
/// partition, drop, duplicate and delay calls, and phones that can be killed
/// in the middle of a round.

/// How often each fault happens on one call, from 0 to 1.
class Faults {
  const Faults({
    this.dropRequest = 0,
    this.dropResponse = 0,
    this.duplicate = 0,
    this.delay = 0,
  });

  /// The call never reaches the server.
  final double dropRequest;

  /// The server does the work, but the phone hears nothing back.
  final double dropResponse;

  /// The call arrives twice.
  final double duplicate;

  /// The push stays open on the server and commits later, after pushes
  /// made since: the phone times out meanwhile. Reorders pushes (TX78).
  final double delay;

  static const none = Faults();
  static const chaos = Faults(
    dropRequest: 0.1,
    dropResponse: 0.1,
    duplicate: 0.1,
    delay: 0.1,
  );

  @override
  String toString() => this == none ? 'no faults' : 'faults';
}

/// The phone was killed: its process is gone mid-round.
class Killed implements Exception {
  const Killed();
  @override
  String toString() => 'Killed';
}

/// The person on a phone that has not signed in yet (as the app writes).
const localUser = 'local';

/// The world: one server, the clock, the network, the phones.
class World {
  World({int seed = 1, this.faults = Faults.none, this.pageSize = 1000})
    : random = Random(seed);

  DateTime _now = t0;
  DateTime get now => _now;

  final Random random;
  final int pageSize;
  late final server = FakeSyncServer(pageSize: pageSize, clock: () => _now);
  Faults faults;

  /// Pushes left open on the server by [Faults.delay].
  final held = <HeldPush>[];
  final phones = <SimPhone>[];
  int _names = 0;

  void advance(Duration d) => _now = _now.add(d);

  bool chance(double p) => p > 0 && random.nextDouble() < p;

  /// A phone of [uid]; with [signedIn] false, one used alone until it
  /// signs in with [SimPhone.signIn] (9.9).
  Future<SimPhone> phone(String uid, {bool signedIn = true}) async {
    final p = await SimPhone._open(
      this,
      uid,
      'phone${++_names}',
      signedIn: signedIn,
    );
    phones.add(p);
    return p;
  }

  /// Commits one held push, if any, in random order.
  void commitOneHeld() {
    if (held.isEmpty) return;
    final h = held.removeAt(random.nextInt(held.length));
    try {
      h.commit();
    } on SyncError {
      // Refused: the phone still has it and will hear so itself.
    }
  }

  /// Heals the network, commits every held push and syncs every phone until
  /// nothing moves. Fails if it never settles.
  Future<void> settle() async {
    faults = Faults.none;
    for (final p in phones) {
      p.net.partitioned = false;
    }
    while (held.isNotEmpty) {
      commitOneHeld();
    }
    for (var pass = 0; pass < 10; pass++) {
      var moved = 0;
      for (final p in phones) {
        advance(const Duration(seconds: 1));
        final r = await p.sync();
        moved += r.pushed + r.pulled;
        if (r.retryAfter != null) moved++;
      }
      if (moved == 0) return;
    }
    fail('sync never settled');
  }
}

/// The network between one phone and the server.
class SimNet implements SyncServer {
  SimNet(this.world, this.uid) : _inner = world.server.as(uid);

  final World world;
  final String uid;
  final SyncServer _inner;
  bool partitioned = false;

  /// Runs once, at the next pull: a write made by another isolate while a
  /// round is under way, between its push and its pull.
  Future<void> Function()? beforePull;

  Faults get _f => world.faults;

  @override
  Future<void> push(List<PushChange> changes) async {
    if (partitioned || world.chance(_f.dropRequest)) {
      throw const SyncError.transient('no network');
    }
    if (world.chance(_f.delay)) {
      world.held.add(world.server.hold(uid, changes));
      throw const SyncError.transient('timed out');
    }
    await _inner.push(changes);
    if (world.chance(_f.duplicate)) await _inner.push(changes);
    if (world.chance(_f.dropResponse)) {
      throw const SyncError.transient('connection reset');
    }
  }

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) async {
    final hook = beforePull;
    beforePull = null;
    await hook?.call();
    if (partitioned || world.chance(_f.dropRequest)) {
      throw const SyncError.transient('no network');
    }
    var page = await _inner.pull(cursor, limit: limit);
    if (world.chance(_f.duplicate)) {
      page = await _inner.pull(cursor, limit: limit);
    }
    if (world.chance(_f.dropResponse)) {
      throw const SyncError.transient('connection reset');
    }
    return page;
  }
}

/// A database that can be killed: from the chosen statement on, every call
/// throws [Killed], and the open transaction rolls back as SQLite's journal
/// would on a real crash.
class KillableDatabase implements TendDatabase {
  KillableDatabase(this._inner);

  final TendDatabase _inner;
  bool dead = false;
  int? _countdown;
  bool Function(String sql, List<Object?> args)? _at;

  /// Kills the process at the [n]th statement from now.
  void killAfter(int n) => _countdown = n;

  /// Takes back [killAfter] and [killAt].
  void disarm() {
    _countdown = null;
    _at = null;
  }

  /// Kills the process at the first statement [at] matches.
  void killAt(bool Function(String sql, List<Object?> args) at) => _at = at;

  void _check(String sql, List<Object?> args) {
    if (dead) throw const Killed();
    final c = _countdown;
    if (c != null) {
      if (c <= 0) {
        dead = true;
        throw const Killed();
      }
      _countdown = c - 1;
    }
    if (_at?.call(sql, args) ?? false) {
      dead = true;
      throw const Killed();
    }
  }

  @override
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) {
    _check(sql, parameters);
    return _inner.getAll(sql, parameters);
  }

  @override
  Future<void> execute(String sql, [List<Object?> parameters = const []]) {
    _check(sql, parameters);
    return _inner.execute(sql, parameters);
  }

  @override
  Future<T> transaction<T>(Future<T> Function(SqlRunner tx) body) {
    _check('BEGIN', const []);
    return _inner.transaction((tx) => body(_KillableRunner(this, tx)));
  }
}

class _KillableRunner implements SqlRunner {
  _KillableRunner(this._db, this._tx);
  final KillableDatabase _db;
  final SqlRunner _tx;

  @override
  Future<List<Map<String, Object?>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) {
    _db._check(sql, parameters);
    return _tx.getAll(sql, parameters);
  }

  @override
  Future<void> execute(String sql, [List<Object?> parameters = const []]) {
    _db._check(sql, parameters);
    return _tx.execute(sql, parameters);
  }
}

/// One phone of the account [uid]: its database, store, network and engine.
/// The store writes as the person does; the engine syncs, and dies when the
/// phone is killed.
class SimPhone {
  SimPhone._(this.world, this.uid, this.name, this.db, this.store)
    : net = SimNet(world, uid);

  static Future<SimPhone> _open(
    World world,
    String uid,
    String name, {
    bool signedIn = true,
  }) async {
    final db = SqliteTestDatabase();
    final store = TendDataStore(db, newId: nid, clock: () => world.now);
    await store.open();
    if (signedIn) await store.moveToAccount(uid);
    final p = SimPhone._(world, uid, name, db, store);
    p._start();
    return p;
  }

  final World world;
  final String uid;
  final String name;
  final SqliteTestDatabase db;
  final TendDataStore store;
  final SimNet net;
  late KillableDatabase killable;
  late SyncEngine engine;
  int _lives = 0;

  void _start() {
    killable = KillableDatabase(db);
    engine = SyncEngine(
      killable,
      net,
      owner: '$name.${_lives++}',
      clock: () => world.now,
    );
  }

  /// The person as this phone writes them: the account once signed in,
  /// `local` before (9.9).
  Future<String> me() async => await store.account() ?? localUser;

  /// Signs in to [uid]: the local-to-account move (TX49).
  Future<AccountMove> signIn() => store.moveToAccount(uid);

  /// A sync round. A killed phone restarts, as the app would on its next
  /// launch; its old lease runs out first (TX84). The engine never throws
  /// (QS22), so the kill is read from the database, not caught.
  Future<SyncResult> sync() async {
    final result = await engine.sync();
    if (!killable.dead) return result;
    restart();
    return SyncResult(engine.status, retryAfter: Duration.zero);
  }

  void restart() {
    world.advance(const Duration(minutes: 2));
    _start();
  }

  Future<String> deviceId() => store.deviceId();

  Future<List<String>> ids(String table) async => [
    for (final r in await db.getAll('SELECT id FROM $table ORDER BY id'))
      r['id'] as String,
  ];

  Future<List<Map<String, Object?>>> rows(String table) =>
      db.getAll('SELECT * FROM $table ORDER BY id');

  /// Every row this phone holds from or for the server: synced and
  /// received tables, by table.
  Future<Map<String, List<Map<String, Object?>>>> snapshot() async => {
    for (final t in tendSchema.tables)
      if (t.kind != TableKind.localOnly) t.name: await rows(t.name),
  };

  @override
  String toString() => '$name($uid)';
}

/// Checks what every settled world must hold: nothing waits to be sent, and
/// each phone holds exactly what a new phone of the same account pulls.
Future<void> expectConverged(World w) async {
  for (final p in [...w.phones]) {
    final out = await p.store.outbox();
    expect(
      [for (final c in out) '$c ${c.state.name} ${c.attempts} ${c.lastError}'],
      isEmpty,
      reason: '$p outbox',
    );
  }
  final accounts = {for (final p in w.phones) p.uid};
  for (final uid in accounts) {
    final faults = w.faults;
    w.faults = Faults.none;
    final fresh = await SimPhone._open(w, uid, 'fresh-$uid');
    await fresh.sync();
    w.faults = faults;
    final want = await fresh.snapshot();
    for (final p in w.phones.where((p) => p.uid == uid)) {
      final have = await p.snapshot();
      for (final table in want.keys) {
        expect(have[table], want[table], reason: '$p $table');
      }
      await p.store.load(); // still loads: no broken references
    }
  }
}
