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

/// The People tab (UX 3.9, PeopleTab.dc.html): invites waiting for an
/// answer, the items done together, the shared ones ("one of us does it")
/// with how each stands, what others did lately, and the person's people
/// with Invite.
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
    final t = context.type;
    final together = social.togetherItems;
    final shared = social.sharedItems;
    final lately = social.lately;
    final people = social.people;

    return ListView(
      primary: true,
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x24,
        Space.margin,
        Space.pageEnd,
      ),
      children: [
        const ScreenHeader(title: 'People'),
        for (final w in social.waiting) ...[
          const SizedBox(height: Space.x20),
          _WaitingCard(invite: w),
        ],
        if (together.isNotEmpty) ...[
          const SizedBox(height: Space.x20),
          const GroupHeader(name: 'Doing it together', note: 'we each do it'),
          const SizedBox(height: Space.x12),
          for (final v in together) ...[
            _TogetherCard(view: v, me: social.me),
            const SizedBox(height: Space.x12),
          ],
        ],
        if (shared.isNotEmpty) ...[
          const SizedBox(height: Space.x20),
          const GroupHeader(name: 'Shared', note: 'one of us does it'),
          const SizedBox(height: Space.x12),
          _SharedCard(items: shared),
        ],
        if (lately.isNotEmpty) ...[
          const SizedBox(height: Space.x20),
          const GroupHeader(name: 'Lately'),
          const SizedBox(height: Space.x12),
          _LatelyCard(lines: lately, today: c.today, now: c.now, me: social.me),
        ],
        const SizedBox(height: Space.x20),
        const GroupHeader(name: 'Your people'),
        const SizedBox(height: Space.x12),
        Wrap(
          spacing: Space.x12,
          runSpacing: Space.x12,
          children: [
            for (final p in people)
              _Face(
                avatar: PersonAvatar(id: p.id, name: p.displayName, size: 52),
                label: p.displayName,
              ),
            _Face(
              key: const ValueKey('invite-someone'),
              avatar: const _DashedFace(),
              label: 'Invite',
              onTap: () => _pickItemToShare(context),
            ),
          ],
        ),
        if (together.isEmpty && shared.isEmpty && social.waiting.isEmpty) ...[
          const SizedBox(height: Space.x24),
          Text(
            'Do something with a friend: you each do it and see each other’s '
            'progress, or one of you does it for both. Start from any item’s '
            'page with + Add someone, or tap Invite.',
            style: t.subhead,
          ),
        ],
        const SizedBox(height: Space.x24),
        TendButton(
          key: const ValueKey('have-invite'),
          label: 'Have an invite code?',
          tone: TendButtonTone.secondary,
          onPressed: () => _enterCode(context),
        ),
      ],
    );
  }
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
                  tone: TendButtonTone.ink,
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

/// "Gym with Sam · 14 of 24 between you · December", both faces and the
/// two-colour bar.
class _TogetherCard extends StatelessWidget {
  const _TogetherCard({required this.view, required this.me});
  final TogetherView view;
  final String me;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final v = view;
    final partner = v.partnerName ?? 'them';
    return Pressable(
      key: ValueKey('together-${v.item.id}'),
      pressedScale: 0.98,
      semanticLabel: '${v.item.name} with $partner. ${togetherLine(v)}',
      onTap: () => openItem(context, v.item.id),
      child: TendCard(
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconSquare(iconKey: v.item.icon, colourKey: v.item.colour),
                  const SizedBox(width: Space.x12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          v.waiting
                              ? v.item.name
                              : '${v.item.name} with $partner',
                          style: t.callout,
                        ),
                        const SizedBox(height: Space.x2),
                        Text(togetherLine(v), style: t.subhead),
                      ],
                    ),
                  ),
                  PersonAvatar(id: me, me: true, size: 28, ring: colors.card),
                  if (!v.waiting)
                    Transform.translate(
                      offset: const Offset(-8, 0),
                      child: PersonAvatar(
                        id: v.partnerId,
                        name: v.partnerName,
                        size: 28,
                        ring: colors.card,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Space.x12),
              PairBar(view: v, height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// "14 of 24 between you · December", or the counts without a goal, or
/// "Waiting for them to join".
String togetherLine(TogetherView v) {
  if (v.waiting) return 'Waiting for them to join';
  final month = monthName(v.month.month);
  return v.goal == null
      ? '${v.total} between you · $month'
      : '${v.total} of ${v.goal!.perMonth} between you · $month';
}

/// The pair's bar: the person's share in their colour, then the partner's,
/// against the goal (or the total, without one).
class PairBar extends StatelessWidget {
  const PairBar({super.key, required this.view, this.height = 12});
  final TogetherView view;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final whole = view.goal?.perMonth ?? (view.total == 0 ? 1 : view.total);
    double share(int n) => (n / whole).clamp(0, 1).toDouble();
    final mine = share(view.mine);
    final theirs = share(view.theirs).clamp(0, 1 - mine).toDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: ColoredBox(
          color: colors.track,
          child: Row(
            children: [
              if (mine > 0)
                Expanded(
                  flex: (mine * 1000).round(),
                  child: ColoredBox(
                    color: personLook(context, null, me: true).fill,
                  ),
                ),
              if (theirs > 0)
                Expanded(
                  flex: (theirs * 1000).round(),
                  child: ColoredBox(
                    color: personLook(context, view.partnerId).fill,
                  ),
                ),
              if (mine + theirs < 1)
                Expanded(
                  flex: ((1 - mine - theirs) * 1000).round(),
                  child: const SizedBox(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Shared items, a row each: "Vitamins · With Sam · anyone", and how it
/// stands ("Done by Sam").
class _SharedCard extends StatelessWidget {
  const _SharedCard({required this.items});
  final List<SharedView> items;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final social = SocialScope.of(context);
    final reads = TendScope.of(context).reads;
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: Corner.radius(Corner.lg),
      ),
      child: Column(
        children: [
          for (final (i, v) in items.indexed)
            () {
              final view = reads.viewFor(v.item);
              final state = sharedState(
                view,
                me: social.me,
                social: social.data,
                paused: reads.isPaused(v.item),
                turns: reads.turnsOf(view),
              );
              final people = v.waiting
                  ? 'Waiting for them to join'
                  : sharedTileLine(v);
              return CardRow(
                key: ValueKey('shared-${v.item.id}'),
                last: i == items.length - 1,
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.x16,
                  vertical: Space.x12,
                ),
                semanticLabel: [v.item.name, people, ?state].join('. '),
                onTap: () => openItem(context, v.item.id),
                child: Row(
                  children: [
                    IconSquare(iconKey: v.item.icon, colourKey: v.item.colour),
                    const SizedBox(width: Space.x12),
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(v.item.name, style: t.callout),
                          const SizedBox(height: Space.x2),
                          Text(people, style: t.subhead),
                        ],
                      ),
                    ),
                    if (state != null) ...[
                      const SizedBox(width: Space.x8),
                      Expanded(
                        flex: 2,
                        child: Text(
                          state,
                          textAlign: TextAlign.end,
                          style: t.label.copyWith(
                            color: view.isDue
                                ? view.isOverdue
                                      ? colors.waiting
                                      : colors.ink
                                : state.startsWith('Done')
                                ? colors.success
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }
}

class _LatelyCard extends StatelessWidget {
  const _LatelyCard({
    required this.lines,
    required this.today,
    required this.now,
    required this.me,
  });
  final List<LatelyLine> lines;
  final String me;
  final LocalDate today;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: Corner.radius(Corner.lg),
      ),
      child: Column(
        children: [
          for (final (i, l) in lines.indexed)
            CardRow(
              last: i == lines.length - 1,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x16,
                vertical: Space.x12,
              ),
              child: Row(
                children: [
                  PersonAvatar(
                    id: l.personId,
                    name: l.personName,
                    me: l.personId == me,
                  ),
                  const SizedBox(width: Space.x12),
                  Expanded(
                    child: Text(
                      latelyText(l, me),
                      style: t.intro.copyWith(color: context.colors.ink),
                    ),
                  ),
                  Text(latelyWhen(l, today, now), style: t.label),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// When, short: "2h" today, "Yest", a weekday this week, else "3 Dec".
String latelyWhen(LatelyLine l, LocalDate today, DateTime now) {
  final days = l.on.daysUntil(today);
  if (days <= 0) {
    final h = now.difference(l.recordedAt).inHours;
    return h < 1 ? 'Now' : '${h}h';
  }
  if (days == 1) return 'Yest';
  if (days < 7) return weekdayShort(l.on.isoWeekday);
  return '${l.on.day} ${monthShort(l.on.month)}';
}

class _Face extends StatelessWidget {
  const _Face({
    super.key,
    required this.avatar,
    required this.label,
    this.onTap,
  });
  final Widget avatar;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = SizedBox(
      width: 64,
      child: Column(
        children: [
          avatar,
          const SizedBox(height: Space.x8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.type.label.copyWith(color: context.colors.ink),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    return Pressable(onTap: onTap, semanticLabel: label, child: body);
  }
}

class _DashedFace extends StatelessWidget {
  const _DashedFace();

  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 52,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: context.colors.dashed, width: 2),
    ),
    child: LineIcon.ui(
      UiIcon.add,
      size: 22,
      strokeWidth: 2.4,
      color: context.colors.inkSecondary,
    ),
  );
}

/// Invite: to which item? Then + Add someone for it.
Future<void> _pickItemToShare(BuildContext context) async {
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
        const SheetHeader(title: 'Invite someone to which one?'),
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
    MaterialPageRoute<void>(builder: (_) => AddSomeoneScreen(item: picked)),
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
        tone: TendButtonTone.ink,
        onPressed: () => Navigator.of(context).pop(_field.text),
      ),
    ],
  );
}
