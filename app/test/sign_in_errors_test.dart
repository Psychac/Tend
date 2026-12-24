import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart'
    show AuthException, AuthRetryableFetchException;
import 'package:tend/social/account_controls.dart';

/// How a failed call to the auth server reaches the sign-in screen.
void main() {
  Future<SignInFailure> failureOf(Object thrown) async {
    try {
      // ignore: only_throw_errors, the test throws each kind of failure
      await guardSignIn<void>(() async => throw thrown, SignInFailure.refused);
    } on SignInError catch (e) {
      return e.failure;
    }
    fail('no SignInError');
  }

  test('no answer from the server is offline, not a refusal', () async {
    // What the auth client throws when the address does not resolve (seen
    // on a phone, 22 Dec 2026).
    expect(
      await failureOf(
        AuthRetryableFetchException(message: 'Failed host lookup'),
      ),
      SignInFailure.offline,
    );
  });

  test('a server error that may pass is the call\'s own failure', () async {
    expect(
      await failureOf(
        AuthRetryableFetchException(message: 'busy', statusCode: '503'),
      ),
      SignInFailure.refused,
    );
  });

  test('a refusal from the server is the call\'s own failure', () async {
    expect(
      await failureOf(const AuthException('Error sending magic link email')),
      SignInFailure.refused,
    );
  });

  test('a socket error is offline', () async {
    expect(
      await failureOf(const SocketException('down')),
      SignInFailure.offline,
    );
  });

  test('a result passes through', () async {
    expect(await guardSignIn(() async => 7, SignInFailure.refused), 7);
  });
}
