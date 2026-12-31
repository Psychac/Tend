import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../social/app_social.dart';
import '../../words/words.dart';
import '../feedback.dart';
import '../kit/dates.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'people/shared_words.dart';

/// Pause (UX 3.2, PauseSheet.dc.html): until a day or until the person
/// resumes. No confirmation screen: it pauses and offers Undo. Either kind
/// can be ended early with Resume (L4: an end only moves earlier).
Future<void> pauseFlow(BuildContext context, Item item) async {
  final c = TendScope.read(context);
  final shared = context
      .getInheritedWidgetOfExactType<SocialScope>()
      ?.notifier
      ?.shared(item);
  final result = await showTendSheet<_PauseChoice>(
    context,
    builder: (_) => _PauseSheet(item: item, today: c.today, shared: shared),
  );
  if (result == null || !context.mounted) return;
  final today = c.today;
  final backOn = result.backOn;
  // The sheet offers the day it is back; the pause ends the day before,
  // since a pause covers its last day (QS29).
  final messenger = ScaffoldMessenger.of(context);
  await c.pause(item, until: backOn?.addDays(-1));
  messenger.sayUndo(
    c.settings,
    backOn == null
        ? '${item.name} paused${forAll(shared)}'
        : '${item.name} paused${forAll(shared)} until '
              '${formatDate(backOn, today)}',
    () => c.resume(item),
  );
}

class _PauseChoice {
  const _PauseChoice(this.backOn);

  /// The first day it is back on Today; null for "until I resume".
  final LocalDate? backOn;
}

class _PauseSheet extends StatefulWidget {
  const _PauseSheet({
    required this.item,
    required this.today,
    required this.shared,
  });
  final Item item;
  final LocalDate today;

  /// Who else it is paused for (L2c); null on an item of one's own.
  final SharedView? shared;

  @override
  State<_PauseSheet> createState() => _PauseSheetState();
}

class _PauseSheetState extends State<_PauseSheet> {
  bool _untilDay = true;
  late final List<LocalDate> _quick = pauseBackOnDates(
    widget.today,
    TendScope.read(context).settings.weekGrid,
  );

  /// The day it is back, not the last paused day.
  late LocalDate _end = _quick[1];

  Future<void> _pickDate() async {
    final picked = await pickDueDate(
      context,
      today: widget.today,
      helpText: 'Back on',
      initial: _end,
      // Back today would pause nothing.
      first: widget.today.addDays(1),
      last: widget.today.addDays(365),
    );
    if (picked == null || !mounted) return;
    setState(() => _end = picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final today = widget.today;
    final custom = !_quick.contains(_end);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Pause ${widget.item.name}', style: t.title2),
        ),
        const SizedBox(height: Space.x4),
        Text(
          'While paused it leaves Today, sends no reminders, and nothing '
          'counts as missed. Your streak waits.',
          style: t.intro,
        ),
        if (widget.shared case final shared? when !shared.waiting) ...[
          const SizedBox(height: Space.x8),
          Text(
            key: const ValueKey('pause-shared'),
            'It is paused for ${sharedWith(shared)} too. Any of you can '
            'resume it.',
            style: t.intro,
          ),
        ],
        const SizedBox(height: Space.x16),
        RadioCard(
          key: const ValueKey('pause-until'),
          label: 'Until a day',
          subtitle: 'It comes back on its own',
          selected: _untilDay,
          onTap: () => setState(() => _untilDay = true),
        ),
        const SizedBox(height: Space.x8),
        RadioCard(
          key: const ValueKey('pause-open'),
          label: 'Until I resume',
          subtitle: 'Stays paused until you tap Resume',
          selected: !_untilDay,
          onTap: () => setState(() => _untilDay = false),
        ),
        if (_untilDay) ...[
          const SizedBox(height: Space.x16),
          Text('Back on', style: t.subhead),
          const SizedBox(height: Space.x8),
          Wrap(
            spacing: Space.x8,
            children: [
              for (final d in _quick)
                TendChip(
                  label: formatDate(d, today),
                  selected: d == _end,
                  onTap: () => setState(() => _end = d),
                ),
              TendChip(
                key: const ValueKey('pause-pick'),
                label: custom ? formatDate(_end, today) : 'Pick a date…',
                selected: custom,
                dashed: !custom,
                onTap: _pickDate,
              ),
            ],
          ),
        ],
        const SizedBox(height: Space.x16),
        TendButton(
          key: const ValueKey('pause-confirm'),
          tone: TendButtonTone.ink,
          label: _untilDay ? 'Pause until ${formatDate(_end, today)}' : 'Pause',
          onPressed: () =>
              Navigator.pop(context, _PauseChoice(_untilDay ? _end : null)),
        ),
      ],
    );
  }
}
