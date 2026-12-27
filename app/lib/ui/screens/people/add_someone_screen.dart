import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../../social/app_social.dart';
import '../../../social/social_server.dart';
import '../../../words/words.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import 'people_kit.dart';
import 'sign_in_screen.dart';

/// + Add someone (UX 3.9, AddSomeone.dc.html), from an item's page, in four
/// steps: how to share it, then the goal ("We each do it") or who does it
/// ("One of us does it"), sign in (skipped when signed in), and the invite.
///
/// In v1 only Team up and Anyone can be chosen; Friendly race, Take turns and
/// Both of us show as Coming later (delivery, decided 7 Dec; SO5). "One of us
/// does it" can be chosen from v0.3 (v0.3 step 6).
class AddSomeoneScreen extends StatefulWidget {
  const AddSomeoneScreen({super.key, required this.item});
  final Item item;

  @override
  State<AddSomeoneScreen> createState() => _AddSomeoneScreenState();
}

class _AddSomeoneScreenState extends State<AddSomeoneScreen> {
  /// An item already Shared (nobody joined, or they left) can only be shared
  /// again (SO1): how to share it is not asked.
  late final bool _alreadyShared = widget.item.mode == ItemMode.shared;
  late _Step _step = _alreadyShared ? _Step.details : _Step.mode;
  late InviteKind _kind = _alreadyShared
      ? InviteKind.shared
      : InviteKind.together;
  late int _goal = suggestedPairGoal(widget.item.versions.last).perMonth;
  String? _token;
  bool _busy = false;
  bool _copied = false;
  String? _error;

  void _back() {
    if (_step == _Step.mode ||
        _step == _Step.invite ||
        (_step == _Step.details && _alreadyShared)) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _step = _step == _Step.signIn ? _Step.details : _Step.mode;
      _error = null;
    });
  }

  Future<void> _next() async {
    if (_step == _Step.mode) {
      setState(() => _step = _Step.details);
    } else if (_step == _Step.details) {
      if (SocialScope.read(context).signedIn) {
        await _invite();
      } else {
        setState(() => _step = _Step.signIn);
      }
    }
  }

  Future<void> _signIn() async {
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
      );
      if (mounted) {
        setState(() {
          _token = token;
          _step = _Step.invite;
        });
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

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final item = widget.item;
    final title = switch (_step) {
      _Step.mode => 'How do you want to share it?',
      _Step.details => switch (_kind) {
        InviteKind.together => 'Your goal together',
        InviteKind.shared => 'Who does it?',
      },
      _Step.signIn => 'Sign in to share',
      _Step.invite => 'Invite them',
    };

    final body = <Widget>[
      if (_step == _Step.mode) ...[
        _ModeCard(
          key: const ValueKey('mode-each'),
          label: 'We each do it',
          sub:
              'You both do it. Each of you marks your own, and you see each '
              'other’s progress.',
          example: 'Like: gym with a friend, reading, no sugar',
          selected: _kind == InviteKind.together,
          onTap: () => setState(() => _kind = InviteKind.together),
        ),
        const SizedBox(height: Space.x12),
        _ModeCard(
          key: const ValueKey('mode-one'),
          label: 'One of us does it',
          sub:
              'One item for both of you. Whoever does it marks it, and it is '
              'done for both.',
          example: 'Like: bins, rent, watering the plants',
          selected: _kind == InviteKind.shared,
          onTap: () => setState(() => _kind = InviteKind.shared),
        ),
      ],
      if (_step == _Step.details && _kind == InviteKind.shared) ...[
        TendCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RadioCard(
                key: const ValueKey('who-anyone'),
                label: 'Anyone (usual)',
                subtitle:
                    'Whoever gets to it. Reminders go to both of you, and '
                    'clear for both when one marks it done.',
                selected: true,
                onTap: () {},
              ),
              const SizedBox(height: Space.x8),
              const _ComingLater(
                child: _GreyOption(
                  key: ValueKey('who-turns'),
                  label: 'Take turns',
                  sub: 'Reminders go to the one whose turn it is.',
                ),
              ),
              const SizedBox(height: Space.x8),
              const _ComingLater(
                child: _GreyOption(
                  key: ValueKey('who-both'),
                  label: 'Both of us',
                  sub: 'Each does their part. Reminders go to whoever hasn’t.',
                ),
              ),
            ],
          ),
        ),
      ],
      if (_step == _Step.details && _kind == InviteKind.together) ...[
        TendCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'You each keep your own schedule. Set a goal for the two of '
                'you each month.',
                style: t.intro,
              ),
              const SizedBox(height: Space.x16),
              CountStepper(
                key: const ValueKey('goal-stepper'),
                value: '$_goal',
                unitLine: 'sessions between you a month',
                onMinus: _goal > 1 ? () => setState(() => _goal--) : null,
                onPlus: _goal < 200 ? () => setState(() => _goal++) : null,
              ),
              const SizedBox(height: Space.x12),
              Text(
                'Suggested from how often you do it, for two.',
                style: t.subhead,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.x16),
        TendCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('How to play it', style: t.headline),
              const SizedBox(height: Space.x8),
              RadioCard(
                label: 'Team up (recommended)',
                subtitle: 'One shared total. Cheer each other on.',
                selected: true,
                onTap: () {},
              ),
              const SizedBox(height: Space.x8),
              const _ComingLater(
                child: _GreyOption(
                  label: 'Friendly race',
                  sub:
                      'Weekly rounds, scored on how well each keeps their own '
                      'target.',
                ),
              ),
            ],
          ),
        ),
      ],
      if (_step == _Step.signIn) ...[
        Text(
          'Sharing needs an account so your phones can sync. Your other '
          'things stay on this phone and private.',
          style: t.body.copyWith(color: colors.inkSecondary),
        ),
        const SizedBox(height: Space.x16),
        TendButton(
          key: const ValueKey('continue-email'),
          label: _busy ? 'Making the invite…' : 'Continue with email',
          tone: TendButtonTone.ink,
          onPressed: _busy ? null : _signIn,
        ),
      ],
      if (_step == _Step.invite) ...[
        TendCard(
          padding: const EdgeInsets.all(Space.x20),
          child: Column(
            children: [
              Text(
                switch (_kind) {
                  InviteKind.together =>
                    'Invite someone to do ${item.name} with you',
                  InviteKind.shared =>
                    'Invite someone to share ${item.name} with you',
                },
                textAlign: TextAlign.center,
                style: t.headline,
              ),
              const SizedBox(height: Space.x12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Space.x12),
                decoration: BoxDecoration(
                  color: colors.field,
                  borderRadius: Corner.radius(Corner.sm),
                ),
                child: SelectableText(
                  _token ?? '',
                  key: const ValueKey('invite-code'),
                  textAlign: TextAlign.center,
                  style: t.callout.copyWith(color: colors.inkSecondary),
                ),
              ),
              const SizedBox(height: Space.x12),
              Text(
                'Works for 7 days. Only what you share here is visible to '
                'them.',
                textAlign: TextAlign.center,
                style: t.subhead,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.x16),
        TendButton(
          key: const ValueKey('copy-invite'),
          label: _copied ? 'Copied · send it to them' : 'Copy the invite',
          onPressed: _copy,
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: Space.x12),
        Semantics(
          liveRegion: true,
          child: Text(
            _error!,
            key: const ValueKey('add-someone-error'),
            style: t.callout.copyWith(color: colors.warning),
          ),
        ),
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const LineIcon.ui(UiIcon.back, strokeWidth: 2.2),
          onPressed: _back,
        ),
        centerTitle: true,
        title: _StepDots(step: _step),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x12,
          Space.margin,
          Space.pageEnd,
        ),
        children: [
          Row(
            children: [
              IconSquare(iconKey: item.icon, colourKey: item.colour, size: 32),
              const SizedBox(width: Space.x8),
              Expanded(
                child: Text(
                  '${item.name} · ${versionSentence(item.versions.last)}',
                  style: t.intro.weight(FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x16),
          Semantics(header: true, child: Text(title, style: t.title1)),
          const SizedBox(height: Space.x16),
          ...body,
        ],
      ),
      bottomNavigationBar: _step.index < _Step.signIn.index
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.margin,
                  Space.x16,
                  Space.margin,
                  Space.x12,
                ),
                child: TendButton(
                  key: const ValueKey('add-someone-next'),
                  label: _busy ? 'Making the invite…' : 'Next',
                  tone: TendButtonTone.ink,
                  onPressed: _busy ? null : _next,
                ),
              ),
            )
          : null,
    );
  }
}

/// The four steps: how to share, the details (the goal, or who does it),
/// signing in (skipped when already signed in), and the invite.
enum _Step { mode, details, signIn, invite }

/// Four dots, the current one long (AddSomeone.dc.html).
class _StepDots extends StatelessWidget {
  const _StepDots({required this.step});
  final _Step step;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'Step ${step.index + 1} of ${_Step.values.length}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in _Step.values) ...[
            if (s != _Step.mode) const SizedBox(width: Space.x8),
            AnimatedContainer(
              duration: Fade.standard,
              width: s == step ? 22 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: s.index <= step.index ? colors.ink : colors.control,
                borderRadius: BorderRadius.circular(Corner.tick),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A big choice card for step 1.
class _ModeCard extends StatelessWidget {
  const _ModeCard({
    super.key,
    required this.label,
    required this.sub,
    required this.example,
    required this.selected,
    this.onTap,
  });

  final String label;
  final String sub;
  final String example;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final card = Container(
      padding: const EdgeInsets.all(Space.x16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: Corner.radius(Corner.lg),
        border: Border.all(
          color: selected ? colors.ink : colors.card,
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: t.title3)),
              _Dot(on: selected),
            ],
          ),
          const SizedBox(height: Space.x8),
          Text(sub, style: t.intro),
          const SizedBox(height: Space.x8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.x8,
              vertical: Space.x8,
            ),
            decoration: BoxDecoration(
              color: colors.field,
              borderRadius: Corner.radius(Corner.sm),
            ),
            child: Text(example, style: t.label.copyWith(color: colors.ink)),
          ),
        ],
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(onTap: onTap, child: card),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: on ? colors.ink : colors.dashed, width: 2),
      ),
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? colors.ink : Colors.transparent,
        ),
      ),
    );
  }
}

/// "Coming later": shown, greyed, and doing nothing when tapped.
class _ComingLater extends StatelessWidget {
  const _ComingLater({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    enabled: false,
    hint: 'Coming later',
    child: Opacity(opacity: 0.5, child: IgnorePointer(child: child)),
  );
}

class _LaterLabel extends StatelessWidget {
  const _LaterLabel();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.x8,
      vertical: Space.x2,
    ),
    decoration: BoxDecoration(
      color: context.colors.field,
      borderRadius: Corner.radius(Corner.pill),
    ),
    child: Text('Coming later', style: context.type.label),
  );
}

class _GreyOption extends StatelessWidget {
  const _GreyOption({super.key, required this.label, required this.sub});
  final String label;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.x16,
        vertical: Space.x12,
      ),
      decoration: BoxDecoration(
        borderRadius: Corner.radius(Corner.md),
        border: Border.all(color: colors.track, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: t.chip.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: Space.x2),
                Text(sub, style: t.subhead),
              ],
            ),
          ),
          const _LaterLabel(),
        ],
      ),
    );
  }
}
