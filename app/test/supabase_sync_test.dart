import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase/supabase.dart';
import 'package:tend/sync/account.dart';
import 'package:tend/sync/supabase_sync_server.dart';
import 'package:tend_data/tend_data.dart';

/// The app's side of the server (tech spec 9.3, 9.4, 9.9, TX85): the real
/// Supabase client against a fake of Supabase's HTTP API, so what goes over
/// the wire is what the server expects.

const _url = 'https://abcd.supabase.co';
const _uid = '00000000-0000-0000-0000-0000000000a1';

/// An access token that runs out at [expires].
String _token(DateTime expires) {
  String part(Map<String, Object> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.'
      '${part({'sub': _uid, 'role': 'authenticated', 'exp': expires.millisecondsSinceEpoch ~/ 1000})}'
      '.signature';
}

Map<String, Object?> _session(DateTime expires, {String refresh = 'r1'}) => {
  'access_token': _token(expires),
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': refresh,
  'user': {
    'id': _uid,
    'aud': 'authenticated',
    'app_metadata': <String, Object?>{},
    'user_metadata': <String, Object?>{},
    'email': 'asha@example.com',
    'created_at': '2026-12-01T08:00:00Z',
  },
};

/// Supabase's HTTP API, faked: [routes] answers by method and path.
class FakeApi {
  final requests = <http.Request>[];
  final routes = <String, http.Response Function(http.Request)>{};

  http.Client get client => MockClient((request) async {
    requests.add(request);
    final route = routes['${request.method} ${request.url.path}'];
    if (route == null) return http.Response('no route', 404);
    final r = route(request);
    // The real client gets the request back with the response.
    return http.Response.bytes(
      r.bodyBytes,
      r.statusCode,
      headers: r.headers,
      request: request,
    );
  });

  List<http.Request> to(String path) =>
      requests.where((r) => r.url.path == path).toList();
}

http.Response _json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  late FakeApi api;
  late SupabaseClient client;

  setUp(() {
    api = FakeApi();
    client = SupabaseClient(
      _url,
      'sb_publishable_abc',
      httpClient: api.client,
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
  });

  group('SupabaseSyncServer', () {
    test('push sends the changes to the push function', () async {
      api.routes['POST /rest/v1/rpc/push'] = (_) => http.Response('', 204);
      await SupabaseSyncServer(client).push([
        const PushChange(
          table: 'tags',
          rowId: 't1',
          op: OutboxOp.put,
          data: {'name': 'x'},
        ),
        const PushChange(table: 'tags', rowId: 't2', op: OutboxOp.delete),
      ]);
      final sent = jsonDecode(api.to('/rest/v1/rpc/push').single.body);
      expect(sent, {
        'p_changes': [
          {
            'table': 'tags',
            'id': 't1',
            'op': 'put',
            'data': {'name': 'x'},
          },
          {'table': 'tags', 'id': 't2', 'op': 'delete', 'data': null},
        ],
      });
      expect(api.requests.single.headers['apikey'], 'sb_publishable_abc');
    });

    test('pull sends the cursor and reads the page', () async {
      api.routes['POST /rest/v1/rpc/pull'] = (_) => _json({
        'changes': [
          {
            'table': 'tags',
            'row': {'id': 't1', 'name': 'x'},
          },
          {'remove': true, 'table': 'tags', 'id': 't2', 'item_id': null},
        ],
        'cursor': '{"from":"7"}',
        'done': true,
      });
      final page = await SupabaseSyncServer(client).pull('{"from":"3"}');
      expect(jsonDecode(api.requests.single.body), {
        'p_cursor': '{"from":"3"}',
      });
      expect(page.done, isTrue);
      expect(page.cursor, '{"from":"7"}');
      expect(page.changes.first, isA<PulledRow>());
      expect((page.changes.last as PulledRemoval).rowId, 't2');

      api.routes['POST /rest/v1/rpc/pull'] = (_) => _json({'reset': true});
      expect((await SupabaseSyncServer(client).pull(null)).reset, isTrue);
    });

    test('TX85 a refusal names its change and is refused for good', () async {
      api.routes['POST /rest/v1/rpc/push'] = (_) => _json({
        'code': '42501',
        'message': 'new row violates row-level security policy',
        'hint': 'change 3',
        'details': null,
      }, 403);
      await expectLater(
        SupabaseSyncServer(client).push(const []),
        throwsA(
          isA<SyncError>()
              .having((e) => e.kind, 'kind', SyncErrorKind.refused)
              .having((e) => e.code, 'code', '42501')
              .having((e) => e.changeIndex, 'change', 3),
        ),
      );
    });

    test('TX85 a server error is worth trying again', () async {
      api.routes['POST /rest/v1/rpc/pull'] = (_) =>
          http.Response('upstream timed out', 504);
      await expectLater(
        SupabaseSyncServer(client).pull(null),
        throwsA(
          isA<SyncError>().having(
            (e) => e.kind,
            'kind',
            SyncErrorKind.transient,
          ),
        ),
      );
    });

    test('TX85 no network is worth trying again', () async {
      final server = SupabaseSyncServer.withRpc(
        (_, _) async => throw const SocketException('unreachable'),
      );
      await expectLater(
        server.push(const []),
        throwsA(
          isA<SyncError>().having(
            (e) => e.kind,
            'kind',
            SyncErrorKind.transient,
          ),
        ),
      );
    });

    test('TX85 which codes are refused for good', () {
      SyncErrorKind kind(String? code) => SupabaseSyncServer.errorOf(
        PostgrestException(message: 'm', code: code),
      ).kind;
      for (final code in [
        '22P02',
        '23505',
        '23514',
        '42501',
        '42P01',
        '42883',
        'P0001',
        'PGRST102',
      ]) {
        expect(kind(code), SyncErrorKind.refused, reason: code);
      }
      for (final code in [
        null,
        '08006',
        '40001',
        '40P01',
        '53300',
        '57014',
        'PGRST301',
        'PGRST202',
        '503',
      ]) {
        expect(kind(code), SyncErrorKind.transient, reason: code);
      }
    });
  });

  group('Account (9.9)', () {
    test('a code is sent to the email, making the account if new', () async {
      api.routes['POST /auth/v1/otp'] = (_) => _json(<String, Object?>{});
      await Account(
        client,
        MemorySessionStore(),
      ).sendCode(' asha@example.com ');
      final sent = jsonDecode(api.to('/auth/v1/otp').single.body) as Map;
      expect(sent['email'], 'asha@example.com');
      expect(sent['create_user'], isTrue);
    });

    test(
      'a right code signs in, keeps the session and sets the name',
      () async {
        final sessions = MemorySessionStore();
        api.routes['POST /auth/v1/verify'] = (_) =>
            _json(_session(DateTime.now().add(const Duration(hours: 1))));
        api.routes['PATCH /rest/v1/profiles'] = (_) => _json([]);
        api.routes['POST /rest/v1/profiles'] = (_) => http.Response('', 201);

        final id = await Account(
          client,
          sessions,
        ).verifyCode('asha@example.com', '123456', displayName: ' Asha ');

        expect(id, _uid);
        expect(
          jsonDecode(api.to('/auth/v1/verify').single.body),
          allOf(
            containsPair('email', 'asha@example.com'),
            containsPair('token', '123456'),
            containsPair('type', 'email'),
          ),
        );
        expect(sessions.value, contains(_uid));
        expect(await Account(client, sessions).signedInAs(), _uid);
        // No profile yet: the update found none, so it is inserted.
        expect(jsonDecode(api.to('/rest/v1/profiles').last.body), {
          'id': _uid,
          'display_name': 'Asha',
        });
        expect(
          api.to('/rest/v1/profiles').last.headers['authorization'],
          startsWith('Bearer ey'),
        );
      },
    );

    test('a wrong code throws and keeps nothing', () async {
      final sessions = MemorySessionStore();
      api.routes['POST /auth/v1/verify'] = (_) => _json({
        'code': 'otp_expired',
        'msg': 'Token has expired or is invalid',
      }, 403);
      await expectLater(
        Account(
          client,
          sessions,
        ).verifyCode('a@b.c', '000000', displayName: 'A'),
        throwsA(isA<AuthException>()),
      );
      expect(sessions.value, isNull);
    });

    test('ready: a fresh session is used as kept, with no refresh', () async {
      final sessions = MemorySessionStore()
        ..value = jsonEncode(
          _session(DateTime.now().add(const Duration(hours: 1))),
        );
      await Account(client, sessions).ready();
      expect(api.requests, isEmpty);
      expect(client.auth.currentUser?.id, _uid);
    });

    test('ready: a session about to run out is refreshed and kept', () async {
      final sessions = MemorySessionStore()
        ..value = jsonEncode(
          _session(DateTime.now().add(const Duration(minutes: 2))),
        );
      api.routes['POST /auth/v1/token'] = (_) => _json(
        _session(DateTime.now().add(const Duration(hours: 1)), refresh: 'r2'),
      );
      await Account(client, sessions).ready();
      final sent = api.to('/auth/v1/token').single;
      expect(sent.url.queryParameters['grant_type'], 'refresh_token');
      expect(jsonDecode(sent.body), {'refresh_token': 'r1'});
      expect(
        (jsonDecode(sessions.value!) as Map<String, dynamic>)['refresh_token'],
        'r2',
      );
    });

    test('ready: with no network the session is kept for next time', () async {
      final kept = jsonEncode(
        _session(DateTime.now().add(const Duration(minutes: 2))),
      );
      final sessions = MemorySessionStore()..value = kept;
      final offline = SupabaseClient(
        _url,
        'sb_publishable_abc',
        httpClient: MockClient(
          (_) async => throw http.ClientException('unreachable'),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      await expectLater(
        Account(offline, sessions).ready(),
        throwsA(
          isA<SyncError>().having(
            (e) => e.kind,
            'kind',
            SyncErrorKind.transient,
          ),
        ),
      );
      expect(sessions.value, kept);
    });

    test('ready: a session ended elsewhere is forgotten', () async {
      final sessions = MemorySessionStore()
        ..value = jsonEncode(
          _session(DateTime.now().subtract(const Duration(minutes: 1))),
        );
      api.routes['POST /auth/v1/token'] = (_) => _json({
        'code': 'refresh_token_not_found',
        'msg': 'Invalid Refresh Token: Refresh Token Not Found',
      }, 400);
      await expectLater(
        Account(client, sessions).ready(),
        throwsA(isA<SyncError>()),
      );
      expect(sessions.value, isNull);
      expect(await Account(client, sessions).signedInAs(), isNull);
    });

    test('ready: signed out is a failed round, not a crash', () async {
      await expectLater(
        Account(client, MemorySessionStore()).ready(),
        throwsA(
          isA<SyncError>().having((e) => e.message, 'message', 'signed out'),
        ),
      );
    });

    test('TX86 signing out forgets the session', () async {
      final sessions = MemorySessionStore()
        ..value = jsonEncode(
          _session(DateTime.now().add(const Duration(hours: 1))),
        );
      final account = Account(client, sessions);
      await account.ready();
      api.routes['POST /auth/v1/logout'] = (_) => http.Response('', 204);
      await account.signOut();
      expect(sessions.value, isNull);
      expect(client.auth.currentSession, isNull);
    });
  });
}
