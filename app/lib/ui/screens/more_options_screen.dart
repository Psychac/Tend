import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../state/controller.dart';
import '../../state/item_draft.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'icon_screen.dart';
import 'varies_screen.dart';

/// More options (AddMore.dc.html): colour and icon, how it is counted, what
/// a miss does, extra days and while paused. Changes go straight to the add
/// screen; Done returns to the sentence.
class MoreOptionsScreen extends StatefulWidget {
  const MoreOptionsScreen({
    super.key,
    required this.draft,
    required this.colour,
    required this.icon,
    required this.reminderWord,
  });

  /// The add screen's draft: changes here show there at once.
  final ItemDraft draft;

  /// The colour and icon on show, and what the Reminder row says, as the add
  /// screen words them.
  final String Function(TendController) colour;
  final String Function() icon;
  final String Function() reminderWord;

  @override
  State<MoreOptionsScreen> createState() => MoreOptionsScreenScreenState();
}

class MoreOptionsScreenScreenState extends State<MoreOptionsScreen> {
  ItemDraft get d => widget.draft;
  late final _unit = TextEditingController(text: d.unit);

  @override
  void initState() {
    super.initState();
    d.addListener(_changed);
  }

  @override
  void dispose() {
    d.removeListener(_changed);
    _unit.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// The icon shown before the common ones when it is not one of them: the
  /// item's own, or the last one picked from all. It stays while others are
  /// tried, so it can be picked again.
  late String _ownIcon = drawnIcon(widget.icon());

  Future<void> _allIcons(String icon, ItemLook look) async {
    final picked = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => IconScreen(selected: icon, look: look),
      ),
    );
    if (picked == null || !mounted) return;
    _ownIcon = picked;
    d.edit((d) => d.icon = picked);
  }

  void _set(void Function(ItemDraft d) change) {
    HapticFeedback.selectionClick();
    d.edit(change);
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final when = d.when;
    final colour = widget.colour(c);
    final icon = widget.icon();
    final look = context.itemLook(colour);
    final defaultGrace = d.defaultGrace;
    final grace = d.shownGrace;
    final graceOptions = {0, 1, 3, defaultGrace}.toList()..sort();

    Widget card(List<Widget> children) => TendCard(
      color: colors.card,
      padding: const EdgeInsets.all(Space.x16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    Widget heading(String title, [String? explain]) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: t.headline)),
          if (explain != null) ...[
            const SizedBox(height: Space.x2),
            Text(explain, style: t.subhead.copyWith(height: 1.45)),
          ],
        ],
      ),
    );
    Widget radios(List<Widget> cards) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.x8),
          cards[i],
        ],
      ],
    );

    final counted = d.howCounted != HowCounted.check;
    final targetStep = d.targetStep;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('More options', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x24,
        ),
        children: [
          // Colour and icon (AP1), with a live preview.
          TendCard(
            padding: const EdgeInsets.all(Space.x16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconSquare(iconKey: icon, colourKey: colour, size: 52),
                const SizedBox(width: Space.x16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: Space.x8,
                        runSpacing: Space.x8,
                        children: [
                          for (final key in ItemPalette.keys)
                            _ColourDot(
                              key: ValueKey('colour-$key'),
                              colourKey: key,
                              selected: key == colour,
                              onTap: () => _set((d) => d.colour = key),
                            ),
                        ],
                      ),
                      const SizedBox(height: Space.x8),
                      Wrap(
                        spacing: Space.x8,
                        runSpacing: Space.x8,
                        children: [
                          for (final key in [
                            if (!commonIcons.contains(_ownIcon)) _ownIcon,
                            ...commonIcons,
                          ])
                            IconChoice(
                              key: ValueKey('icon-$key'),
                              icon: iconByKey(key),
                              look: look,
                              resting: colors.paper,
                              selected: key == icon,
                              onTap: () => _set((d) => d.icon = key),
                            ),
                        ],
                      ),
                      const SizedBox(height: Space.x12),
                      TendChip(
                        key: const ValueKey('all-icons'),
                        label: 'All icons',
                        onTap: () => _allIcons(icon, look),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // A limit says how much in its sentence.
          if (!when.isQuota && !d.isAvoided) ...[
            const SizedBox(height: Space.x16),
            card([
              heading('How do you count it?'),
              _MeasureGrid(
                selected: d.howCounted,
                onPick: (m) {
                  _set((d) => d.countBy(m));
                  _unit.text = d.unit;
                },
              ),
              if (counted && d.lineAmounts.isNotEmpty) ...[
                const SizedBox(height: Space.x12),
                Text(
                  'Each one has its own amount, under “Does it change?”.',
                  key: const ValueKey('amounts-in-list'),
                  style: t.subhead,
                ),
              ] else if (counted) ...[
                const SizedBox(height: Space.x12),
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    Space.x16,
                    Space.x8,
                    Space.x8,
                    Space.x8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.paper,
                    borderRadius: Corner.radius(Corner.md),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          d.ownTargets.isNotEmpty
                              ? 'Other days'
                              : d.howCounted == HowCounted.time
                              ? 'At least'
                              : 'Target each time',
                          style: t.chip,
                        ),
                      ),
                      CountStepper(
                        size: StepSize.small,
                        keyPrefix: 'target',
                        value: d.howCounted == HowCounted.time
                            ? '${formatAmount(d.target)} min'
                            : formatAmount(d.target),
                        lessLabel: 'Less',
                        moreLabel: 'More',
                        onMinus: d.target > targetStep
                            ? () => _set((d) => d.target -= targetStep)
                            : null,
                        onPlus: () => _set((d) => d.target += targetStep),
                      ),
                    ],
                  ),
                ),
              ],
              if (counted && d.howCounted != HowCounted.time) ...[
                const SizedBox(height: Space.x8),
                TextField(
                  key: const ValueKey('unit-field'),
                  controller: _unit,
                  style: t.body,
                  decoration: InputDecoration(
                    labelText: 'What you count',
                    hintText: d.howCounted == HowCounted.amount
                        ? 'litres, km, ₹'
                        : 'glasses, pages, reps',
                    fillColor: colors.paper,
                  ),
                  onChanged: (text) => d.edit((d) => d.unit = text),
                ),
              ],
            ]),
          ],
          if (d.canVary) ...[
            const SizedBox(height: Space.x16),
            _LinkCard(
              key: const ValueKey('more-varies'),
              title: 'Does it change?',
              value: d.isAvoided
                  ? d.ownTargets.isEmpty
                        ? 'Same every day'
                        : limitWord(d.when.rule, d.tracks.first)
                  : changesWord(
                      d.schedule,
                      d.tracks.first,
                      h24: context.clock24,
                    ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => VariesScreen(draft: d)),
              ),
            ),
          ],
          if (d.missApplies) ...[
            const SizedBox(height: Space.x16),
            card([
              heading(
                'If you miss one',
                'Most things that repeat every few days or less count as '
                    'missed. Chores wait.',
              ),
              radios([
                RadioCard(
                  key: const ValueKey('miss-overdue'),
                  label: 'It waits until you do it',
                  subtitle: 'Shows as overdue, no streak to lose',
                  selected: d.miss == OnMiss.overdue,
                  onTap: () => _set((d) => d.miss = OnMiss.overdue),
                ),
                RadioCard(
                  key: const ValueKey('miss-fail'),
                  label: 'It counts as missed',
                  subtitle: 'Keeps a streak; the next one starts fresh',
                  selected: d.miss == OnMiss.fail,
                  onTap: () => _set((d) => d.miss = OnMiss.fail),
                ),
              ]),
            ]),
          ],
          if (when.rule is! AsNeeded && !d.isAvoided) ...[
            const SizedBox(height: Space.x16),
            card([
              heading(
                'Give me extra days',
                'A little slack before it counts as late.',
              ),
              radios([
                for (final n in graceOptions)
                  RadioCard(
                    key: ValueKey('grace-$n'),
                    label: n == 0
                        ? 'No extra days'
                        : '$n extra ${n == 1 ? 'day' : 'days'}',
                    subtitle: n == 0
                        ? 'Late from the day after it is due'
                        : 'Late from ${n + 1} days after',
                    selected: grace == n,
                    onTap: () => _set((d) => d.grace = n),
                  ),
              ]),
            ]),
          ],
          if (d.warnApplies) ...[
            const SizedBox(height: Space.x16),
            card([
              heading('Due soon from', 'When it starts showing as due soon.'),
              radios([
                for (final n in <int?>[null, 1, 3, 7, 14])
                  RadioCard(
                    key: ValueKey('warn-${n ?? 'default'}'),
                    label: n == null ? 'As in Settings' : daysBeforeWord(n),
                    subtitle: n == null
                        ? daysBeforeWord(c.settings.dueSoonDays)
                        : null,
                    selected: d.warnBefore == n,
                    onTap: () => _set((d) => d.warnBefore = n),
                  ),
              ]),
            ]),
          ],
          if (d.waits) ...[
            const SizedBox(height: Space.x16),
            card([
              heading(
                'While paused',
                'If it falls due while you have paused it.',
              ),
              radios([
                for (final (value, key, label, sub) in const [
                  (
                    PauseLateness.waits,
                    'paused-waits',
                    'Waits for me',
                    'Paused days do not count as late',
                  ),
                  (
                    PauseLateness.keepsDeadline,
                    'paused-deadline',
                    'Keeps its deadline',
                    'Lateness counts from the real due date',
                  ),
                ])
                  RadioCard(
                    key: ValueKey(key),
                    label: label,
                    subtitle: sub,
                    selected: d.pauseLateness == value,
                    onTap: () => _set((d) => d.pauseLateness = value),
                  ),
              ]),
            ]),
          ],
          if (!d.isAvoided) ...[
            const SizedBox(height: Space.x16),
            _LinkCard(
              key: const ValueKey('more-time'),
              title: 'Reminder and time of day',
              value: widget.reminderWord(),
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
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
            key: const ValueKey('more-done'),
            label: 'Done',
            tone: TendButtonTone.ink,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
  }
}

/// A card that opens another screen: what it is, and what is chosen there.
class _LinkCard extends StatelessWidget {
  const _LinkCard({
    super.key,
    required this.title,
    required this.value,
    required this.onTap,
  });
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return TendCard(
      padding: EdgeInsets.zero,
      child: Pressable(
        pressedScale: 1,
        dim: 0.5,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.x16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.headline),
                    const SizedBox(height: Space.x2),
                    Text(value, style: t.subhead),
                  ],
                ),
              ),
              LineIcon.ui(
                UiIcon.chevron,
                size: 20,
                color: context.colors.inkSecondary,
                strokeWidth: 2.4,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColourDot extends StatelessWidget {
  const _ColourDot({
    super.key,
    required this.colourKey,
    required this.selected,
    required this.onTap,
  });
  final String colourKey;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      pressedScale: 0.9,
      semanticLabel: colourName(colourKey),
      // A 28 px dot in a 36 px box; Pressable makes the tap target at least
      // 44 px (Space.hit).
      child: SizedBox(
        width: 36,
        height: 36,
        child: Center(
          child: AnimatedContainer(
            duration: Fade.state,
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.itemLook(colourKey).fill,
              border: Border.all(
                color: selected ? colors.ink : colors.card,
                width: 3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MeasureGrid extends StatelessWidget {
  const _MeasureGrid({required this.selected, required this.onPick});
  final HowCounted selected;
  final void Function(HowCounted) onPick;

  static const _labels = {
    HowCounted.check: ('Just done', 'Done or not'),
    HowCounted.count: ('Count', 'Glasses, pages, reps'),
    HowCounted.amount: ('Amount', 'Litres, km, ₹'),
    HowCounted.time: ('Time spent', 'Minutes'),
  };

  @override
  Widget build(BuildContext context) {
    return TileGrid(
      gap: Space.x8,
      children: [for (final m in HowCounted.values) _card(context, m)],
    );
  }

  Widget _card(BuildContext context, HowCounted m) {
    final t = context.type;
    final colors = context.colors;
    final (label, sub) = _labels[m]!;
    final on = m == selected;
    return Pressable(
      selected: on,
      inMutuallyExclusiveGroup: true,
      key: ValueKey('measure-${m.name}'),
      onTap: () => onPick(m),
      pressedScale: 0.98,
      semanticLabel: '$label, $sub',
      child: AnimatedContainer(
        duration: Fade.state,
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.x12,
          vertical: Space.x8,
        ),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: Corner.radius(Corner.md),
          border: Border.all(color: on ? colors.ink : colors.track, width: 2),
        ),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(label, style: t.chip.weight(FontWeight.w800)),
              Text(sub, style: t.subhead),
            ],
          ),
        ),
      ),
    );
  }
}
