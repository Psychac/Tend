import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../../social/app_social.dart';
import '../../../social/lately_text.dart';
import '../../../social/social_model.dart';
import '../../../social/social_server.dart';
import '../../../words/words.dart';
import '../../feedback.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import '../../scope.dart';
import '../item_detail_screen.dart';
import 'add_someone_screen.dart';
import 'invite_accept_screen.dart';
import 'people_kit.dart';
import 'shared_words.dart';
import 'together_section.dart';

/// The People tab (UX 3.9, People.dc.html): invites waiting for an answer,
/// what one of them does for both, what each does, and what others did
/// lately. With nothing shared yet, [PeopleEmpty].
class PeopleTab extends StatefulWidget {
  const PeopleTab({super.key});

  @override
  State<PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<PeopleTab> {
  @override
  void initState() {
    super.initState();
    // Looking at the tab clears its dot; invites are read again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final social = SocialScope.read(context);
      social.markSeen();
      social.loadWaiting();
    });
  }

  @override
  Widget build(BuildContext context) {
    final social = SocialScope.of(context);
    final c = TendScope.of(context);
    final together = social.togetherItems;
    final shared = social.sharedItems;
    final lately = social.lately;
    if (together.isEmpty &&
        shared.isEmpty &&
        lately.isEmpty &&
        social.waiting.isEmpty) {
      return const PeopleEmpty();
    }
    final head = peopleHead(
      together: together,
      shared: [
        for (final v in shared)
          (
            view: c.reads.viewFor(v.item),
            turns: c.reads.turnsOf(c.reads.viewFor(v.item)),
          ),
      ],
      me: social.me,
      social: social.data,
    );
    return ListView(
      primary: true,
      padding: const EdgeInsets.only(top: Space.x24, bottom: Space.pageEnd),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.margin),
          child: ScreenHeader(title: head.title, subtitle: head.line),
        ),
        for (final w in social.waiting)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x16,
              Space.margin,
              0,
            ),
            child: _WaitingCard(invite: w),
          ),
        if (shared.isNotEmpty) ...[
          const SectionHeading('One of you does it'),
          for (final (i, v) in shared.indexed)
            _SharedRow(
              key: ValueKey('shared-${v.item.id}'),
              shared: v,
              first: i == 0,
            ),
        ],
        if (together.isNotEmpty) ...[
          const SectionHeading('You each do it'),
          for (final (i, v) in together.indexed)
            _TogetherBlock(view: v, first: i == 0),
        ],
        if (lately.isNotEmpty) ...[
          const SectionHeading('Lately'),
          ColoredBox(
            color: context.colors.card,
            child: Column(
              children: [
                for (final (i, l) in lately.indexed)
                  _LatelyRow(
                    line: l,
                    me: social.me,
                    today: c.today,
                    last: i == lately.length - 1,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Space.x24),
        NavRow(
          key: const ValueKey('invite-someone'),
          icon: UiIcon.people,
          title: 'Share something else',
          first: true,
          onTap: () => _pickItemToShare(context),
        ),
        const _CodeRow(),
      ],
    );
  }
}

/// What the People tab says first: whose turn it is when it is the person's,
/// or else the pair that has kept going the longest.
({String title, String? line}) peopleHead({
  required List<TogetherView> together,
  required List<({ItemView view, Turns? turns})> shared,
  required String me,
  required SocialData social,
}) {
  for (final (:view, :turns) in shared) {
    if (turns == null || turns.now != me || !view.isDue) continue;
    if (!view.isOverdue && hasDaysToSpare(view)) continue;
    final last = whoDidIt(view).firstOrNull;
    return (
      title: 'Your turn: ${view.item.name}',
      line: last == null
          ? null
          : '${doerName(last.userId, me: me, social: social)} did it '
                '${onDayPast(last.on, view.today)}.',
    );
  }
  final best = [
    for (final v in together)
      if (v.streak > 1) v,
  ]..sort((a, b) => b.streak.compareTo(a.streak));
  if (best.firstOrNull case final v?) {
    return (
      title: 'You and ${v.partnerName ?? 'them'}, ${v.streak} weeks going',
      line: '${v.item.name}, every week you both make it.',
    );
  }
  return (title: 'People', line: 'Only what you share is seen by anyone.');
}

/// People with nothing shared yet (PeopleEmpty.dc.html): what sharing is for,
/// and the two ways to do it.
class PeopleEmpty extends StatelessWidget {
  const PeopleEmpty({super.key, this.canShare = true});

  /// Off in a build with nobody to share with.
  final bool canShare;

  @override
  Widget build(BuildContext context) => ListView(
    primary: true,
    padding: const EdgeInsets.only(top: Space.x24, bottom: Space.pageEnd),
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          0,
          Space.margin,
          Space.x20,
        ),
        child: ScreenHeader(
          title: 'Some things are easier with someone',
          subtitle: canShare
              ? 'Nothing you have is shared. Only what you choose ever will '
                    'be.'
              : 'Sharing isn’t available in this version of Tend.',
        ),
      ),
      if (canShare) ...[
        NavRow(
          key: const ValueKey('share-job'),
          icon: UiIcon.tick,
          title: 'Share a job',
          subtitle: 'One of you does it, and it’s done for both',
          first: true,
          onTap: () => _pickItemToShare(context, kind: InviteKind.shared),
        ),
        NavRow(
          key: const ValueKey('share-habit'),
          icon: UiIcon.people,
          title: 'Keep a habit together',
          subtitle: 'You each do it, and see how the other is going',
          onTap: () => _pickItemToShare(context, kind: InviteKind.together),
        ),
        const _CodeRow(),
      ],
    ],
  );
}

class _CodeRow extends StatelessWidget {
  const _CodeRow();

  @override
  Widget build(BuildContext context) => NavRow(
    key: const ValueKey('have-invite'),
    icon: UiIcon.ticket,
    title: 'I have an invite code',
    onTap: () => _enterCode(context),
  );
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.invite});
  final WaitingInvite invite;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final p = invite.preview;
    final who = p.inviterName ?? 'Someone';
    return TendCard(
      key: ValueKey('waiting-${invite.token}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PersonAvatar(id: who, name: who, size: 44),
              const SizedBox(width: Space.x12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$who wants to share', style: t.headline),
                    const SizedBox(height: Space.x2),
                    Text(
                      '“${p.itemName ?? ''}” · '
                      '${p.kind == InviteKind.shared ? 'one of us does it' : 'we each do it'}',
                      style: t.subhead,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x12),
          Row(
            children: [
              Expanded(
                child: TendButton(
                  key: ValueKey('not-now-${invite.token}'),
                  label: 'Not now',
                  tone: TendButtonTone.secondary,
                  onPressed: () async {
                    await SocialScope.read(context).notNow(invite.token);
                    if (context.mounted) {
                      showMessage(context, 'Okay. $who will not be told.');
                    }
                  },
                ),
              ),
              const SizedBox(width: Space.x8),
              Expanded(
                child: TendButton(
                  key: ValueKey('look-${invite.token}'),
                  label: 'Look',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => InviteAcceptScreen(
                        token: invite.token,
                        preview: invite.preview,
                      ),
                      fullscreenDialog: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What each of two people does (People.dc.html): the weeks they both kept,
/// then the month as a bar each, and Cheer.
class _TogetherBlock extends StatelessWidget {
  const _TogetherBlock({required this.view, required this.first});
  final TogetherView view;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final v = view;
    final partner = v.partnerName ?? 'them';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ItemRow(
          key: ValueKey('together-${v.item.id}'),
          name: v.streak > 1
              ? '${v.item.name}, ${v.streak} weeks going'
              : v.item.name,
          iconKey: v.item.icon,
          colourKey: v.item.colour,
          line: v.waiting
              ? 'Waiting for them to join'
              : v.streak > 1
              ? 'You and $partner, every week you both make it'
              : 'You and $partner',
          first: first,
          onOpen: () => openItem(context, v.item.id),
        ),
        if (!v.waiting) ...[
          ColoredBox(
            color: context.colors.card,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x4,
                Space.margin,
                Space.x16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MonthLine(view: v),
                  const SizedBox(height: Space.x8),
                  PairBars(view: v),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x8,
              Space.margin,
              Space.x8,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: CheerButton(view: v, wide: true),
            ),
          ),
        ],
      ],
    );
  }
}

/// "December so far", and "9 of 24, on pace" beside it.
class _MonthLine extends StatelessWidget {
  const _MonthLine({required this.view});
  final TogetherView view;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: Space.x12,
      children: [
        Text('${monthName(view.month.month)} so far', style: t.subhead),
        Text(togetherLine(view), style: t.subhead),
      ],
    );
  }
}

/// "9 of 24, on pace", or "9 between you" without a goal.
String togetherLine(TogetherView v) {
  final goal = v.goal;
  if (goal == null) return '${v.total} between you';
  final pace = switch (v.pace) {
    _ when v.total >= goal.perMonth => 'you made it',
    PairPace.ahead => 'ahead',
    PairPace.behind => '${v.daysLeft} ${v.daysLeft == 1 ? 'day' : 'days'} left',
    _ => 'on pace',
  };
  return '${v.total} of ${goal.perMonth}, $pace';
}

/// The month as a bar for each of them, with their number: a race that
/// starts level every month.
class PairBars extends StatelessWidget {
  const PairBars({super.key, required this.view});
  final TogetherView view;

  @override
  Widget build(BuildContext context) {
    final v = view;
    final c = context.colors;
    final whole = [
      1.0,
      (v.goal?.perMonth ?? 0) / 2,
      v.mine.toDouble(),
      v.theirs.toDouble(),
    ].reduce(math.max);
    return Column(
      children: [
        _PairBar(name: 'You', count: v.mine, whole: whole, color: c.accent),
        const SizedBox(height: Space.x8),
        _PairBar(
          name: v.partnerName ?? 'Them',
          count: v.theirs,
          whole: whole,
          color: c.circle,
        ),
      ],
    );
  }
}

class _PairBar extends StatelessWidget {
  const _PairBar({
    required this.name,
    required this.count,
    required this.whole,
    required this.color,
  });
  final String name;
  final int count;
  final double whole;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Semantics(
      container: true,
      label: '$name: $count',
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context)
                .scale(Dim.rowText - Space.margin),
            child: Text(
              name,
              style: t.chip,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: ProgressBar(
              value: count / whole,
              color: color,
              height: Dim.headerBar,
            ),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: Space.x32),
            alignment: Alignment.centerRight,
            child: Text('$count', style: t.headline),
          ),
        ],
      ),
    );
  }
}

/// Something one of them does for both: who it is with and how it stands.
/// While it is due, the circle finishes it, as on Today.
class _SharedRow extends StatelessWidget {
  const _SharedRow({super.key, required this.shared, required this.first});
  final SharedView shared;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final v = shared;
    final social = SocialScope.of(context);
    final reads = TendScope.of(context).reads;
    final view = reads.viewFor(v.item);
    final paused = reads.isPaused(v.item);
    final turns = reads.turnsOf(view);
    final state = sharedState(
      view,
      me: social.me,
      social: social.data,
      paused: paused,
      turns: turns,
    );
    final due = view.isDue && !paused && !v.waiting;
    return ItemRow(
      name: v.item.name,
      iconKey: v.item.icon,
      colourKey: v.item.colour,
      line: [
        if (v.waiting)
          'Waiting for them to join'
        else if (turns != null)
          'With ${sharedWith(v)}' // whose turn says the rest
        else
          sharedTileLine(v),
        ?state,
      ].join(' · '),
      first: first,
      circle: !due
          ? null
          : countsEachTap(view)
          ? CircleKind.count
          : CircleKind.open,
      circleLabel: countsEachTap(view)
          ? 'Add one to ${v.item.name}'
          : 'Mark done: ${v.item.name}',
      onCircle: due ? () => doneWithUndo(context, view) : null,
      onOpen: () => openItem(context, v.item.id),
    );
  }
}

class _LatelyRow extends StatelessWidget {
  const _LatelyRow({
    required this.line,
    required this.me,
    required this.today,
    required this.last,
  });
  final LatelyLine line;
  final String me;
  final LocalDate today;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return CardRow(
      last: last,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.margin,
        vertical: Space.x8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(latelyText(line, me), style: t.rowName),
          Text(capitalise(onDayPast(line.on, today)), style: t.subhead),
        ],
      ),
    );
  }
}

/// Invite: to which item? Then + Add someone for it.
Future<void> _pickItemToShare(BuildContext context, {InviteKind? kind}) async {
  final c = TendScope.read(context);
  final social = SocialScope.read(context);
  final items = [
    for (final i in c.items)
      if (!isArchived(i.events) &&
          // A limit or something to stop is just the person's own for now.
          !isAvoided(i) &&
          social.together(i) == null &&
          // One already shared with someone has nobody left to add (v1).
          (social.shared(i)?.waiting ?? true))
        i,
  ];
  if (items.isEmpty) {
    showMessage(context, 'Add something first, then invite someone to it.');
    return;
  }
  final picked = await showTendSheet<Item>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: switch (kind) {
            InviteKind.shared => 'Which job?',
            InviteKind.together => 'Which habit?',
            null => 'Share which one?',
          },
        ),
        for (final (n, i) in items.indexed)
          SheetRow(
            key: ValueKey('share-${i.id}'),
            label: i.name,
            last: n == items.length - 1,
            onTap: () => Navigator.of(sheet).pop(i),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AddSomeoneScreen(item: picked, kind: kind),
    ),
  );
}

/// Have an invite code? A sheet to paste it, then the invite.
Future<void> _enterCode(BuildContext context) async {
  final text = await showTendSheet<String>(
    context,
    builder: (_) => const _CodeSheet(),
  );
  if (text == null || text.trim().isEmpty || !context.mounted) return;
  await openInvite(context, text);
}

/// Owns its field, so the field lives until the sheet has closed.
class _CodeSheet extends StatefulWidget {
  const _CodeSheet();

  @override
  State<_CodeSheet> createState() => _CodeSheetState();
}

class _CodeSheetState extends State<_CodeSheet> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetHeader(title: 'Enter the invite code'),
      TendField(
        key: const ValueKey('invite-code-field'),
        controller: _field,
        hint: 'Paste the code or link',
        label: 'Invite code',
        autofocus: true,
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      const SizedBox(height: Space.x16),
      TendButton(
        key: const ValueKey('open-invite'),
        label: 'Look at the invite',
        onPressed: () => Navigator.of(context).pop(_field.text),
      ),
    ],
  );
}
