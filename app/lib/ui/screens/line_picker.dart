import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

// Picking one line of a list that alternates (domain spec VR7, VR8): for
// "Next up", and for "I did a different one".

/// Asks which of [lines] it is; null when the person backs out. [track] gives
/// each its amount. The one that is up, [up], says so.
Future<String?> pickLine(
  BuildContext context, {
  required String title,
  required List<VariationLine> lines,
  Track? track,
  String? up,
}) => showTendSheet<String>(
  context,
  builder: (ctx) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(title: title),
      const SizedBox(height: Space.x8),
      for (final (i, line) in lines.indexed)
        SheetRow(
          key: ValueKey('line-${line.id}'),
          label: lineWord(line, track),
          subtitle: switch ([
            if (line.name != null) ?lineAmount(line.id, track),
            if (line.id == up) 'Next up now',
          ]) {
            [] => null,
            final about => about.join(' · '),
          },
          last: i == lines.length - 1,
          onTap: () => Navigator.pop(ctx, line.id),
        ),
    ],
  ),
);

/// "I did a different one" (VR7): asks which, and records it done. On a
/// counted item that logs what was left of it.
Future<void> didDifferentOne(
  BuildContext context,
  ItemView view, {
  String? slot,
}) async {
  final c = TendScope.read(context);
  final up = view.current?.occurrence.lineId;
  final track = mainTrack(view.version);
  final line = await pickLine(
    context,
    title: 'Which one did you do?',
    lines: [
      for (final l in view.version.schedule.variations!.lines)
        if (l.id != up) l,
    ],
    track: track,
  );
  if (line == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final entry = await c.markDone(
    view,
    slot: slot,
    lineId: line,
    amount: leftForLine(view, line),
  );
  if (entry == null) {
    messenger.say('That couldn’t be saved.');
    return;
  }
  final after = c.reads.viewFor(view.item);
  final next = nextLineOf(after);
  messenger.sayUndo(
    c.settings,
    withWin(
      c,
      view,
      [
        'Done: ${lineWordOf(after, line)}',
        if (next != null) 'Next: ${lineWordOf(after, next)}',
      ].join('. '),
    ),
    () => c.undo(entry),
  );
}

/// A row that says what is next up and changes it (VR8): on the screen that
/// builds the list, and on the item's page.
class NextUpCard extends StatelessWidget {
  const NextUpCard({
    super.key,
    required this.lines,
    required this.track,
    required this.nextUp,
    required this.onPick,
  });
  final List<VariationLine> lines;
  final Track? track;
  final String nextUp;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final line = lines.where((l) => l.id == nextUp).firstOrNull;
    final word = line == null ? '' : lineWord(line, track);
    return TendCard(
      padding: EdgeInsets.zero,
      child: Pressable(
        key: const ValueKey('next-up'),
        pressedScale: 1,
        dim: 0.5,
        semanticLabel: 'Next up: $word. Change',
        onTap: () async {
          final id = await pickLine(
            context,
            title: 'What is next up?',
            lines: lines,
            track: track,
            up: nextUp,
          );
          if (id != null) onPick(id);
        },
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.all(Space.x16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Next up', style: t.subhead),
                      const SizedBox(height: Space.x2),
                      Text(word, style: t.headline),
                    ],
                  ),
                ),
                Text('Change', style: t.chip),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
