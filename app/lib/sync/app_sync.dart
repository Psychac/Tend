import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import '../data/sqlite_store.dart';
import '../data/store.dart';
import '../platform/config.dart';
import 'account.dart';
import 'supabase_sync_server.dart';
import 'sync_scheduler.dart';

/// A store that says when it wrote, so a write can start a sync round
/// (9.6). Everything else passes through.
class WriteWatchingStore implements TendStore {
  WriteWatchingStore(this.inner);

  final TendStore inner;

  /// Called after each write that succeeded.
  void Function()? onWrite;

  @override
  Future<TendBackup> load() => inner.load();

  @override
  Future<String?> deviceId() => inner.deviceId();

  @override
  Future<List<Entry>> othersEntries() => inner.othersEntries();

  @override
  Future<List<ItemMember>> itemMembers() => inner.itemMembers();

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    await inner.save(data, base: base);
    onWrite?.call();
  }

  @override
  Future<void> appendEntries(List<Entry> entries, TendBackup next) async {
    await inner.appendEntries(entries, next);
    onWrite?.call();
  }

  @override
  Future<void> purgeItem(String itemId, {required String userId}) async {
    await inner.purgeItem(itemId, userId: userId);
    onWrite?.call();
  }

  @override
  Future<List<ScheduledNotification>> scheduled() => inner.scheduled();

  @override
  Future<void> recordScheduled({
    Iterable<ScheduledNotification> add = const [],
    Iterable<ScheduledNotification> remove = const [],
  }) => inner.recordScheduled(add: add, remove: remove);
}

/// The engine for one isolate (9.6, TX84): the server from [config], the
/// session from secure storage, refreshed under the lease (9.9). [label]
/// names the isolate in the lease.
({Account account, SyncEngine engine}) syncEngineFor(
  TendConfig config,
  SqliteStore store, {
  required String label,
}) {
  final account = Account.forConfig(config, const SecureSessionStore());
  final engine = SyncEngine(
    store.database,
    SupabaseSyncServer(account.client),
    owner: '$label-${const Uuid().v4()}',
    beforeRound: account.ready,
    // Until the local error log exists (TX55), diagnostics go to the
    // debug console; they carry no content.
    onDiagnostic: debugPrint,
  );
  return (account: account, engine: engine);
}

/// One sync round with no screen (a background task or a push), then the
/// engine and its client are let go (QS81).
Future<SyncResult> syncOnce(
  TendConfig config,
  SqliteStore store, {
  required String label,
  required void Function(String step) trace,
}) async {
  final (:account, :engine) = syncEngineFor(config, store, label: label);
  try {
    final result = await engine.sync();
    trace(
      'sync ${result.skipped ? 'skipped: the lease is held' : result.status.state.name}, '
      'pushed ${result.pushed}, pulled ${result.pulled}',
    );
    return result;
  } finally {
    await engine.dispose();
    await account.client.dispose();
  }
}

/// Sync while the app is open: the engine and its scheduler, fed by the
/// app's lifecycle, the network and local writes (9.6). FCM nudges (TX45)
/// come later.
class AppSync {
  /// The parts, not started: [start] makes them and starts them.
  @visibleForTesting
  AppSync(this.account, this.engine, this.scheduler);

  final Account account;
  final SyncEngine engine;
  final SyncScheduler scheduler;
  AppLifecycleListener? _lifecycle;
  StreamSubscription<List<ConnectivityResult>>? _network;

  /// Starts sync, or returns null when the build has no server (TX63).
  /// [reload] is called when rows may have changed underneath the app.
  static AppSync? start({
    required TendConfig config,
    required SqliteStore store,
    required WriteWatchingStore watched,
    required void Function() reload,
  }) {
    if (!config.hasServer) return null;
    void trace(String line) => debugPrint('tend/sync: $line');
    final (:account, :engine) = syncEngineFor(config, store, label: 'app');
    final scheduler = SyncScheduler(
      sync: engine.sync,
      onRound: (result, {required changed}) {
        if (changed) reload();
      },
      trace: trace,
    );
    final sync = AppSync(account, engine, scheduler);
    watched.onWrite = scheduler.wrote;
    sync._lifecycle = AppLifecycleListener(
      onResume: scheduler.resumed,
      onPause: scheduler.paused,
    );
    var wasOnline = true;
    sync._network = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && !wasOnline) scheduler.online();
      wasOnline = online;
    });
    scheduler.start();
    return sync;
  }

  Future<void> dispose() async {
    scheduler.dispose();
    _lifecycle?.dispose();
    await _network?.cancel();
    await engine.dispose();
  }
}
