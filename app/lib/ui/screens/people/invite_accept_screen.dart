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
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.margin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PersonAvatar(id: who, name: who, size: 48),
            const SizedBox(height: Space.x12),
            Semantics(
              header: true,
              child: Text(
                !shared
                    ? '$who wants to do “$item” with you'
                    : p.turns == true
                    ? '$who wants to take turns with “$item”'
                    : '$who wants to share “$item”',
                style: t.title1,
              ),
            ),
            const SizedBox(height: Space.x4),
            Text(
              shared
                  ? 'When one of you does it, it’s done for both.'
                  : 'You each do it, and mark your own.',
              style: t.intro,
            ),
          ],
        ),
      ),
      const SectionHeading('How it works'),
      if (p.schedule != null)
        NavRow(
          icon: UiIcon.calendar,
          first: true,
          title: versionSentence(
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
          subtitle: shared ? null : 'Yours to change',
        ),
      if (p.goal case final goal?)
        NavRow(
          icon: UiIcon.bars,
          title: '${goal.perMonth} times a month, between you',
        ),
      if (shared)
        switch (p.turns) {
          true => NavRow(
            icon: UiIcon.bell,
            title: 'Reminders only on your turn',
            subtitle: '$who goes first',
          ),
          false => const NavRow(
            icon: UiIcon.bell,
            title: 'You’re both reminded',
            subtitle: 'Anyone can do it. Reminders stop once one of you has',
          ),
          // The server does not say yet: nothing that may be wrong.
          null => const NavRow(
            icon: UiIcon.bell,
            title: 'Your own reminder',
            subtitle: 'Yours to change',
          ),
        },
      NavRow(
        icon: UiIcon.lock,
        title: shared
            ? '$who sees when you did it'
            : '$who sees when you do it, and your total',
        subtitle: 'Never your notes, or anything else',
      ),
      if (!SocialScope.of(context).signedIn)
        const NavRow(
          icon: UiIcon.you,
          title: 'It needs an account',
          subtitle: 'So your phones can keep up with each other',
        ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x16,
            Space.margin,
            0,
          ),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              key: const ValueKey('invite-error'),
              style: t.callout.copyWith(color: colors.warning),
            ),
          ),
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
            : '“$item” is on your Today, and you can both see how it goes.',
        textAlign: TextAlign.center,
        style: t.body.copyWith(color: colors.inkSecondary),
      ),
    ];

    return Scaffold(
      appBar: const PageBar(close: true),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                _joined ? Space.margin : 0,
                Space.x12,
                _joined ? Space.margin : 0,
                Space.x24,
              ),
              children: _joined ? joined : asking,
            ),
          ),
          PageActions(
            children: _joined
                ? [
                    TendButton(
                      key: const ValueKey('see-today'),
                      label: 'See Today',
                      line: UiIcon.today,
                      onPressed: _seeToday,
                    ),
                  ]
                : [
                    TendButton(
                      key: const ValueKey('join'),
                      label: _busy
                          ? 'Joining…'
                          : p.inviterName == null
                          ? 'Join'
                          : 'Join $who',
                      line: UiIcon.people,
                      onPressed: _busy || !p.canJoin ? null : _join,
                    ),
                    TendButton(
                      key: const ValueKey('not-now'),
                      label: 'Not now',
                      tone: TendButtonTone.quiet,
                      onPressed: _busy ? null : _notNow,
                    ),
                  ],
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
