import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../../social/app_social.dart';
import '../../../words/words.dart';
import '../../feedback.dart';
import '../../kit/kit.dart';
import '../../kit/primitives.dart';
import '../../kit/tokens.dart';
import '../../scope.dart';
import 'people_kit.dart';
import 'shared_words.dart';

/// The Shared parts of the item page (UX 3.9, SharedItem.dc.html), Anyone
/// only (SO5): who it is shared with, who did it, and leaving or deleting it.

/// The "Shared with Sam · anyone" chip above a Shared item's name.
class SharedChip extends StatelessWidget {
  const SharedChip({super.key, required this.shared});
  final SharedView shared;

  @override
  Widget build(BuildContext context) => PeopleChip(
    key: const ValueKey('shared-chip'),
    text: shared.waiting
        ? 'Waiting for them to join'
        : 'Shared with ${sharedWith(shared)} · anyone',
    waiting: shared.waiting,
    id: shared.others.firstOrNull?.id,
    name: shared.others.firstOrNull?.displayName,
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
    final shown = all.take(rows).toList();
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
                  : () => onTapMine!(d.on),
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
                        Text(formatDate(d.on, today), style: t.callout),
                        if (doneLineWord(view, d.on) case final word?)
                          Text(word, style: t.subhead),
                      ],
                    ),
                  ),
                  Text(_note(d, me, social.data), style: t.subhead),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _note(DoneBy d, String me, SocialData social) {
    final who = doerName(d.userId, me: me, social: social);
    return switch (daysLateOn(view, d.on)) {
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
        'You each have your own reminder, until one of you does it. '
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
  final nav = Navigator.of(context);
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
  try {
    await social.leaveShared(shared.item);
    nav.pop();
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
  final nav = Navigator.of(context);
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
    nav.pop();
    messenger.say('Deleted “$name”.');
  } on Object {
    messenger.say('Couldn’t delete it. Try again.');
  }
}
