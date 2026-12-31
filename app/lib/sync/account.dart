import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase/supabase.dart';
import 'package:tend_data/tend_data.dart';

import '../platform/config.dart';

/// Where the signed-in session is kept between launches and between
/// isolates: secure storage on a phone, never the database or a log (9.9).
abstract interface class SessionStore {
  Future<String?> read();
  Future<void> write(String session);
  Future<void> clear();
}

/// [SessionStore] over Android's encrypted storage.
class SecureSessionStore implements SessionStore {
  const SecureSessionStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;
  static const _key = 'tend.session';

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String session) =>
      _storage.write(key: _key, value: session);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// [SessionStore] in memory, for tests and the browser.
class MemorySessionStore implements SessionStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String session) async => value = session;

  @override
  Future<void> clear() async => value = null;
}

/// Signing in by email code, and keeping the session (tech spec 9.9).
///
/// The client never refreshes on its own: every isolate has its own client,
/// and a refresh token works once, so two isolates refreshing would sign
/// the person out. [ready] refreshes only for the holder of the sync lease
/// (TX84), after loading the session the other isolate may have refreshed.
class Account {
  Account(this.client, this.sessions);

  /// A client for [config]'s project, as every isolate makes it.
  factory Account.forConfig(TendConfig config, SessionStore sessions) {
    if (!config.hasServer) {
      throw StateError('This build has no server (TendConfig.none).');
    }
    return Account(
      SupabaseClient(
        config.supabaseUrl.toString(),
        config.supabaseAnonKey!,
        authOptions: const AuthClientOptions(
          autoRefreshToken: false,
          // A code typed into the app, not a link: nothing to exchange.
          authFlowType: AuthFlowType.implicit,
        ),
      ),
      sessions,
    );
  }

  final SupabaseClient client;
  final SessionStore sessions;

  /// Refresh this long before the access token runs out, so a round never
  /// starts with one about to expire.
  static const refreshMargin = Duration(minutes: 5);

  /// Sends a one-time code to [email]. Signing in for the first time makes
  /// the account.
  Future<void> sendCode(String email) =>
      client.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true);

  /// Signs in with the [code] sent to [email] and keeps the session (9.9,
  /// step 1). Returns the account id. Throws [AuthException] for a wrong or
  /// expired code. A code works once, so nothing that can fail comes after
  /// it here: the name is set by [setDisplayName].
  Future<String> verifyCode(String email, String code) async {
    final response = await client.auth.verifyOTP(
      type: OtpType.email,
      email: email.trim(),
      token: code.trim(),
    );
    final session = response.session;
    if (session == null) {
      throw const AuthException('Signing in gave no session.');
    }
    await _keep(session);
    return session.user.id;
  }

  /// Creates or renames the person's profile, whose name others see (9.9,
  /// step 2). Needs a fresh session ([ready]). Through two calls rather than
  /// an upsert: the API may insert `id` but never update it.
  Future<void> setDisplayName(String displayName) async {
    final id = client.auth.currentUser?.id;
    if (id == null) throw const AuthException('Not signed in.');
    final name = displayName.trim();
    final updated = await client
        .from('profiles')
        .update({'display_name': name})
        .eq('id', id)
        .select('id');
    if (updated.isEmpty) {
      await client.from('profiles').insert({'id': id, 'display_name': name});
    }
  }

  /// Records this phone's FCM token on the profile, or clears it with null
  /// (tech spec TX45a: the server sends push to it). Call it right after a
  /// round, so the session is fresh (9.9). Only `push_token` is written; it
  /// is never readable by others (the grants in 0300_rules).
  Future<void> setPushToken(String? token) async {
    final id = client.auth.currentUser?.id;
    if (id == null) return;
    await client.from('profiles').update({'push_token': token}).eq('id', id);
  }

  /// The account id of the kept session, without using the network, or
  /// null when signed out.
  Future<String?> signedInAs() async {
    final kept = await sessions.read();
    if (kept == null) return null;
    return Session.fromJson(jsonDecode(kept) as Map<String, dynamic>)?.user.id;
  }

  /// Makes the kept session usable for a round: loads it (another isolate
  /// may have refreshed it) and refreshes it if it runs out soon. Call it
  /// holding the sync lease only ([SyncEngine.beforeRound]).
  ///
  /// Throws [SyncError.transient] when signed out, or when the refresh fails
  /// for want of a network; a refresh the server refuses (the session was
  /// ended elsewhere) also forgets the kept session, so the person is asked
  /// to sign in again.
  Future<void> ready() async {
    final kept = await sessions.read();
    if (kept == null) throw const SyncError.transient('signed out');
    final session = Session.fromJson(jsonDecode(kept) as Map<String, dynamic>);
    if (session == null) {
      await sessions.clear();
      throw const SyncError.transient('signed out');
    }
    final expiresAt = session.expiresAt;
    final soon =
        expiresAt == null ||
        DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000)
            .isBefore(DateTime.now().add(refreshMargin));
    if (!soon) {
      if (client.auth.currentSession?.accessToken != session.accessToken) {
        await client.auth.recoverSession(kept);
      }
      return;
    }
    final refreshToken = session.refreshToken;
    if (refreshToken == null) {
      await sessions.clear();
      throw const SyncError.transient('signed out');
    }
    try {
      final refreshed = await client.auth.refreshSession(refreshToken);
      await _keep(refreshed.session!);
    } on AuthRetryableFetchException catch (e) {
      throw SyncError.transient('no network to refresh: ${e.message}');
    } on AuthException catch (e) {
      await sessions.clear();
      throw SyncError.transient('signed out: ${e.message}', code: e.code);
    }
  }

  /// Signs out on this phone. Sync stops; the data and any unsent changes
  /// stay (TX86).
  Future<void> signOut() async {
    await sessions.clear();
    await client.auth.signOut(scope: SignOutScope.local);
  }

  Future<void> _keep(Session session) =>
      sessions.write(jsonEncode(session.toJson()));
}
