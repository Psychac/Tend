import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../../platform/share_text.dart';
import '../../../social/app_social.dart';
import '../../../social/social_server.dart';
import '../../../words/words.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import 'people_kit.dart';
import 'sign_in_screen.dart';

/// + Add someone (UX 3.9), from an item's page, on two pages: who does it,
/// with the goal or the turns that answer brings (ShareHow.dc.html), then the
/// invite, what it says and what they will see (Invite.dc.html). Signing in
/// comes between them, only for who has not.
///
/// Anyone and Take turns can be chosen; both of us is still to come (SO5).
class AddSomeoneScreen extends StatefulWidget {
  const AddSomeoneScreen({super.key, required this.item, this.kind});
  final Item item;

  /// How to share it, when that was said on the way here: picked already.
  final InviteKind? kind;

  @override
  State<AddSomeoneScreen> createState() => _AddSomeoneScreenState();
}

class _AddSomeoneScreenState extends State<AddSomeoneScreen> {
  /// An item already Shared (nobody joined, or they left) can only be shared
  /// again (SO1): how to share it is not asked.
  late final bool _alreadyShared = widget.item.mode == ItemMode.shared;
  late InviteKind _kind = _alreadyShared
      ? InviteKind.shared
      : widget.kind ?? InviteKind.together;
  late int _goal = suggestedPairGoal(widget.item.versions.last).perMonth;
  late final bool _canTakeTurns = canTakeTurns(widget.item.versions.last);
  late bool _turns = _canTakeTurns && turnStartOf(widget.item)?.first != null;
  String? _token;
  bool _busy = false;
  bool _copied = false;
  String? _error;

  /// The invite; the account it needs is asked for first, when there is none.
  Future<void> _next() async {
    if (await ensureSignedIn(context) && mounted) await _invite();
  }

  Future<void> _invite() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = await SocialScope.read(context).invite(
        widget.item,
        kind: _kind,
        // A goal is the pair's (SO8); a Shared item has none.
        goal: _kind == InviteKind.together ? PairGoal(_goal) : null,
        turns: _turns,
      );
      if (mounted) {
        setState(() => _token = token);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = socialMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The invite page (tech spec 9.4, TX66): the app, how to install it,
  /// and the code. The app also takes this link pasted (parseInviteToken).
  String get _inviteText {
    final what = switch (_kind) {
      InviteKind.together => 'Do “${widget.item.name}” with me on Tend',
      InviteKind.shared => 'Share “${widget.item.name}” with me on Tend',
    };
    return '$what: ${SocialScope.read(context).inviteSite}/i/$_token';
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _inviteText));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _send() async {
    if (!await shareText(_inviteText)) await _copy();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final item = widget.item;
    final asking = _token == null;

    return Scaffold(
      appBar: const PageBar(),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: Space.x12, bottom: Space.x24),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.margin),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          asking ? 'Who does it?' : 'Ready to send',
                          style: t.title1,
                        ),
                      ),
                      const SizedBox(height: Space.x4),
                      Text(
                        asking
                            ? '${item.name} · '
                                  '${versionSentence(item.versions.last)}'
                            : 'It works once, for 7 days.',
                        style: t.intro,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.x16),
                ...asking ? _who(t) : _ready(t),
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
                        key: const ValueKey('add-someone-error'),
                        style: t.callout.copyWith(
                          color: context.colors.warning,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          PageActions(
            children: asking
                ? [
                    TendButton(
                      key: const ValueKey('add-someone-next'),
                      label: _busy ? 'Making the invite…' : 'Make the invite',
                      line: UiIcon.ticket,
                      onPressed: _busy ? null : _next,
                    ),
                  ]
                : [
                    TendButton(
                      key: const ValueKey('copy-invite'),
                      label: _copied ? 'Copied' : 'Copy it',
                      line: _copied ? UiIcon.tick : UiIcon.copy,
                      tone: TendButtonTone.secondary,
                      onPressed: _copy,
                    ),
                    TendButton(
                      key: const ValueKey('send-invite'),
                      label: 'Send the invite',
                      line: UiIcon.share,
                      onPressed: _send,
                    ),
                  ],
          ),
        ],
      ),
    );
  }

  List<Widget> _who(TendType t) => [
    if (!_alreadyShared) ...[
      ChoiceRow(
        key: const ValueKey('mode-each'),
        icon: UiIcon.people,
        title: 'We each do it',
        subtitle: 'You each mark your own, and see each other’s progress',
        selected: _kind == InviteKind.together,
        first: true,
        onTap: () => setState(() => _kind = InviteKind.together),
      ),
      ChoiceRow(
        key: const ValueKey('mode-one'),
        icon: UiIcon.tick,
        title: 'One of us does it',
        subtitle: 'Once one of you has, it’s done for both',
        selected: _kind == InviteKind.shared,
        onTap: () => setState(() => _kind = InviteKind.shared),
      ),
    ],
    if (_kind == InviteKind.shared) ...[
      if (!_alreadyShared) const SectionHeading('Whose job is it?'),
      ChoiceRow(
        key: const ValueKey('who-anyone'),
        icon: UiIcon.people,
        title: 'Anyone',
        subtitle: 'Whoever gets to it. You’re both reminded until it’s done',
        selected: !_turns,
        first: true,
        onTap: () => setState(() => _turns = false),
      ),
      // Not for a one-off: there is no next time to pass it on to.
      if (_canTakeTurns)
        ChoiceRow(
          key: const ValueKey('who-turns'),
          icon: UiIcon.turns,
          title: 'Take turns',
          subtitle: 'Only the one whose turn it is gets reminded. You go first',
          selected: _turns,
          onTap: () => setState(() => _turns = true),
        ),
    ] else ...[
      const SectionHeading('A goal for the two of you'),
      ColoredBox(
        color: context.colors.card,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.margin,
            vertical: Space.x12,
          ),
          child: CountStepper(
            key: const ValueKey('goal-stepper'),
            value: '$_goal',
            unitLine: 'times a month, between you',
            fill: context.colors.field,
            onMinus: _goal > 1 ? () => setState(() => _goal--) : null,
            onPlus: _goal < 200 ? () => setState(() => _goal++) : null,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          0,
        ),
        child: Text(
          'Suggested from how often you do it, for two.',
          style: t.subhead,
        ),
      ),
    ],
  ];

  List<Widget> _ready(TendType t) => [
    const SectionHeading('Your message'),
    Container(
      color: context.colors.card,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.margin,
        vertical: Space.x16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_inviteText, style: t.body),
          const SizedBox(height: Space.x12),
          Text('Or they can type this code in Tend:', style: t.subhead),
          SelectableText(
            _token!,
            key: const ValueKey('invite-code'),
            style: t.headline,
          ),
        ],
      ),
    ),
    const SectionHeading('What they will see'),
    NavRow(
      icon: UiIcon.tick,
      title: switch (_kind) {
        InviteKind.together => 'When you do it, your total and your streak',
        InviteKind.shared => 'When it’s done, and who did it',
      },
      first: true,
    ),
    const SectionHeading('What they won’t'),
    const NavRow(
      icon: UiIcon.lock,
      title: 'Your notes, and everything else in Tend',
      first: true,
    ),
  ];
}
