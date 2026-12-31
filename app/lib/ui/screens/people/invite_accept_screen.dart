import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../../social/app_social.dart';
import '../../../social/social_server.dart';
import '../../../words/words.dart';
import '../../close_route.dart';
import '../../feedback.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import '../../shell.dart';
import 'people_kit.dart';
import 'sign_in_screen.dart';

/// An invite, the other person's view (UX 3.9, InviteAccept.dc.html): who
/// invites, the item and what doing it together, or sharing it, means, then
/// Join or Not now. After joining: both faces and See Today.
class InviteAcceptScreen extends StatefulWidget {
  const InviteAcceptScreen({
    super.key,
    required this.token,
    required this.preview,
  });

  final String token;
  final InvitePreview preview;

  @override
  State<InviteAcceptScreen> createState() => _InviteAcceptScreenState();
}

class _InviteAcceptScreenState extends State<InviteAcceptScreen> {
  bool _busy = false;
  bool _joined = false;
  String? _error;

  Future<void> _join() async {
    if (!await ensureSignedIn(context) || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SocialScope.read(context).join(widget.token);
      if (mounted) setState(() => _joined = true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = socialMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _notNow() async {
    final close = closerOf(context);
    await SocialScope.read(context).notNow(widget.token);
    close();
  }

  void _seeToday() {
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    Shell.selectTab(nav.context, ShellTab.today);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final p = widget.preview;
    final who = p.inviterName ?? 'Someone';
    final item = p.itemName ?? 'something';
    final shared = p.kind == InviteKind.shared;

    final asking = <Widget>[
      const SizedBox(height: Space.x16),
      Center(
        child: PersonAvatar(id: who, name: who, size: 72),
      ),
      const SizedBox(height: Space.x12),
      Semantics(
        header: true,
        child: Text(
          shared
              ? '$who wants to share\n“$item”'
              : '$who wants to do\n“$item” with you',
          textAlign: TextAlign.center,
          style: t.title1.copyWith(height: 1.2),
        ),
      ),
      const SizedBox(height: Space.x12),
      Text(
        shared
            ? 'One of you does it. Whoever does it marks it, and it is done '
                  'for both.'
            : 'You each do it. Each of you marks your own, and you see each '
                  'other’s progress.',
        textAlign: TextAlign.center,
        style: t.body.copyWith(color: colors.inkSecondary),
      ),
      const SizedBox(height: Space.x20),
      Container(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: Corner.radius(Corner.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (p.schedule != null)
              _Fact(
                'How often',
                versionSentence(
                  ItemVersion(
                    id: '',
                    itemId: '',
                    effectiveFrom: p.schedule!.startOn ?? LocalDate(2000, 1, 1),
                    tracks: p.tracks ?? [Track.check()],
                    schedule: p.schedule!,
                    createdAt: DateTime.utc(2000),
                    createdBy: '',
                  ),
                ),
              ),
            if (p.goal case final goal?)
              _Fact('Goal together', '${goal.perMonth} a month'),
            if (shared)
              ...switch (p.turns) {
                true => const [
                  _Fact('Who does it', 'You take turns'),
                  _Fact('Reminders', 'Only when it’s your turn'),
                ],
                false => const [
                  _Fact('Who does it', 'Anyone'),
                  _Fact('Reminders', 'Both of you, until one is done'),
                ],
                // The server does not say yet: nothing that may be wrong.
                null => const [_Fact('Reminders', 'Your own, to change')],
              }
            else
              const _Fact('Your own copy', 'Your schedule, your reminders'),
            const _Fact('Needs', 'An account, to sync'),
            Padding(
              padding: const EdgeInsets.all(Space.x16),
              child: Text(
                shared
                    ? '$who will see when you mark it done, never your notes. '
                          'Nothing else of yours is shared.'
                    : '$who will see your count and the total, never your '
                          'notes. Nothing else of yours is shared.',
                style: t.subhead,
              ),
            ),
          ],
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: Space.x12),
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            key: const ValueKey('invite-error'),
            style: t.callout.copyWith(color: colors.warning),
          ),
        ),
      ],
      const SizedBox(height: Space.x24),
      TendButton(
        key: const ValueKey('join'),
        label: _busy ? 'Joining…' : 'Join',
        onPressed: _busy || !p.canJoin ? null : _join,
      ),
      const SizedBox(height: Space.x8),
      TendButton(
        key: const ValueKey('not-now'),
        label: 'Not now',
        tone: TendButtonTone.quiet,
        onPressed: _busy ? null : _notNow,
      ),
    ];

    final joined = <Widget>[
      const SizedBox(height: Space.x64),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PersonAvatar(id: who, name: who, size: 64, ring: colors.paper),
          Transform.translate(
            offset: const Offset(-14, 0),
            child: PersonAvatar(
              id: null,
              me: true,
              size: 64,
              ring: colors.paper,
            ),
          ),
        ],
      ),
      const SizedBox(height: Space.x16),
      Semantics(
        header: true,
        liveRegion: true,
        child: Text(
          shared
              ? 'You and $who share it now'
              : 'You and $who do it together now',
          textAlign: TextAlign.center,
          style: t.title1,
        ),
      ),
      const SizedBox(height: Space.x12),
      Text(
        // A shared item keeps the inviter's days, so it may not be due today.
        shared
            ? '“$item” shows on your Today when it is due. You can change your '
                  'reminder without changing $who’s.'
            : '“$item” is on your Today, with $who’s face on the tile.',
        textAlign: TextAlign.center,
        style: t.body.copyWith(color: colors.inkSecondary),
      ),
      const SizedBox(height: Space.x40),
      TendButton(
        key: const ValueKey('see-today'),
        label: 'See Today',
        tone: TendButtonTone.ink,
        onPressed: _seeToday,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const LineIcon.ui(UiIcon.close, strokeWidth: 2.4),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x12,
          Space.margin,
          Space.x40,
        ),
        children: _joined ? joined : asking,
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.k, this.v);
  final String k;
  final String v;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return CardRow(
      padding: const EdgeInsets.all(Space.x16),
      child: Row(
        children: [
          Text(k, style: t.intro),
          const SizedBox(width: Space.x12),
          Expanded(
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: t.chip.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the invite in [text] (a code or a link): its preview if it is
/// open, otherwise a message. For the People tab's "Have an invite?".
Future<void> openInvite(BuildContext context, String text) async {
  final social = SocialScope.read(context);
  final nav = Navigator.of(context);
  try {
    final (token, preview) = await social.open(text);
    if (!context.mounted) return;
    if (!preview.canJoin) {
      showMessage(
        context,
        preview.state == InviteState.own
            ? 'That’s your own invite. Send it to the other person.'
            : 'That invite has been used, has run out, or isn’t a Tend '
                  'invite.',
      );
      return;
    }
    await nav.push(
      MaterialPageRoute<void>(
        builder: (_) => InviteAcceptScreen(token: token, preview: preview),
        fullscreenDialog: true,
      ),
    );
  } on Object catch (e) {
    if (context.mounted) showMessage(context, socialMessage(e));
  }
}
