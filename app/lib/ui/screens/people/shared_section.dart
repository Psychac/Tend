import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../../social/app_social.dart';
import '../../../words/words.dart';
import '../../close_route.dart';
import '../../feedback.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import '../../scope.dart';
import 'people_kit.dart';
import 'shared_words.dart';

/// The Shared parts of the item page (UX 3.9, SharedItem.dc.html): who it is
/// shared with, whose turn it is, who did it, and leaving or deleting it.

/// The "Shared with Sam · take turns" chip above a Shared item's name.
class SharedChip extends StatelessWidget {
  const SharedChip({super.key, required this.shared});
  final SharedView shared;

  @override
  Widget build(BuildContext context) => PeopleChip(
    key: const ValueKey('shared-chip'),
    text: shared.waiting
        ? 'Waiting for them to join'
        : 'Shared with ${sharedWith(shared)} · ${whoDoesIt(shared.item)}',
    waiting: shared.waiting,
    id: shared.others.firstOrNull?.id,
    name: shared.others.firstOrNull?.displayName,
  );
}

/// Whose turn it is (SO3): everyone on it, the one whose turn it is outlined,
/// and a way to give the turn to someone else.
class TurnsCard extends StatelessWidget {
  const TurnsCard({super.key, required this.view, required this.turns});
  final ItemView view;
  final Turns turns;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final social = SocialScope.of(context);
    final me = social.me;
    final people = turns.people;
    final others = [
      for (final id in people)
        if (id != turns.now) id,
    ];
    final last = whoDidIt(view).firstOrNull?.userId;
    final two = people.length == 2;

    String name(String id) => doerName(id, me: me, social: social.data);
    String state(String id) {
      if (id == turns.now) {
        final whose = id == me ? 'Your turn' : 'Their turn';
        return view.isDue ? whose : '$whose next';
      }
      if (id == last) return 'Did it last';
      return id == turns.after(turns.now) ? 'Next' : 'After that';
    }

    return TendCard(
      key: const ValueKey('turns-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              // Side by side while two names fit; one under the other with
              // more people or large text.
              final large = MediaQuery.textScalerOf(context).scale(10) > 13;
              final width = two && !large
                  ? (box.maxWidth - Space.x12) / 2
                  : box.maxWidth;
              return Wrap(
                spacing: Space.x12,
                runSpacing: Space.x8,
                children: [
                  for (final id in people)
                    SizedBox(
                      width: width,
                      child: _TurnTile(
                        key: ValueKey('turn-$id'),
                        id: id,
                        me: id == me,
                        name: name(id),
                        state: state(id),
                        on: id == turns.now,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: Space.x12),
          Text(
            two
                ? 'Only the one whose turn it is gets the reminder. If the '
                      'other does it instead, that counts, and the turn stays '
                      'where it is.'
                : 'Only the one whose turn it is gets the reminder. Anyone '
                      'can still do it, and the next turn goes to whoever '
                      'comes after them.',
            style: t.subhead,
          ),
          Wrap(
            spacing: Space.x16,
            children: [
              for (final id in others)
                Pressable(
                  key: ValueKey('give-turn-$id'),
                  onTap: () => _give(context, id),
                  dim: 0.4,
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      id == me
                          ? 'Make it your turn'
                          : 'Make it '
                                '${turnWord(id, me: me, social: social.data)}',
                      style: t.callout.copyWith(
                        color: context.colors.accentText,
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

  Future<void> _give(BuildContext context, String id) async {
    final social = SocialScope.read(context);
    final undo = await TendScope.read(context).setTurns(view.item, first: id);
    if (!context.mounted) return;
    if (undo == null) {
      showMessage(context, 'Couldn’t change that.');
      return;
    }
    final whose = id == social.me
        ? 'your turn'
        : turnWord(id, me: social.me, social: social.data);
    showUndo(context, 'It’s $whose now', undo);
  }
}

/// One person on a [TurnsCard].
class _TurnTile extends StatelessWidget {
  const _TurnTile({
    super.key,
    required this.id,
    required this.me,
    required this.name,
    required this.state,
    required this.on,
  });

  final String id;
  final bool me;
  final String name;
  final String state;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return MergeSemantics(
      child: AnimatedContainer(
        duration: reduceMotion(context) ? Duration.zero : Fade.state,
        padding: const EdgeInsets.all(Space.x12),
        decoration: BoxDecoration(
          color: on ? colors.accentTint : colors.field,
          borderRadius: Corner.radius(Corner.md),
          border: Border.all(
            color: on ? colors.accent : colors.field,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            PersonAvatar(id: id, name: name, me: me, size: 36),
            const SizedBox(width: Space.x8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.callout,
                  ),
                  Text(
                    state,
                    style: t.label.copyWith(
                      color: on ? colors.accentText : colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Anyone, or Take turns (UX 3.9): in Add someone, and on the item later.
class WhoDoesItOptions extends StatelessWidget {
  const WhoDoesItOptions({
    super.key,
    required this.turns,
    required this.onPick,
    this.canTakeTurns = true,
    this.inviting = false,
  });

  final bool turns;
  final ValueChanged<bool> onPick;

  /// Not for a one-off: there is no next time to pass it on to.
  final bool canTakeTurns;

  /// Nobody has joined yet, so who goes first is said too.
  final bool inviting;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RadioCard(
        key: const ValueKey('who-anyone'),
        label: 'Anyone (usual)',
        subtitle:
            'Whoever gets to it. Reminders go to both of you, and '
            'clear for both when one marks it done.',
        selected: !turns,
        onTap: () => onPick(false),
      ),
      if (canTakeTurns) ...[
        const SizedBox(height: Space.x8),
        RadioCard(
          key: const ValueKey('who-turns'),
          label: 'Take turns',
          subtitle:
              'It goes back and forth. Only the one whose turn it is gets '
              'reminded.${inviting ? ' You go first.' : ''}',
          selected: turns,
          onTap: () => onPick(true),
        ),
      ],
    ],
  );
}

/// "Who does it?" on an item already shared: changes at once for everyone on
/// it, with Undo.
Future<void> changeWhoDoesIt(BuildContext context, SharedView shared) async {
  final c = TendScope.read(context);
  final social = SocialScope.read(context);
  final item = shared.item;
  final had = takesTurns(item);
  final turns = await showTendSheet<bool>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(title: 'Who does it?'),
        const SizedBox(height: Space.x8),
        WhoDoesItOptions(
          turns: had,
          onPick: (turns) => Navigator.of(sheet).pop(turns),
        ),
      ],
    ),
  );
  if (turns == null || turns == had || !context.mounted) return;
  final first = turns
      ? firstTurn(c.reads.viewFor(item), c.itemMembers, me: social.me)
      : null;
  final messenger = ScaffoldMessenger.of(context);
  final undo = await c.setTurns(item, first: first);
  if (undo == null) {
    messenger.say('Couldn’t change that.');
    return;
  }
  messenger.sayUndo(
    c.settings,
    first == null
        ? 'Anyone does it now'
        : 'You take turns now. '
              '${turnWord(first, me: social.me, social: social.data)} first.',
    undo,
  );
}

/// How far back the split counts, in days (SO6).
const splitDays = 90;

/// "Who did it": the split over the last three months, and the last few
/// times with who did each (SY2) and how late it was.
class WhoDidItCard extends StatelessWidget {
  const WhoDidItCard({super.key, required this.view, this.onTapMine});
  final ItemView view;

  /// Opens a day the person did it themselves; null when nothing opens.
  final ValueChanged<LocalDate>? onTapMine;

  /// How many times it lists.
  static const rows = 5;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final social = SocialScope.of(context);
    final me = social.me;
    final today = view.today;
    final all = whoDidIt(view);
    final from = today.addDays(-(splitDays - 1));
    final recent = all.where((d) => !d.on.isBefore(from));
    final shown = timesDone(
      view.version,
      view.log,
      view.periods,
    ).reversed.take(rows).toList();
    final turns = TendScope.of(context).reads.turnsOf(view);
    return TendCard(
      key: const ValueKey('who-did-it'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.x16,
              Space.x16,
              Space.x16,
              Space.x8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Who did it', style: t.headline),
                const SizedBox(height: Space.x2),
                Text(
                  all.isEmpty
                      ? 'Not done yet'
                      : '${splitLine(recent, me: me, social: social.data)}, '
                            'last 3 months',
                  key: const ValueKey('who-split'),
                  style: t.subhead,
                ),
              ],
            ),
          ),
          for (final (i, d) in shown.indexed)
            CardRow(
              last: i == shown.length - 1,
              onTap: onTapMine == null || d.userId != me
                  ? null
                  : () => onTapMine!(d.occurredOn),
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x16,
                vertical: Space.x12,
              ),
              child: Row(
                children: [
                  PersonAvatar(
                    id: d.userId,
                    name: social.data.nameOf(d.userId),
                    me: d.userId == me,
                    size: 26,
                  ),
                  const SizedBox(width: Space.x12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(formatDate(d.occurredOn, today), style: t.callout),
                        if (doneLineWord(view, d.occurredOn) case final word?)
                          Text(word, style: t.subhead),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.x8),
                  Expanded(
                    child: Text(
                      _note(d, turns, me, social.data),
                      textAlign: TextAlign.end,
                      style: t.subhead,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _note(Entry d, Turns? turns, String me, SocialData social) {
    final who =
        tookTurnLine(d, turns, me: me, social: social) ??
        doerName(d.userId, me: me, social: social);
    return switch (daysLateOn(view, d.occurredOn)) {
      null || 0 => who,
      1 => '$who, 1 day late',
      final late => '$who, $late days late',
    };
  }
}

/// How sharing works, in two lines: reminders, and what the others see.
class SharedNote extends StatelessWidget {
  const SharedNote({super.key, required this.shared});
  final SharedView shared;

  @override
  Widget build(BuildContext context) {
    final who = sharedWith(shared);
    final sees = shared.others.length == 1 ? 'sees' : 'see';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.x4),
      child: Text(
        // The turns card says who is reminded.
        '${takesTurns(shared.item) ? '' : 'You each have your own reminder, '
                  'until one of you does it. '}'
        '$who $sees when you mark it done, never your notes on it.',
        key: const ValueKey('shared-note'),
        style: context.type.subhead,
      ),
    );
  }
}

/// While the invite waits for an answer.
class SharedWaiting extends StatelessWidget {
  const SharedWaiting({super.key});

  @override
  Widget build(BuildContext context) => TendCard(
    key: const ValueKey('shared-waiting'),
    child: Text(
      'Nobody else is on it yet. Once someone joins, either of you can mark '
      'it done for both. An invite works for 7 days; you can make another '
      'below.',
      style: context.type.subhead,
    ),
  );
}

/// A sheet that asks before something that cannot be taken back.
Future<bool> _ask(
  BuildContext context, {
  required String title,
  required String body,
  required String key,
  required String yes,
}) async =>
    await showTendSheet<bool>(
      context,
      builder: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: title),
          Padding(
            padding: const EdgeInsets.only(bottom: Space.x16),
            child: Text(body, style: context.type.subhead),
          ),
          TendButton(
            key: ValueKey(key),
            label: yes,
            tone: TendButtonTone.ink,
            onPressed: () => Navigator.of(sheet).pop(true),
          ),
        ],
      ),
    ) ??
    false;

/// A member leaves (SO2): asks first, then the item goes from this phone.
Future<void> leaveShared(BuildContext context, SharedView shared) async {
  final social = SocialScope.read(context);
  final close = closerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final name = shared.item.name;
  final sure = await _ask(
    context,
    title: 'Leave “$name”?',
    body:
        'It goes from your phone. ${sharedWith(shared)} '
        '${shared.others.length == 1 ? 'keeps' : 'keep'} it, with the times '
        'you did it. To come back you need a new invite.',
    key: 'leave-confirm',
    yes: 'Leave',
  );
  if (!sure || !context.mounted) return;
  messenger.say('Leaving “$name”…');
  try {
    await social.leaveShared(shared.item);
    close();
    messenger.say('You left “$name”.');
  } on Object catch (e) {
    messenger.say(socialMessage(e));
  }
}

/// "Delete for both", or for everyone with more than two.
String deleteLabel(SharedView shared) =>
    shared.others.length == 1 ? 'Delete for both' : 'Delete for everyone';

/// The creator deletes it for every member (L3): asks first, since it takes
/// the history with it and cannot be undone.
Future<void> deleteShared(BuildContext context, SharedView shared) async {
  final c = TendScope.read(context);
  final close = closerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  final name = shared.item.name;
  final sure = await _ask(
    context,
    title: '${deleteLabel(shared)}?',
    body:
        '“$name” and its whole history go from your phone and from '
        '${sharedWith(shared)}. This can’t be undone. To only put it away, '
        'archive it instead.',
    key: 'delete-confirm',
    yes: deleteLabel(shared),
  );
  if (!sure || !context.mounted) return;
  try {
    await c.purge(shared.item);
    close();
    messenger.say('Deleted “$name”.');
  } on Object {
    messenger.say('Couldn’t delete it. Try again.');
  }
}
