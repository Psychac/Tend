import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// "It’s been about every 5 days lately" (DV4d): one quiet card on a chore's
/// page that offers to ask for what really happens. Never a notification, and
/// nothing changes unless the person says so.
class RhythmCard extends StatelessWidget {
  const RhythmCard({
    super.key,
    required this.view,
    required this.offer,
    this.note,
    this.named = false,
  });
  final ItemView view;
  final RhythmOffer offer;

  /// Who else it changes it for, on a shared item.
  final String? note;

  /// Whether it says what it is about, off the item's own page.
  final bool named;

  Future<void> _change(BuildContext context) async {
    final c = TendScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final undo = await c.changeRhythm(view.item, offer.to);
    if (undo == null) {
      messenger.say('Couldn’t change that.');
      return;
    }
    messenger.sayUndo(c.settings, '${everyWord(offer.to)} from now on', undo);
  }

  Future<void> _keep(BuildContext context) async {
    final c = TendScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final undo = await c.keepRhythm(view.item);
    messenger.sayUndo(c.settings, 'It stays as it is', undo);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return TendCard(
      key: const ValueKey('rhythm-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (named) Text(view.item.name, style: t.subhead),
          Text(rhythmLine(offer.to), style: t.headline),
          const SizedBox(height: Space.x4),
          Text(
            'Tend brings it back ${lowerFirst(everyWord(offer.from))}.',
            style: t.body,
          ),
          if (note != null) ...[
            const SizedBox(height: Space.x4),
            Text(note!, style: t.subhead),
          ],
          const SizedBox(height: Space.x12),
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x4,
            children: [
              TendChip(
                key: const ValueKey('rhythm-yes'),
                label: 'Make it ${lowerFirst(everyWord(offer.to))}',
                selected: true,
                onTap: () => _change(context),
              ),
              TendChip(
                key: const ValueKey('rhythm-keep'),
                label: 'Keep it as it is',
                onTap: () => _keep(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
