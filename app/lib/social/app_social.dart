import 'package:flutter/widgets.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/sqlite_store.dart';
import '../sync/app_sync.dart';
import 'social_model.dart';
import 'social_server.dart';

/// The social model's sync, through the app's scheduler, so its rounds
/// never overlap the scheduler's in this isolate (TX84).
class AppSocialSync implements SocialSync {
  AppSocialSync(this.app, this.store);
  final AppSync app;
  final SqliteStore store;

  @override
  Future<String?> account() => app.account.signedInAs();

  @override
  Future<void> round() => app.scheduler.roundNow('social call');

  @override
  Future<bool> uploaded(String itemId) async => !await store.unsent(itemId);
}

/// The received tables in the phone's database.
class SqliteSocialSource implements SocialSource {
  SqliteSocialSource(this.store);
  final SqliteStore store;

  @override
  Future<SocialData> load() => store.loadSocial();

  @override
  Future<void> addCheer(Cheer cheer) => store.addCheer(cheer);
}

/// A build with no server (TX63): nobody to share with, and every call says
/// so.
class NoServerSocial implements SocialServer, SocialSync {
  const NoServerSocial();

  static const _no = SocialError(SocialFailure.noServer);

  @override
  Future<String?> account() async => null;
  @override
  Future<void> round() async {}
  @override
  Future<bool> uploaded(String itemId) async => false;
  @override
  Future<String> createInvite(
    String itemId,
    InviteKind kind, {
    PairGoal? goal,
  }) => throw _no;
  @override
  Future<InvitePreview> invitePreview(String token) => throw _no;
  @override
  Future<void> acceptInvite(String token, {String? copyItemId}) => throw _no;
  @override
  Future<void> leavePairing(String pairingId) => throw _no;
  @override
  Future<void> leaveItem(String itemId) => throw _no;
}

/// Gives screens the social model and rebuilds them when it changes.
class SocialScope extends InheritedNotifier<SocialModel> {
  const SocialScope({
    super.key,
    required SocialModel social,
    required super.child,
  }) : super(notifier: social);

  static SocialModel of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SocialScope>();
    assert(scope != null, 'No SocialScope above this widget');
    return scope!.notifier!;
  }

  /// The model, or null when the app runs without people (tests of the
  /// solo screens).
  static SocialModel? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SocialScope>()?.notifier;

  /// Without rebuilding: for callbacks.
  static SocialModel read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<SocialScope>();
    assert(scope != null, 'No SocialScope above this widget');
    return scope!.notifier!;
  }
}
