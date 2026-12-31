import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';
import 'package:tend/data/sqlite_store.dart';
import 'package:tend/social/account_controls.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/sync/account.dart';
import 'package:tend/sync/app_sync.dart';
import 'package:tend/sync/sync_scheduler.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:tend_domain/tend_domain.dart';

import 'supabase_sync_test.dart' show FakeApi, sessionJson, testUid;

/// Signing in, cut off or half refused (tech spec 9.9, TX49, TX86): the
/// phone's own database and the real Supabase client and sync engine, over
/// the fake HTTP API and the in-memory server.

http.Response _json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

class Rig {
  Rig._(this.api, this.sessions, this.store, this.controller, this.controls);

  final FakeApi api;
  final MemorySessionStore sessions;
  final SqliteStore store;
  final TendController controller;
  final AppAccountControls controls;

  static Future<Rig> start(FakeSyncServer server) async {
    final dir = await Directory.systemTemp.createTemp('tend_signin_');
    final store = await SqliteStore.open(folder: dir.path);
    final api = FakeApi();
    api.routes['POST /auth/v1/verify'] = (_) => _json(_session());
    api.routes['POST /auth/v1/logout'] = (_) => http.Response('', 204);
    final client = SupabaseClient(
      'https://abcd.supabase.co',
      'sb_publishable_abc',
      httpClient: api.client,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    final sessions = MemorySessionStore();
    final account = Account(client, sessions);
    final engine = SyncEngine(
      store.database,
      server.as(testUid),
      owner: 'app',
      beforeRound: account.ready,
    );
    final scheduler = SyncScheduler(sync: engine.sync);
    final controller = TendController(store: store, timezone: 'UTC');
    await controller.load();
    addTearDown(() async {
      scheduler.dispose();
      await engine.dispose();
      await store.close();
      await dir.delete(recursive: true);
    });
    return Rig._(
      api,
      sessions,
      store,
      controller,
      AppAccountControls(
        AppSync(account, engine, scheduler),
        store,
        controller,
      ),
    );
  }

  static Map<String, Object?> _session() =>
      sessionJson(DateTime.now().add(const Duration(hours: 1)));

  /// Android closed Tend right after the code was accepted.
  void cutOff() => sessions.value = jsonEncode(_session());

  void takesNames() => api.routes['PATCH /rest/v1/profiles'] = (_) => _json([
    {'id': testUid},
  ]);

  Future<void> add(String name) => controller.addItem(
    name: name,
    schedule: const Schedule(Weekdays({1, 2, 3, 4, 5, 6, 7})),
  );
}

void main() {
  test('TX49 cut off after the code: the next start finishes it', () async {
    final r = await Rig.start(FakeSyncServer());
    await r.add('Bins');
    r
      ..cutOff()
      ..takesNames();
    expect(await r.store.account(), isNull);

    expect(await r.controls.finishSignIn(displayName: 'Asha'), isTrue);
    expect(await r.store.account(), testUid);
    expect(r.controller.userId, testUid);
    expect(r.controls.status.state, SyncState.upToDate);
    expect(jsonDecode(r.api.to('/rest/v1/profiles').single.body), {
      'display_name': 'Asha',
    });
    // Nothing left: the next start calls nothing.
    final calls = r.api.requests.length;
    expect(await r.controls.finishSignIn(), isTrue);
    expect(r.api.requests, hasLength(calls));
  });

  test('9.9 the name refused: signed in and synced, the name waits', () async {
    final r = await Rig.start(FakeSyncServer());
    await r.add('Bins');
    r.api.routes['PATCH /rest/v1/profiles'] = (_) =>
        _json({'message': 'down'}, 500);
    final named = await r.controls.verify('a@b.c', '123456', displayName: 'A');
    expect(named, isFalse);
    expect(await r.store.account(), testUid);
    expect(r.controls.status.state, SyncState.upToDate);

    r.takesNames();
    expect(await r.controls.finishSignIn(displayName: 'A'), isTrue);
  });

  test('TX86 another account\'s data here: signed out, data kept', () async {
    final r = await Rig.start(FakeSyncServer());
    await r.add('Bins');
    await r.store.moveToAccount('someone-else');
    r.cutOff();
    await expectLater(
      r.controls.finishSignIn(),
      throwsA(
        isA<SignInError>().having(
          (e) => e.failure,
          'failure',
          SignInFailure.otherAccount,
        ),
      ),
    );
    expect(r.sessions.value, isNull);
    expect(await r.store.account(), 'someone-else');
    expect((await r.store.load()).items, hasLength(1));
  });

  test('signed out: nothing to finish', () async {
    final r = await Rig.start(FakeSyncServer());
    expect(await r.controls.finishSignIn(), isTrue);
    expect(await r.store.account(), isNull);
    expect(r.api.requests, isEmpty);
  });
}
