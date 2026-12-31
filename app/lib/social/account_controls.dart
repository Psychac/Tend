import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' show ClientException;
import 'package:supabase/supabase.dart'
    show AuthException, AuthRetryableFetchException;
import 'package:tend_data/tend_data.dart';

import '../data/sqlite_store.dart';
import '../state/controller.dart';
import '../sync/app_sync.dart';
import 'fake_social.dart';

/// Why signing in failed, in the terms the sign-in screen needs.
enum SignInFailure {
  /// The code is wrong or ran out: ask for another.
  wrongCode,

  /// No network.
  offline,

  /// This phone holds another account's data (TX86): export, then erase.
  otherAccount,

  /// This build has no server (TX63).
  noServer,

  /// A code went to this address moments ago; [SignInError.wait] says when
  /// another can be asked for.
  tooSoon,

  /// Anything else the server refused, such as too many codes.
  refused,
}

class SignInError implements Exception {
  const SignInError(this.failure, [this.detail]) : wait = null;
  const SignInError.tooSoon(Duration this.wait, [this.detail])
    : failure = SignInFailure.tooSoon;
  final SignInFailure failure;

  /// How long until another code can be sent ([SignInFailure.tooSoon]).
  final Duration? wait;

  /// For a diagnostic line; never shown as is.
  final String? detail;

  @override
  String toString() =>
      'SignInError(${failure.name}${detail == null ? '' : ', $detail'})';
}

/// Runs a call to the auth server and turns its failures into a
/// [SignInError]: [onAuth] when the server refused, offline when the request
/// never reached it. Logs the server's reason, never the email address
/// (Supabase sends that in the body, not in these messages).
Future<T> guardSignIn<T>(Future<T> Function() f, SignInFailure onAuth) async {
  try {
    return await f();
  } on AuthRetryableFetchException catch (e) {
    // The auth client wraps a failed connection in its own exception: no
    // status code means no answer at all (no network, or the address did
    // not resolve), so it is offline, not a refusal.
    debugPrint('tend/account: not reached ${e.statusCode}: ${e.message}');
    throw SignInError(
      e.statusCode == null ? SignInFailure.offline : onAuth,
      e.message,
    );
  } on AuthException catch (e) {
    debugPrint('tend/account: refused ${e.statusCode} ${e.code}: ${e.message}');
    // One code a minute per person. The seconds left are only in the
    // message; the hourly limit has the same code and no seconds.
    final seconds = e.code == 'over_email_send_rate_limit'
        ? RegExp(r'after (\d+) second').firstMatch(e.message)?.group(1)
        : null;
    if (seconds != null) {
      throw SignInError.tooSoon(
        Duration(seconds: int.parse(seconds)),
        e.message,
      );
    }
    throw SignInError(onAuth, e.message);
  } on SocketException catch (e) {
    throw SignInError(SignInFailure.offline, e.message);
  } on ClientException catch (e) {
    throw SignInError(SignInFailure.offline, e.message);
  } on TimeoutException catch (e) {
    throw SignInError(SignInFailure.offline, e.message);
  }
}

/// Signing in and how sync stands, for the screens (tech spec 9.9, TX48,
/// TX85, TX86).
abstract class AccountControls {
  /// Whether this build can sign in at all (TX63).
  bool get hasServer;

  /// Emails a one-time code to [email].
  Future<void> sendCode(String email);

  /// Checks [code], moves this phone's data to the account (TX49) and makes
  /// the app write as it. Returns whether [displayName] reached the server:
  /// signing in does not fail for want of it, and [finishSignIn] sends it
  /// later.
  Future<bool> verify(String email, String code, {required String displayName});

  /// Finishes, at start, a sign-in that Android cut off after the code was
  /// accepted: the data is moved to the account, and [displayName], if still
  /// waiting, is sent. Returns whether nothing is left to finish.
  Future<bool> finishSignIn({String? displayName});

  /// Stops sync; the data and any unsent changes stay (TX86).
  Future<void> signOut();

  /// The way out when another account's data is here (TX86, QS83): signs
  /// out and erases everything this phone holds, unsent changes included.
  /// The screen asks first and suggests a backup.
  Future<void> eraseThisPhone();

  /// Every change of sync's status, and the latest (TX48).
  Stream<SyncStatus> get statuses;
  SyncStatus get status;

  /// Changes the server refused for good (TX85), oldest first.
  Future<List<OutboxChange>> refused();

  /// "Try again": the refused changes go once more.
  Future<void> retryRefused();

  /// "Keep on this phone only": they are never sent.
  Future<void> keepRefusedHere();
}

/// Over the app's sync: the account, the engine and the phone's database.
class AppAccountControls implements AccountControls {
  AppAccountControls(this.app, this.store, this.controller);
  final AppSync app;
  final SqliteStore store;
  final TendController controller;

  /// Push (TX45), once it has started: told on signing in and out, so the
  /// profile carries this phone's token only while it is signed in.
  Future<void> Function()? onSignedIn;
  Future<void> Function()? onSigningOut;

  @override
  bool get hasServer => true;

  Future<T> _guard<T>(Future<T> Function() f, SignInFailure onAuth) =>
      guardSignIn(f, onAuth);

  @override
  Future<void> sendCode(String email) =>
      _guard(() => app.account.sendCode(email), SignInFailure.refused);

  @override
  Future<bool> verify(
    String email,
    String code, {
    required String displayName,
  }) async {
    final id = await _guard(
      () => app.account.verifyCode(email, code),
      SignInFailure.wrongCode,
    );
    await _moveTo(id);
    // Before the round, so the others see the name with what it brings.
    final named = await _sendName(displayName);
    await app.scheduler.roundNow('signed in');
    unawaited(onSignedIn?.call());
    return named;
  }

  @override
  Future<bool> finishSignIn({String? displayName}) async {
    final id = await app.account.signedInAs();
    if (id == null) return true;
    final cutOff = await store.account() != id;
    if (!cutOff && displayName == null) return true;
    if (cutOff) await _moveTo(id);
    // The round loads the session the name is sent with.
    await app.scheduler.roundNow('sign-in finished');
    if (cutOff) unawaited(onSignedIn?.call());
    return displayName == null || await _sendName(displayName);
  }

  /// Makes this phone's data [id]'s, and the app write as them. Signs out
  /// again when another account's data is here (TX86).
  Future<void> _moveTo(String id) async {
    try {
      await store.moveToAccount(id);
    } on StorageViolation catch (e) {
      // Another account's data is here: never merge (TX86).
      await app.account.signOut();
      throw SignInError(SignInFailure.otherAccount, e.message);
    }
    await controller.useAccount(id);
  }

  Future<bool> _sendName(String name) async {
    try {
      await app.account.setDisplayName(name);
      return true;
    } on Object catch (e) {
      debugPrint('tend/account: the name waits: ${e.runtimeType}');
      return false;
    }
  }

  @override
  Future<void> signOut() async {
    await onSigningOut?.call();
    await app.account.signOut();
  }

  @override
  Future<void> eraseThisPhone() async {
    await signOut();
    // A round under way finds its lease gone and writes nothing back.
    await store.erase();
    await controller.load();
  }

  @override
  Stream<SyncStatus> get statuses => app.engine.statuses;

  @override
  SyncStatus get status => app.engine.status;

  @override
  Future<List<OutboxChange>> refused() => app.engine.quarantined();

  @override
  Future<void> retryRefused() async {
    await app.engine.retryQuarantined();
    await app.scheduler.roundNow('try again');
  }

  @override
  Future<void> keepRefusedHere() async {
    await app.engine.keepQuarantinedLocal();
    await app.scheduler.roundNow('kept on this phone');
  }
}

/// A build with no server (TX63): nothing to sign in to.
class NoServerAccountControls implements AccountControls {
  const NoServerAccountControls();

  static const _no = SignInError(SignInFailure.noServer);

  @override
  bool get hasServer => false;
  @override
  Future<void> sendCode(String email) => throw _no;
  @override
  Future<bool> verify(
    String email,
    String code, {
    required String displayName,
  }) => throw _no;
  @override
  Future<bool> finishSignIn({String? displayName}) async => true;
  @override
  Future<void> signOut() async {}
  @override
  Future<void> eraseThisPhone() => throw _no;
  @override
  Stream<SyncStatus> get statuses => const Stream.empty();
  @override
  SyncStatus get status => const SyncStatus(SyncState.off);
  @override
  Future<List<OutboxChange>> refused() async => const [];
  @override
  Future<void> retryRefused() async {}
  @override
  Future<void> keepRefusedHere() async {}
}

/// Signing in against [FakeSocial], for tests and Chrome: any six-digit
/// code works except [wrongCode].
class FakeAccountControls implements AccountControls {
  FakeAccountControls(this.fake);
  final FakeSocial fake;

  static const wrongCode = '000000';

  /// Emails codes were sent to, for tests.
  final sentTo = <String>[];

  /// Set to refuse a new code, as the server does within a minute of one.
  Duration? tooSoon;

  /// Set to make verifying fail as with another account's data (TX86).
  bool otherAccountHere = false;

  /// Refused changes to show in Settings.
  List<OutboxChange> refusedChanges = [];

  final _statuses = StreamController<SyncStatus>.broadcast();

  @override
  bool get hasServer => true;

  @override
  Future<void> sendCode(String email) async {
    if (fake.offline) throw const SignInError(SignInFailure.offline);
    if (tooSoon case final wait?) throw SignInError.tooSoon(wait);
    sentTo.add(email.trim());
  }

  /// Holds [verify] up until it completes, as a slow network does.
  Completer<void>? hold;

  /// Set while the server cannot take the person's name.
  bool nameFails = false;

  /// Names the server has taken, for tests.
  final names = <String>[];

  bool _name(String name) {
    if (!nameFails) names.add(name);
    return !nameFails;
  }

  @override
  Future<bool> finishSignIn({String? displayName}) async =>
      displayName == null || !fake.signedIn || _name(displayName);

  @override
  Future<bool> verify(
    String email,
    String code, {
    required String displayName,
  }) async {
    await hold?.future;
    if (fake.offline) throw const SignInError(SignInFailure.offline);
    if (code == wrongCode || !RegExp(r'^\d{6,10}$').hasMatch(code)) {
      throw const SignInError(SignInFailure.wrongCode);
    }
    if (otherAccountHere) {
      throw const SignInError(SignInFailure.otherAccount);
    }
    fake.signedIn = true;
    _statuses.add(status);
    return _name(displayName);
  }

  @override
  Future<void> signOut() async {
    fake.signedIn = false;
    _statuses.add(status);
  }

  /// Times [eraseThisPhone] ran, for tests.
  int erased = 0;

  @override
  Future<void> eraseThisPhone() async {
    await signOut();
    erased++;
    otherAccountHere = false;
  }

  @override
  Stream<SyncStatus> get statuses => _statuses.stream;

  @override
  SyncStatus get status => !fake.signedIn
      ? const SyncStatus(SyncState.off)
      : fake.offline
      ? const SyncStatus(SyncState.offline)
      : refusedChanges.isNotEmpty
      ? SyncStatus(SyncState.needsAttention, quarantined: refusedChanges.length)
      : const SyncStatus(SyncState.upToDate);

  @override
  Future<List<OutboxChange>> refused() async => [...refusedChanges];

  @override
  Future<void> retryRefused() async {
    refusedChanges = [];
    _statuses.add(status);
  }

  @override
  Future<void> keepRefusedHere() async {
    refusedChanges = [];
    _statuses.add(status);
  }
}
