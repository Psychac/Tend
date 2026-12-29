import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/item_draft.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/tokens.dart';
import 'line_picker.dart';
import 'own_time.dart';

/// "It alternates" (docs/tend-variations.md, section 2): the lines in order,
/// what is next up, and what happens after a missed one.
class ListPanel extends StatelessWidget {
  const ListPanel({super.key, required this.draft});
  final ItemDraft draft;

  void _set(void Function(ItemDraft d) change) {
    HapticFeedback.selectionClick();
    draft.edit(change);
  }

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final t = context.type;
    final lines = d.lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: lines.length,
          onReorderItem: (from, to) => _set((d) => d.moveLine(from, to)),
          itemBuilder: (_, i) => Padding(
            key: ValueKey(lines[i].id),
            padding: const EdgeInsets.only(bottom: Space.x8),
            child: _Line(draft: d, line: lines[i], index: i),
          ),
        ),
        if (d.canAddLine)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('line-add'),
              onPressed: () => _set((d) => d.addLine()),
              icon: const LineIcon.ui(UiIcon.add, size: 18, strokeWidth: 2.6),
              label: const Text('Add another'),
            ),
          ),
        const SizedBox(height: Space.x8),
        if (!d.listReady)
          Text(
            d.linesHaveAmounts
                ? 'Give them different amounts or names.'
                : 'Name at least two, like “Deep clean” and “Quick clean”.',
            key: const ValueKey('list-hint'),
            style: t.subhead,
          )
        else ...[
          NextUpCard(
            lines: d.savedLines,
            track: d.tracks.first,
            nextUp: d.nextUp!,
            onPick: (id) => _set((d) => d.nextUp = id),
          ),
          if (d.canCarryOn) ...[
            const SizedBox(height: Space.x20),
            Semantics(
              header: true,
              child: Text('After a missed one', style: t.headline),
            ),
            const SizedBox(height: Space.x8),
            RadioCard(
              key: const ValueKey('missed-again'),
              label: 'Same one again',
              subtitle: 'It stays up until you do it',
              selected: !d.carriesOn,
              onTap: () => _set((d) => d.carriesOn = false),
            ),
            const SizedBox(height: Space.x8),
            RadioCard(
              key: const ValueKey('missed-carry-on'),
              label: 'Carry on',
              subtitle: 'The dates decide, like bin days',
              selected: d.carriesOn,
              onTap: () => _set((d) => d.carriesOn = true),
            ),
          ],
        ],
      ],
    );
  }
}

/// One line: a handle to drag it by, its name, its amount on a counted item,
/// and a cross that takes it away.
class _Line extends StatefulWidget {
  const _Line({required this.draft, required this.line, required this.index});
  final ItemDraft draft;
  final DraftLine line;
  final int index;

  @override
  State<_Line> createState() => _LineState();
}

class _LineState extends State<_Line> {
  late final _name = TextEditingController(text: widget.line.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final line = widget.line;
    final n = widget.index + 1;
    final t = context.type;
    final colors = context.colors;
    final step = d.targetStep;
    void amount(num to) => d.edit((_) => line.amount = to);
    return TendCard(
      padding: const EdgeInsets.fromLTRB(0, Space.x8, Space.x4, Space.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Typing stops first: a field with the cursor in it cannot be
              // lifted out of the list.
              Listener(
                onPointerDown: (_) => FocusScope.of(context).unfocus(),
                child: ReorderableDragStartListener(
                  index: widget.index,
                  child: Semantics(
                    label: 'Drag to move number $n',
                    child: SizedBox.square(
                      key: ValueKey('line-drag-$n'),
                      dimension: Space.hit,
                      child: Center(
                        child: LineIcon.ui(
                          UiIcon.drag,
                          size: 20,
                          color: colors.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  key: ValueKey('line-name-$n'),
                  controller: _name,
                  style: t.body,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    hintText: d.linesHaveAmounts ? 'Add a name' : 'Name',
                    fillColor: colors.paper,
                  ),
                  onChanged: (text) => d.edit((_) => line.name = text),
                ),
              ),
              if (d.canRemoveLine)
                IconButton(
                  key: ValueKey('line-remove-$n'),
                  tooltip: 'Remove number $n',
                  onPressed: () => d.edit((d) => d.removeLine(line.id)),
                  icon: LineIcon.ui(
                    UiIcon.close,
                    size: 18,
                    color: colors.inkSecondary,
                  ),
                )
              else
                const SizedBox(width: Space.x12),
            ],
          ),
          if (d.linesHaveAmounts) ...[
            const SizedBox(height: Space.x8),
            Padding(
              padding: const EdgeInsets.only(left: Space.hit, right: Space.x12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    d.howCounted == HowCounted.time
                        ? 'Amount'
                        : 'Amount (${d.unitText})',
                    style: t.chip,
                  ),
                  CountStepper(
                    size: StepSize.small,
                    keyPrefix: 'line-amount-$n',
                    fill: colors.paper,
                    value: d.howCounted == HowCounted.time
                        ? '${formatAmount(line.amount)} min'
                        : formatAmount(line.amount),
                    lessLabel: 'Less',
                    moreLabel: 'More',
                    onMinus: line.amount > step
                        ? () => amount(line.amount - step)
                        : null,
                    onPlus: () => amount(line.amount + step),
                  ),
                ],
              ),
            ),
          ],
          if (d.linesHaveTimes)
            Padding(
              padding: const EdgeInsets.only(left: Space.hit),
              child: OwnTime(
                keyPrefix: 'line-$n',
                draft: d,
                title: line.name.trim().isEmpty
                    ? 'Number $n'
                    : line.name.trim(),
                slots: d.timesOf(line),
                usual: 'Usual time',
                onChanged: (slots) => d.edit((_) => line.slots = slots),
              ),
            ),
        ],
      ),
    );
  }
}
