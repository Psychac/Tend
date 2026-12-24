import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../../social/app_social.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import '../../scope.dart';
import 'add_someone_screen.dart';
import 'people_kit.dart';
import 'people_tab.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// The "Together with Sam" chip above a Together item's name.
class TogetherChip extends StatelessWidget {
  const TogetherChip({super.key, required this.view});
  final TogetherView view;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final v = view;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const ValueKey('together-chip'),
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (v.waiting)
              LineIcon.ui(UiIcon.people, size: 20, color: colors.inkSecondary)
            else
              PersonAvatar(id: v.partnerId, name: v.partnerName, size: 22),
            const SizedBox(width: Space.x8),
            Text(
              v.waiting
                  ? 'Waiting for them to join'
                  : 'Together with ${v.partnerName ?? 'them'}',
              style: t.label.copyWith(color: colors.ink),
            ),
          ],
        ),
      ),
    );
  }
}

/// "You: 3 times a week · Sam: 2 times a week".
String togetherSchedules(TogetherView v) {
  final mine = versionSentence(currentVersion(v.item, v.today));
  final partner = v.partnerItem;
  if (v.waiting || partner == null) return mine;
  final theirs = versionSentence(currentVersion(partner, v.today));
  return 'You: ${_lower(mine)} · ${v.partnerName ?? 'Them'}: ${_lower(theirs)}';
}

String _lower(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// A Together tile's line on Today: "14 of 24 with Sam", or "3 with Sam"
/// without a goal.
String togetherTileLine(TogetherView v) {
  final who = v.partnerName ?? 'them';
  return v.goal == null
      ? '${v.total} with $who'
      : '${v.total} of ${v.goal!.perMonth} with $who';
}

/// The pace line under the counts, or null without a goal.
String? paceLine(TogetherView v) {
  final goal = v.goal;
  if (goal == null || v.waiting) return null;
  if (v.total >= goal.perMonth) return 'You made it: ${v.total} together.';
  return switch (v.pace) {
    PairPace.ahead =>
      'Ahead of pace. On track for ${goal.perMonth} by the '
          '${_ordinal(v.daysInMonth)}.',
    PairPace.behind =>
      'A little behind. ${goal.perMonth - v.total} to go in '
          '${v.daysLeft} ${v.daysLeft == 1 ? 'day' : 'days'}.',
    _ => 'Right on pace.',
  };
}

String _ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// The Together part of the item page (UX 3.4, TogetherItem.dc.html): the
/// month card, this week side by side, and what the other person sees.
class TogetherSection extends StatelessWidget {
  const TogetherSection({super.key, required this.view, required this.me});
  final TogetherView view;
  final String me;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final v = view;
    final partner = v.partnerName ?? 'Your partner';
    if (v.waiting) {
      return TendCard(
        key: const ValueKey('together-waiting'),
        child: Text(
          'The invite is out. Once they join, you’ll each keep your own '
          'schedule and see the total here.',
          style: t.subhead,
        ),
      );
    }
    final pace = paceLine(v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TendCard(
          key: const ValueKey('together-month'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_months[v.month.month - 1]}, together',
                      style: t.label,
                    ),
                  ),
                  Text(
                    '${v.daysLeft} ${v.daysLeft == 1 ? 'day' : 'days'} left',
                    style: t.label,
                  ),
                ],
              ),
              const SizedBox(height: Space.x8),
              Text(
                v.goal == null
                    ? '${v.total} ${v.total == 1 ? 'session' : 'sessions'}'
                    : '${v.total} of ${v.goal!.perMonth} sessions',
                key: const ValueKey('together-total'),
                style: t.title2,
              ),
              const SizedBox(height: Space.x12),
              PairBar(view: v),
              const SizedBox(height: Space.x12),
              Row(
                children: [
                  _Count(
                    avatar: PersonAvatar(id: me, me: true, size: 26),
                    count: v.mine,
                    who: 'you',
                  ),
                  const SizedBox(width: Space.x20),
                  _Count(
                    avatar: PersonAvatar(
                      id: v.partnerId,
                      name: v.partnerName,
                      size: 26,
                    ),
                    count: v.theirs,
                    who: partner,
                  ),
                ],
              ),
              if (pace != null) ...[
                const SizedBox(height: Space.x12),
                Text(
                  pace,
                  key: const ValueKey('together-pace'),
                  style: t.subhead,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        TendCard(
          key: const ValueKey('together-week'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('This week', style: t.headline),
              const SizedBox(height: Space.x12),
              _WeekRow(
                avatar: PersonAvatar(id: me, me: true, size: 26),
                days: v.myDays,
                colour: personColour(me, me: true),
                today: v.today,
                label: 'You',
              ),
              const SizedBox(height: Space.x8),
              _WeekRow(
                avatar: PersonAvatar(
                  id: v.partnerId,
                  name: v.partnerName,
                  size: 26,
                ),
                days: v.theirDays,
                colour: personColour(v.partnerId),
                today: v.today,
                label: partner,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.x4),
          child: Text(
            '$partner sees your count and the total, never your notes. '
            'Either of you can leave quietly; each keeps their own history.',
            key: const ValueKey('together-privacy'),
            style: t.subhead,
          ),
        ),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.avatar, required this.count, required this.who});
  final Widget avatar;
  final int count;
  final String who;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        avatar,
        const SizedBox(width: Space.x8),
        Text('$count', style: t.headline),
        const SizedBox(width: 4),
        Text(who, style: t.subhead),
      ],
    );
  }
}

class _WeekRow extends StatelessWidget {
  const _WeekRow({
    required this.avatar,
    required this.days,
    required this.colour,
    required this.today,
    required this.label,
  });
  final Widget avatar;
  final Set<LocalDate> days;
  final Color colour;
  final LocalDate today;
  final String label;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _names = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', //
    'Saturday', 'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final monday = today.mondayOfWeek;
    final week = [for (var i = 0; i < 7; i++) monday.addDays(i)];
    final done = [
      for (final (i, d) in week.indexed)
        if (days.contains(d)) _names[i],
    ];
    return Semantics(
      label:
          '$label this week: '
          '${done.isEmpty ? 'not yet' : done.join(', ')}',
      child: ExcludeSemantics(
        child: Row(
          children: [
            avatar,
            const SizedBox(width: Space.x12),
            for (final (i, d) in week.indexed) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: days.contains(d)
                        ? colour
                        : d == today
                        ? colors.card
                        : colors.track,
                    border: d == today && !days.contains(d)
                        ? Border.all(color: colors.hairline)
                        : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _letters[i],
                    style: t.label.copyWith(
                      color: days.contains(d)
                          ? const Color(0xFFFFFFFF)
                          : colors.inkSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "+ Add someone" on an item's page, for an item done alone (UX 3.9).
class AddSomeoneEntry extends StatelessWidget {
  const AddSomeoneEntry({super.key, required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return Pressable(
      key: const ValueKey('add-someone'),
      semanticLabel: 'Add someone to do this with',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => AddSomeoneScreen(item: item)),
      ),
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.x16,
            vertical: Space.x12,
          ),
          decoration: BoxDecoration(
            borderRadius: Corner.radius(Corner.lg),
            border: Border.all(color: colors.dashed, width: 1.5),
          ),
          child: Row(
            children: [
              LineIcon.ui(UiIcon.people, color: colors.inkSecondary),
              const SizedBox(width: Space.x12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Add someone', style: t.callout),
                    Text(
                      'Do it together and see each other’s progress',
                      style: t.subhead,
                    ),
                  ],
                ),
              ),
              LineIcon.ui(UiIcon.add, size: 20, color: colors.inkSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Leave the pair: asks first, then leaves quietly.
Future<void> leaveTogether(BuildContext context, TogetherView view) async {
  final social = SocialScope.read(context);
  final partner = view.partnerName ?? 'them';
  final sure = await showTendSheet<bool>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: view.waiting
              ? 'Stop waiting for them?'
              : 'Stop doing this with $partner?',
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x16),
          child: Text(
            view.waiting
                ? 'The invite will no longer work. The item stays yours.'
                : 'It becomes yours alone again, with all your history. '
                      '$partner keeps theirs. Nobody is told.',
            style: context.type.subhead,
          ),
        ),
        TendButton(
          key: const ValueKey('leave-confirm'),
          label: 'Leave',
          tone: TendButtonTone.ink,
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return;
  try {
    await social.leave(view);
    if (context.mounted) showMessage(context, 'Done. It’s yours alone now.');
  } catch (e) {
    if (context.mounted) showMessage(context, socialMessage(e));
  }
}

/// The Cheer button beside Done on a Together item (TogetherItem.dc.html,
/// SO11): a thumb up in the partner's colour, filled once the person has
/// cheered them today. One cheer a day: it is a nudge, not a counter.
class CheerButton extends StatelessWidget {
  const CheerButton({super.key, required this.view});
  final TogetherView view;

  @override
  Widget build(BuildContext context) {
    final social = SocialScope.of(context);
    final colors = context.colors;
    final hue = personColour(view.partnerId);
    final partner = view.partnerName ?? 'them';
    final c = TendScope.of(context);
    final cheered = social.data.cheers.any(
      (x) =>
          x.pairingId == view.pairing.id &&
          x.fromUserId == social.me &&
          c.dayOf(x.sentAt) == c.today,
    );
    return Pressable(
      key: const ValueKey('cheer'),
      haptic: true,
      pressedScale: 0.9,
      minSize: Dim.button,
      semanticLabel: cheered
          ? 'You cheered $partner on today'
          : 'Cheer $partner on',
      onTap: cheered
          ? null
          : () async {
              try {
                await social.cheer(view);
                if (context.mounted) {
                  showMessage(context, 'Cheer sent to $partner');
                }
              } on Object catch (e) {
                if (context.mounted) showMessage(context, socialMessage(e));
              }
            },
      child: AnimatedContainer(
        duration: reduceMotion(context) ? Duration.zero : Fade.fill,
        width: Dim.button,
        height: Dim.button,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cheered ? hue : colors.card,
          borderRadius: Corner.radius(Corner.md),
        ),
        child: LineIcon.ui(
          UiIcon.cheer,
          size: 26,
          strokeWidth: 2.2,
          color: cheered ? colors.onAccent : hue,
        ),
      ),
    );
  }
}
