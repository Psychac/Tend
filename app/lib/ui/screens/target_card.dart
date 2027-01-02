import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// "21 in a row. Go up a little?" (DV4a), or "Make this a little easier?"
/// (DV4c): one quiet card on the item page (UX spec 3.4). It is never a
/// notification, and nothing changes unless the person says so.
class TargetCard extends StatelessWidget {
  const TargetCard({
    super.key,
    required this.view,
    required this.offer,
    this.note,
    this.named = false,
  });
  final ItemView view;
  final TargetOffer offer;

  /// Whether it says what it is about, off the item's own page.
  final bool named;

  bool get _easier => offer is ShrinkOffer;

  /// Who else it changes it for, on a shared item.
  final String? note;

  Future<void> _change(BuildContext context, Track to) async {
    final c = TendScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final undo = await c.changeTarget(
      view.item,
      to: to,
      startsOn: offer.startsOn,
    );
    if (undo == null) {
      messenger.say('Couldn’t change that.');
      return;
    }
    messenger.sayUndo(
      c.settings,
      changedLine(to, view.version.schedule, offer.startsOn, view.today),
      undo,
    );
  }

  Future<void> _notNow(BuildContext context, {bool never = false}) async {
    final c = TendScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final undo = await c.notNow(view.item, easier: _easier, never: never);
    messenger.sayUndo(
      c.settings,
      never ? 'It won’t ask again for ${view.item.name}' : 'It stays as it is',
      undo,
    );
  }

  Future<void> _adjust(BuildContext context) async {
    final picked = await showTendSheet<_Adjusted>(
      context,
      builder: (_) => _AdjustSheet(
        name: view.item.name,
        schedule: view.version.schedule,
        offer: offer,
      ),
    );
    if (picked == null || !context.mounted) return;
    final to = picked.to;
    return to == null ? _notNow(context, never: true) : _change(context, to);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final schedule = view.version.schedule;
    return TendCard(
      key: const ValueKey('target-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (named) Text(view.item.name, style: t.subhead),
          Text(offerQuestion(offer, schedule.rule), style: t.headline),
          const SizedBox(height: Space.x4),
          for (final line in offerLines(offer.from, offer.to, schedule))
            Text(line, style: t.body),
          for (final line in [?offerReason(offer), ?note]) ...[
            const SizedBox(height: Space.x4),
            Text(line, style: t.subhead),
          ],
          const SizedBox(height: Space.x12),
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x4,
            children: [
              TendChip(
                key: const ValueKey('target-yes'),
                label: _easier ? 'Make it easier' : 'Go up',
                selected: true,
                onTap: () => _change(context, offer.to),
              ),
              TendChip(
                key: const ValueKey('target-adjust'),
                label: 'Adjust',
                onTap: () => _adjust(context),
              ),
              TendChip(
                key: const ValueKey('target-not-now'),
                label: 'Not now',
                onTap: () => _notNow(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the Adjust sheet hands back: the track to change to, or null for
/// "Don't ask again".
class _Adjusted {
  const _Adjusted(this.to);
  final Track? to;
}

/// The offer's amounts on steppers, filled in with what was offered.
class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet({
    required this.name,
    required this.schedule,
    required this.offer,
  });
  final String name;
  final Schedule schedule;
  final TargetOffer offer;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  late final Map<Object?, num> _now = amountsOf(
    widget.offer.from,
    widget.schedule,
  );
  late final Map<Object?, num> _to = {
    ...amountsOf(widget.offer.to, widget.schedule),
  };

  /// "3 times a week" has at most a day each.
  num? get _most => switch (widget.schedule.rule) {
    PeriodQuota(period: QuotaPeriod.week) => 7,
    PeriodQuota() => 28,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final from = widget.offer.from;
    final step = stepOf(from);
    final rule = widget.schedule.rule;
    final changed = _to.entries.any((e) => e.value != _now[e.key]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: 'How much from now on?',
          subtitle:
              '${widget.name} · from '
              '${formatDate(widget.offer.startsOn, TendScope.of(context).today)}',
        ),
        const SizedBox(height: Space.x8),
        for (final (i, MapEntry(:key, :value)) in _to.entries.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.x8),
            // The stepper goes under the word where they do not fit side by
            // side (large text).
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: Space.x4,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (amountFor(key, widget.schedule, from) case final word?)
                      Text(word, style: t.chip),
                    Text(
                      'Now ${lowerFirst(targetWord(_now[key]!, rule, from))}',
                      style: t.subhead,
                    ),
                  ],
                ),
                CountStepper(
                  size: StepSize.small,
                  keyPrefix: 'target-$i',
                  fill: context.colors.field,
                  value: from.measurement.type == MeasureType.duration
                      ? amountWord(value, from.measurement)
                      : formatAmount(value),
                  lessLabel: 'Less',
                  moreLabel: 'More',
                  onMinus: value - step > 0
                      ? () => setState(() => _to[key] = value - step)
                      : null,
                  onPlus: _most != null && value + step > _most!
                      ? null
                      : () => setState(() => _to[key] = value + step),
                ),
              ],
            ),
          ),
        const SizedBox(height: Space.x12),
        TendButton(
          key: const ValueKey('target-save'),
          label: 'Use this',
          onPressed: changed
              ? () => Navigator.pop(context, _Adjusted(withAmounts(from, _to)))
              : null,
        ),
        const SizedBox(height: Space.x4),
        TextButton(
          key: const ValueKey('target-never'),
          onPressed: () => Navigator.pop(context, const _Adjusted(null)),
          child: const Text('Don’t ask again for this one'),
        ),
      ],
    );
  }
}
