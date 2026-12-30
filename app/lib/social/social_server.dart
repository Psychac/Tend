import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase/supabase.dart';
import 'package:tend_domain/tend_domain.dart';

/// The server calls of tech spec 9.10: made directly, needing the network,
/// never through the outbox.

enum InviteKind {
  /// "We each do it" (12.3).
  together,

  /// "One of us does it" (12.2), from v0.3.
  shared,
}

/// Whether an invite can still be used.
enum InviteState { open, used, expired, own, unknown }

/// What the invited person sees before joining (UX 3.9, InviteAccept).
class InvitePreview {
  const InvitePreview({
    required this.state,
    this.kind,
    this.expiresAt,
    this.inviterName,
    this.itemName,
    this.colour,
    this.icon,
    this.presetId,
    this.schedule,
    this.tracks,
    this.goal,
    this.turns,
  });

  static const unknown = InvitePreview(state: InviteState.unknown);

  /// `invite_preview`'s answer. Anything it cannot read reads as unknown.
  factory InvitePreview.fromJson(Object? json) {
    if (json is! Map) return unknown;
    final state = InviteState.values.asNameMap()[json['state']];
    if (state == null || state == InviteState.unknown) return unknown;
    final item = json['item'] is Map
        ? json['item'] as Map<Object?, Object?>
        : const <Object?, Object?>{};
    final version = json['version'] is Map
        ? json['version'] as Map<Object?, Object?>
        : null;
    Schedule? schedule;
    List<Track>? tracks;
    try {
      if (version?['schedule'] case final Map<Object?, Object?> s) {
        schedule = Schedule.fromJson(s.cast<String, Object?>());
      }
      if (version?['tracks'] case final List<Object?> t) {
        tracks = [
          for (final x in t)
            Track.fromJson((x! as Map).cast<String, Object?>()),
        ];
      }
    } on Object {
      // An item this app cannot read yet: shown without its schedule.
      schedule = null;
      tracks = null;
    }
    final expires = json['expires_at'] as String?;
    return InvitePreview(
      state: state,
      kind: InviteKind.values.asNameMap()[json['kind']],
      expiresAt: expires == null ? null : DateTime.tryParse(expires),
      inviterName: json['inviter'] as String?,
      itemName: item['name'] as String?,
      colour: item['colour'] as String?,
      icon: item['icon'] as String?,
      presetId: item['preset_id'] as String?,
      schedule: schedule,
      tracks: tracks,
      goal: PairGoal.fromJson(json['goal']),
      turns: json['turns'] is bool ? json['turns'] as bool : null,
    );
  }

  final InviteState state;
  final InviteKind? kind;
  final DateTime? expiresAt;
  final String? inviterName;
  final String? itemName;
  final String? colour;
  final String? icon;
  final String? presetId;
  final Schedule? schedule;
  final List<Track>? tracks;
  final PairGoal? goal;

  /// Whether a Shared item is taken in turns (SO3a). Null from a server that
  /// does not say yet.
  final bool? turns;

  /// Whether joining can be offered: open, and an item this app can copy.
  bool get canJoin =>
      state == InviteState.open &&
      kind != null &&
      itemName != null &&
      (kind == InviteKind.shared || schedule != null);
}

/// Why a social call failed, in the terms a screen needs.
enum SocialFailure {
  /// No network or the server is away: try again later (TX85).
  offline,

  /// No account, or the session ended: sign in again.
  signedOut,

  /// The invite is no longer open (used, expired, own or unknown).
  inviteClosed,

  /// The inviter's side has gone: they stopped doing it, or it is already
  /// kept with someone.
  notAvailable,

  /// The server refused for another reason.
  refused,

  /// This build has no server (TX63): it is solo only.
  noServer,
}

class SocialError implements Exception {
  const SocialError(this.failure, [this.detail]);
  final SocialFailure failure;

  /// For a diagnostic line; never shown as is.
  final String? detail;

  @override
  String toString() =>
      'SocialError(${failure.name}${detail == null ? '' : ', $detail'})';
}

/// `create_invite`, `invite_preview`, `accept_invite`, `leave_pairing` and
/// `leave_item` (tech spec 9.10, `supabase/README.md`).
abstract class SocialServer {
  /// An invite for the person's own [itemId], already uploaded. Returns the
  /// token.
  Future<String> createInvite(String itemId, InviteKind kind, {PairGoal? goal});

  /// What [token] invites to. Works signed out.
  Future<InvitePreview> invitePreview(String token);

  /// Joins through [token]; for Together, [copyItemId] is the person's own
  /// copy, already uploaded.
  Future<void> acceptInvite(String token, {String? copyItemId});

  Future<void> leavePairing(String pairingId);
  Future<void> leaveItem(String itemId);
}

typedef Rpc = Future<Object?> Function(String fn, Map<String, Object?> params);

/// [SocialServer] through the Supabase client.
class SupabaseSocialServer implements SocialServer {
  SupabaseSocialServer(SupabaseClient client)
    : _rpc = ((fn, params) => client.rpc(fn, params: params));

  SupabaseSocialServer.withRpc(Rpc rpc) : _rpc = rpc;

  final Rpc _rpc;

  @override
  Future<String> createInvite(
    String itemId,
    InviteKind kind, {
    PairGoal? goal,
  }) async {
    final token = await _call('create_invite', {
      'p_item_id': itemId,
      'p_kind': kind.name,
      'p_goal': goal?.toJson(),
    });
    if (token is! String) {
      throw const SocialError(SocialFailure.refused, 'no token');
    }
    return token;
  }

  @override
  Future<InvitePreview> invitePreview(String token) async =>
      InvitePreview.fromJson(await _call('invite_preview', {'p_token': token}));

  @override
  Future<void> acceptInvite(String token, {String? copyItemId}) =>
      _call('accept_invite', {'p_token': token, 'p_item_id': copyItemId});

  @override
  Future<void> leavePairing(String pairingId) =>
      _call('leave_pairing', {'p_pairing_id': pairingId});

  @override
  Future<void> leaveItem(String itemId) =>
      _call('leave_item', {'p_item_id': itemId});

  Future<Object?> _call(String fn, Map<String, Object?> params) async {
    try {
      return await _rpc(fn, params);
    } on PostgrestException catch (e) {
      throw errorOf(e);
    } on AuthException catch (e) {
      throw SocialError(SocialFailure.signedOut, e.message);
    } on SocketException catch (e) {
      throw SocialError(SocialFailure.offline, e.message);
    } on HandshakeException catch (e) {
      throw SocialError(SocialFailure.offline, e.message);
    } on ClientException catch (e) {
      throw SocialError(SocialFailure.offline, e.message);
    } on TimeoutException catch (e) {
      throw SocialError(SocialFailure.offline, e.message);
    }
  }

  /// The failure a refusal from the functions in `0300_rules` means.
  static SocialError errorOf(PostgrestException e) {
    final code = e.code ?? '';
    final message = e.message;
    final failure = switch (code) {
      'P0002' => SocialFailure.inviteClosed,
      '42501' when message.contains('sign in') => SocialFailure.signedOut,
      '23514'
          when message.contains('used') ||
              message.contains('expired') ||
              message.contains('your own invite') =>
        SocialFailure.inviteClosed,
      '23514'
          when message.contains('no longer') || message.contains('already') =>
        SocialFailure.notAvailable,
      _ when code.startsWith('PGRST3') => SocialFailure.signedOut,
      _
          when code.startsWith('08') ||
              code.startsWith('5') ||
              code == '40001' ||
              code == '40P01' =>
        SocialFailure.offline,
      _ => SocialFailure.refused,
    };
    return SocialError(failure, '$code $message');
  }
}
