import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' show ClientException;
import 'package:supabase/supabase.dart';
import 'package:tend_data/tend_data.dart';

/// Calls a Postgres function through Supabase's API: `rpc`.
typedef Rpc = Future<Object?> Function(String fn, Map<String, Object?> params);

/// The real server as the sync engine sees it (tech spec 9.3, 9.4): the
/// `push` and `pull` functions, called as the signed-in person.
class SupabaseSyncServer implements SyncServer {
  SupabaseSyncServer(SupabaseClient client)
    : _rpc = ((fn, params) => client.rpc<Object?>(fn, params: params));

  /// With [rpc] in place of a client, for tests.
  SupabaseSyncServer.withRpc(Rpc rpc) : _rpc = rpc;

  final Rpc _rpc;

  @override
  Future<void> push(List<PushChange> changes) async {
    await _call('push', {
      'p_changes': [for (final c in changes) c.toJson()],
    });
  }

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) async {
    final page = await _call('pull', {'p_cursor': cursor, 'p_limit': limit});
    if (page is! Map) {
      throw SyncError.transient('pull returned ${page.runtimeType}');
    }
    return PullPage.fromJson(page.cast<String, Object?>());
  }

  Future<Object?> _call(String fn, Map<String, Object?> params) async {
    try {
      return await _rpc(fn, params);
    } on PostgrestException catch (e) {
      // The server's code and reason: a rule's message names tables and
      // ids, never what a person wrote.
      debugPrint(
        'tend/sync: $fn failed ${e.code}: ${e.message}'
        '${e.hint == null ? '' : ' (${e.hint})'}',
      );
      throw errorOf(e);
    } on AuthException catch (e) {
      // An expired or missing session: signing in again, or the next
      // refresh, fixes it.
      throw SyncError.transient('auth: ${e.message}', code: e.code);
    } on SocketException catch (e) {
      throw SyncError.transient('no network: ${e.message}');
    } on HandshakeException catch (e) {
      throw SyncError.transient('no secure connection: ${e.message}');
    } on ClientException catch (e) {
      throw SyncError.transient('connection: ${e.message}');
    } on TimeoutException {
      throw const SyncError.transient('timed out');
    }
  }

  /// What a refusal from the API means for the outbox (TX85).
  ///
  /// - **Refused** (retrying cannot help): SQLSTATE classes `22` (bad data),
  ///   `23` (a rule of the data), `42` (no such table or function, or no
  ///   right to it: RLS refusals are `42501`), `P0` (raised by a function);
  ///   and PostgREST's `PGRST1xx`, a request it cannot read.
  /// - **Transient**: everything else. Lost connections, timeouts and
  ///   overload (`08`, `40`, `53`, `57`), an expired token (`PGRST3xx`), a
  ///   server not yet migrated (`PGRST2xx`), HTTP errors, and anything
  ///   unknown: the outbox keeps it and tries again later.
  ///
  /// A refusal by `push` names its change in the hint: `change <n>`.
  static SyncError errorOf(PostgrestException e) {
    final code = e.code;
    final refused =
        code != null &&
        (code.startsWith('22') ||
            code.startsWith('23') ||
            code.startsWith('42') ||
            code.startsWith('P0') ||
            code.startsWith('PGRST1'));
    if (!refused) return SyncError.transient(e.message, code: code);
    final index = RegExp(r'^change (\d+)$').firstMatch(e.hint ?? '');
    return SyncError.refused(
      e.message,
      code: code,
      changeIndex: index == null ? null : int.parse(index[1]!),
    );
  }
}
