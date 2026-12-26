import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/platform/config.dart';

/// The server config from the env file (tech spec TX56, TX63).
void main() {
  const url = 'https://abcd.supabase.co';
  const anon = 'sb_publishable_abc123';

  Map<String, String> env({
    String? environment = 'dev',
    String? supabaseUrl = url,
    String? key = anon,
  }) => {
    'TEND_ENV': ?environment,
    'TEND_SUPABASE_URL': ?supabaseUrl,
    'TEND_SUPABASE_ANON_KEY': ?key,
  };

  /// A Supabase JWT key with [role], as the older keys are.
  String jwt(String role) {
    String part(Map<String, Object> m) =>
        base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
    return '${part({'alg': 'HS256'})}.${part({'role': role})}.signature';
  }

  Matcher refused(String containing) => throwsA(
    isA<TendConfigError>().having(
      (e) => e.message,
      'message',
      contains(containing),
    ),
  );

  test('no env file: no server, the app is solo only', () {
    final config = TendConfig.fromValues(const {});
    expect(config.hasServer, isFalse);
    expect(config.environment, TendEnvironment.none);
    expect(TendConfig.fromEnvironment().hasServer, isFalse); // as tests run
  });

  test('a dev project', () {
    final config = TendConfig.fromValues(env());
    expect(config.environment, TendEnvironment.dev);
    expect(config.supabaseUrl.toString(), url);
    expect(config.supabaseAnonKey, anon);
    expect(config.hasServer, isTrue);
  });

  test('QS94 each build can point invites at its own site', () {
    expect(
      TendConfig.fromValues(env()).inviteSite,
      TendConfig.defaultInviteSite,
    );
    expect(TendConfig.none.inviteSite, TendConfig.defaultInviteSite);
    final own = TendConfig.fromValues({
      ...env(),
      'TEND_INVITE_SITE': 'https://invite.example/',
    });
    expect(own.inviteSite, 'https://invite.example');
    expect(
      () => TendConfig.fromValues({
        ...env(),
        'TEND_INVITE_SITE': 'http://invite.example',
      }),
      refused('TEND_INVITE_SITE'),
    );
    expect(
      () => TendConfig.fromValues({
        ...env(),
        'TEND_INVITE_SITE': 'https://invite.example/i',
      }),
      refused('TEND_INVITE_SITE'),
    );
  });

  test('a trailing slash and spaces are forgiven', () {
    final config = TendConfig.fromValues(env(supabaseUrl: ' $url/ '));
    expect(config.supabaseUrl.toString(), url);
  });

  test('an anon key of the older kind is accepted', () {
    expect(
      TendConfig.fromValues(env(key: jwt('anon'))).supabaseAnonKey,
      jwt('anon'),
    );
  });

  test('TX56 a secret key is refused, of either kind', () {
    expect(
      () => TendConfig.fromValues(env(key: 'sb_secret_abc')),
      refused('secret'),
    );
    expect(
      () => TendConfig.fromValues(env(key: jwt('service_role'))),
      refused('secret'),
    );
  });

  test('half a config is refused', () {
    expect(() => TendConfig.fromValues(env(key: null)), refused('both'));
    expect(
      () => TendConfig.fromValues(env(supabaseUrl: null)),
      refused('both'),
    );
    expect(
      () => TendConfig.fromValues(env(environment: null)),
      refused('TEND_ENV'),
    );
    expect(
      () => TendConfig.fromValues(env(environment: 'staging')),
      refused('TEND_ENV'),
    );
  });

  test('the address is a project address over https', () {
    for (final bad in [
      'abcd.supabase.co',
      'http://abcd.supabase.co',
      'https://abcd.supabase.co/rest/v1',
      'not a url',
    ]) {
      expect(
        () => TendConfig.fromValues(env(supabaseUrl: bad)),
        refused('project address'),
        reason: bad,
      );
    }
  });

  test('http only for a server on this computer, and never for prod', () {
    expect(
      TendConfig.fromValues(env(supabaseUrl: 'http://10.0.2.2:54321'))
          .supabaseUrl
          .toString(),
      'http://10.0.2.2:54321',
    );
    expect(
      () => TendConfig.fromValues(
        env(environment: 'prod', supabaseUrl: 'http://localhost:54321'),
      ),
      refused('local server'),
    );
  });

  test('the key never shows in logs', () {
    expect(TendConfig.fromValues(env()).toString(), isNot(contains(anon)));
  });
}
