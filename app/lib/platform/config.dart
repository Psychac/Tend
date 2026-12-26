import 'dart:convert';

/// Where the app's server is (tech spec TX63): one value, read at startup,
/// for every isolate. The addresses and keys come from an env file given at
/// build time, never from the repository (TX56):
///
/// ```sh
/// flutter run --dart-define-from-file=env/dev.json
/// ```
///
/// Without one, [TendConfig.none]: the app works as before, on this phone
/// only, and offers nothing that needs an account.
class TendConfig {
  const TendConfig._({
    required this.environment,
    this.supabaseUrl,
    this.supabaseAnonKey,
    this.inviteSite = defaultInviteSite,
  });

  /// Where invite links point unless `TEND_INVITE_SITE` says otherwise: the
  /// static page with the app, the install guide and the code (site/, on
  /// Firebase Hosting).
  static const defaultInviteSite = 'https://tend-6035a.web.app';

  /// No server: solo use only.
  static const none = TendConfig._(environment: TendEnvironment.none);

  /// The build's own config, from its `--dart-define` values. Throws
  /// [TendConfigError] when they are wrong, so a bad build fails at once
  /// rather than at the first sync.
  factory TendConfig.fromEnvironment() => TendConfig.fromValues(const {
    'TEND_ENV': String.fromEnvironment('TEND_ENV'),
    'TEND_SUPABASE_URL': String.fromEnvironment('TEND_SUPABASE_URL'),
    'TEND_SUPABASE_ANON_KEY': String.fromEnvironment('TEND_SUPABASE_ANON_KEY'),
    'TEND_INVITE_SITE': String.fromEnvironment('TEND_INVITE_SITE'),
  });

  /// The config from env-file values; empty means unset.
  factory TendConfig.fromValues(Map<String, String> values) {
    String? value(String key) {
      final v = values[key]?.trim();
      return v == null || v.isEmpty ? null : v;
    }

    final env = value('TEND_ENV');
    final url = value('TEND_SUPABASE_URL');
    final key = value('TEND_SUPABASE_ANON_KEY');
    if (env == null && url == null && key == null) return none;

    final environment = switch (env) {
      'dev' => TendEnvironment.dev,
      'prod' => TendEnvironment.prod,
      _ => throw TendConfigError(
        'TEND_ENV must be "dev" or "prod", not ${env ?? 'missing'}.',
      ),
    };
    if (url == null || key == null) {
      throw TendConfigError(
        'TEND_SUPABASE_URL and TEND_SUPABASE_ANON_KEY are both needed.',
      );
    }
    final uri = Uri.tryParse(url);
    final local = uri != null && _localHosts.contains(uri.host);
    if (uri == null ||
        !uri.hasAuthority ||
        !(uri.scheme == 'https' || (uri.scheme == 'http' && local)) ||
        uri.path.replaceAll('/', '').isNotEmpty) {
      throw TendConfigError(
        'TEND_SUPABASE_URL must be the project address, like '
        'https://abcd.supabase.co (http only for this computer).',
      );
    }
    if (environment == TendEnvironment.prod && local) {
      throw TendConfigError('A prod build cannot use a local server.');
    }
    final site = value('TEND_INVITE_SITE');
    final siteUri = site == null ? null : Uri.tryParse(site);
    if (site != null &&
        (siteUri == null ||
            siteUri.scheme != 'https' ||
            !siteUri.hasAuthority ||
            siteUri.path.replaceAll('/', '').isNotEmpty)) {
      throw TendConfigError(
        'TEND_INVITE_SITE must be an https address with no path, like '
        '${TendConfig.defaultInviteSite}.',
      );
    }
    if (_isSecret(key)) {
      throw TendConfigError(
        'TEND_SUPABASE_ANON_KEY is a secret (service role) key. It bypasses '
        'every rule and must never be in the app; use the anon or '
        'publishable key.',
      );
    }
    return TendConfig._(
      environment: environment,
      supabaseUrl: uri.replace(path: ''),
      supabaseAnonKey: key,
      inviteSite: siteUri?.replace(path: '').toString() ?? defaultInviteSite,
    );
  }

  final TendEnvironment environment;

  /// The Supabase project address, without a trailing slash.
  final Uri? supabaseUrl;

  /// The anon (publishable) key: public by design, guarded by RLS (TX56).
  final String? supabaseAnonKey;

  /// Where invite links point (`<site>/i/<token>`), without a trailing
  /// slash. Each environment can have its own (QS94).
  final String inviteSite;

  /// Whether this build can sign in and sync at all.
  bool get hasServer => environment != TendEnvironment.none;

  static const _localHosts = {'localhost', '127.0.0.1', '10.0.2.2'};

  /// Supabase's secret keys: the new `sb_secret_` ones, and the older JWTs
  /// whose role is `service_role`.
  static bool _isSecret(String key) {
    if (key.startsWith('sb_secret_')) return true;
    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return claims is Map && claims['role'] == 'service_role';
    } on FormatException {
      return false;
    }
  }

  @override
  String toString() => hasServer
      ? 'TendConfig(${environment.name}, ${supabaseUrl?.host})'
      : 'TendConfig(none)';
}

enum TendEnvironment {
  /// No server configured: solo use.
  none,
  dev,
  prod,
}

class TendConfigError extends Error {
  TendConfigError(this.message);
  final String message;

  @override
  String toString() => 'Bad Tend config: $message';
}
