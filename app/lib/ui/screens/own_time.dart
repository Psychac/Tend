import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../state/item_draft.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'time_fields.dart';

/// The time of day of one weekday, or of one line of a list, when it is not
/// the item's (VR9): what it is, a tap to change it, and a cross that puts it
/// back to the usual.
class OwnTime extends StatelessWidget {
  const OwnTime({
    super.key,
    required this.keyPrefix,
    required this.draft,
    required this.title,
    required this.slots,
    required this.usual,
    required this.onChanged,
  });
  final String keyPrefix;
  final ItemDraft draft;

  /// What it is the time of: "Saturday".
  final String title;

  /// Its own times; null while it has the item's.
  final List<String>? slots;

  /// What it says then: "Same time as other days".
  final String usual;

  /// Called with the times picked, or null for the item's.
  final ValueChanged<List<String>?> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final own = slots;
    final word = own == null
        ? usual
        : capitalise(timesWord(own, h24: context.clock24));
    return Row(
      children: [
        Expanded(
          child: Pressable(
            key: ValueKey('$keyPrefix-time'),
            pressedScale: 1,
            dim: 0.5,
            semanticLabel: 'Time: $word. Change',
            onTap: () async {
              FocusScope.of(context).unfocus();
              final picked = await Navigator.of(context).push<List<String>>(
                MaterialPageRoute(
                  builder: (_) => OwnTimeScreen(
                    title: title,
                    slots: own ?? draft.shownSlots,
                    many: allowsManySlots(draft.when.rule),
                  ),
                ),
              );
              if (picked != null) onChanged(picked);
            },
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.x8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Time', style: t.subhead),
                    Text(
                      word,
                      style: t.chip.copyWith(
                        color: own == null ? colors.inkSecondary : colors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (own != null)
          IconButton(
            key: ValueKey('$keyPrefix-time-clear'),
            tooltip: usual,
            onPressed: () => onChanged(null),
            icon: LineIcon.ui(
              UiIcon.close,
              size: 18,
              color: colors.inkSecondary,
            ),
          ),
      ],
    );
  }
}

/// Only the time, for one weekday or one line of a list (VR9), named by
/// [title]. The reminder is the item's, so it is not asked here. Hands back
/// the times, or null if the person backs out.
class OwnTimeScreen extends StatefulWidget {
  const OwnTimeScreen({
    super.key,
    required this.title,
    required this.slots,
    required this.many,
  });
  final String title;
  final List<String> slots;
  final bool many;

  @override
  State<OwnTimeScreen> createState() => _OwnTimeScreenState();
}

class _OwnTimeScreenState extends State<OwnTimeScreen> {
  late List<String> _slots = widget.slots;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: PageBar(title: widget.title),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x8,
        Space.margin,
        Space.x40,
      ),
      children: [
        TendCard(
          child: TimeFields(
            slots: _slots,
            many: widget.many,
            onChanged: (slots) => setState(() => _slots = slots),
          ),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x16,
          Space.margin,
          Space.x12,
        ),
        child: TendButton(
          key: const ValueKey('use-time'),
          label:
              'Use ${lowerFirst(_slots.isEmpty ? 'anytime' : slotsSentence(_slots, h24: context.clock24))}',
          onPressed: () => Navigator.of(context).pop(_slots),
        ),
      ),
    ),
  );
}
