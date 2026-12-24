import 'package:material_ui/material_ui.dart';
import 'package:tend_data/tend_data.dart' show SyncState, SyncStatus;

import '../../../social/app_social.dart';
import '../../../social/social_model.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import 'people_kit.dart';
import 'sign_in_screen.dart';

/// Account and sharing in Settings: signed in or not, the sync status
/// (TX48), changes the server refused (TX85), and Sign out (TX86). Hidden
/// in a build without a server (TX63).
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context) {
    final social = SocialScope.maybeOf(context);
    if (social == null || !social.hasServer) return const SizedBox.shrink();
    final t = context.type;
    final status = social.syncStatus;
    final signedIn = social.signedIn;
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: TendCard(
        key: const ValueKey('account-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text('Account', style: t.headline)),
            const SizedBox(height: Space.x2),
            Text(
              signedIn
                  ? 'Signed in. Your things are kept in your account, so '
                        'you can share them.'
                  : 'Not signed in. Everything stays on this phone. Sign in '
                        'to do things with other people.',
              style: t.subhead.copyWith(height: 1.45),
            ),
            if (signedIn) ...[
              const SizedBox(height: Space.x12),
              _StatusLine(status: status),
            ],
            if (signedIn && status.state == SyncState.needsAttention) ...[
              const SizedBox(height: Space.x12),
              _Refused(social: social, status: status),
            ],
            const SizedBox(height: Space.x12),
            signedIn
                ? TendButton(
                    key: const ValueKey('sign-out'),
                    label: 'Sign out',
                    tone: TendButtonTone.secondary,
                    onPressed: () => _signOut(context, social),
                  )
                : TendButton(
                    key: const ValueKey('sign-in'),
                    label: 'Sign in',
                    tone: TendButtonTone.ink,
                    onPressed: () => ensureSignedIn(context),
                  ),
          ],
        ),
      ),
    );
  }
}

/// "Up to date", "Sharing…", "Offline · 3 changes waiting".
String syncStatusLine(SyncStatus s) {
  final waiting = s.pending == 0
      ? ''
      : ' · ${s.pending} ${s.pending == 1 ? 'change' : 'changes'} waiting';
  return switch (s.state) {
    SyncState.off => 'Not sharing',
    SyncState.offline => 'Offline$waiting. It will catch up by itself.',
    SyncState.syncing => 'Sharing…',
    SyncState.upToDate => 'Up to date',
    SyncState.needsAttention => 'Some changes couldn’t be shared',
  };
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.status});
  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final attention = status.state == SyncState.needsAttention;
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: switch (status.state) {
                SyncState.upToDate => colors.accent,
                SyncState.needsAttention => colors.warning,
                _ => colors.muted,
              },
            ),
          ),
          const SizedBox(width: Space.x8),
          Expanded(
            child: Text(
              syncStatusLine(status),
              key: const ValueKey('sync-status'),
              style: t.callout.copyWith(
                color: attention ? colors.warning : colors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The refused changes (TX85): try them again, or keep them on this phone
/// only and stop trying.
class _Refused extends StatelessWidget {
  const _Refused({required this.social, required this.status});
  final SocialModel social;
  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final n = status.quarantined;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          n <= 1
              ? 'One change was turned down by the server. It is safe on this '
                    'phone.'
              : '$n changes were turned down by the server. They are safe '
                    'on this phone.',
          style: t.subhead,
        ),
        const SizedBox(height: Space.x12),
        Row(
          children: [
            Expanded(
              child: TendButton(
                key: const ValueKey('keep-here'),
                label: 'Keep on this phone',
                tone: TendButtonTone.secondary,
                onPressed: () async {
                  await social.keepRefusedHere();
                  if (context.mounted) {
                    showMessage(context, 'Kept on this phone only.');
                  }
                },
              ),
            ),
            const SizedBox(width: Space.x8),
            Expanded(
              child: TendButton(
                key: const ValueKey('retry-refused'),
                label: 'Try again',
                tone: TendButtonTone.ink,
                onPressed: social.retryRefused,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> _signOut(BuildContext context, SocialModel social) async {
  final pending = social.syncStatus.pending;
  final sure = await showTendSheet<bool>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(title: 'Sign out?'),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x16),
          child: Text(
            [
              'Everything stays on this phone, and sharing stops until you '
                  'sign in again.',
              if (pending > 0)
                '$pending ${pending == 1 ? 'change' : 'changes'} not sent '
                    'yet will go up then.',
            ].join(' '),
            style: context.type.subhead,
          ),
        ),
        TendButton(
          key: const ValueKey('sign-out-confirm'),
          label: 'Sign out',
          tone: TendButtonTone.ink,
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
      ],
    ),
  );
  if (sure != true) return;
  try {
    await social.signOut();
  } catch (e) {
    if (context.mounted) showMessage(context, socialMessage(e));
  }
}
