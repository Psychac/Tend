import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// "21 in a row. Go up a little?" (DV4a, UX spec 3.4): one quiet card on the
/// item page after a good stretch. It is never a notification, and nothing
/// changes unless the person says so.
class RaiseCard extends StatelessWidget {
  const RaiseCard({
    super.key,
    required this.view,
    required this.offer,
    this.note,
  });
  final ItemView view;
  final RaiseOffer offer;

  /// Who else it changes it for, on a shared item.
  final String? note;

  Future<void> _goUp(BuildContext context, Track to) async {
    final c = TendScope.read(context);
    final undo = await c.raiseTarget(
      view.item,
      to: to,
      startsOn: offer.startsOn,
    );
    if (!context.mounted) return;
    if (undo == null) {
      showMessage(context, 'Couldn’t change that.');
      return;
    }
    showUndo(
      context,
      waitingLine(c.reads.viewFor(c.reads.itemById(view.item.id)!)) ??
          'It goes up from ${formatDate(offer.startsOn, view.today)}',
      undo,
    );
  }

  Future<void> _notNow(BuildContext context, {bool never = false}) async {
    final c = TendScope.read(context);
    final undo = await c.notNowRaise(view.item, never: never);
    if (!context.mounted) return;
    showUndo(
      context,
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
    return to == null ? _notNow(context, never: true) : _goUp(context, to);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return TendCard(
      key: const ValueKey('raise-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(raiseQuestion(offer), style: t.headline),
          const SizedBox(height: Space.x4),
          for (final line in raiseLines(
            offer.from,
            offer.to,
            view.version.schedule,
          ))
            Text(line, style: t.body),
          if (note case final note?) ...[
            const SizedBox(height: Space.x4),
            Text(note, style: t.subhead),
          ],
          const SizedBox(height: Space.x12),
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x4,
            children: [
              TendChip(
                key: const ValueKey('raise-yes'),
                label: 'Go up',
                selected: true,
                onTap: () => _goUp(context, offer.to),
              ),
              TendChip(
                key: const ValueKey('raise-adjust'),
                label: 'Adjust',
                onTap: () => _adjust(context),
              ),
              TendChip(
                key: const ValueKey('raise-not-now'),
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

/// What the Adjust sheet hands back: the track to go up to, or null for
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
  final RaiseOffer offer;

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
                  keyPrefix: 'raise-$i',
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
          key: const ValueKey('raise-save'),
          label: 'Use this',
          tone: TendButtonTone.ink,
          onPressed: changed
              ? () => Navigator.pop(context, _Adjusted(withAmounts(from, _to)))
              : null,
        ),
        const SizedBox(height: Space.x4),
        TextButton(
          key: const ValueKey('raise-never'),
          onPressed: () => Navigator.pop(context, const _Adjusted(null)),
          child: const Text('Don’t ask again for this one'),
        ),
      ],
    );
  }
}
