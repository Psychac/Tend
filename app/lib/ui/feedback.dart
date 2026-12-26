import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../social/app_social.dart';
import '../state/controller.dart';
import '../words/words.dart';
import 'kit/dates.dart';
import 'kit/kit.dart';
import 'kit/primitives.dart';
import 'kit/tokens.dart';
import 'scope.dart';
import 'screens/log_day_screen.dart';

/// A short message with Undo, shown for the `undoSeconds` setting (5 seconds
/// unless changed). Undo, never confirm.
SnackBar undoSnackBar(
  UserSettings settings,
  String message,
  VoidCallback undo,
) => SnackBar(
  content: Text(message),
  duration: Duration(seconds: settings.undoSeconds),
  action: SnackBarAction(label: 'Undo', onPressed: undo),
);

/// Bottom-of-screen messages, each replacing any other. On the messenger so
/// a caller can take it before an await and still use it after.
extension TendMessages on ScaffoldMessengerState {
  /// A short message.
  void say(String text) {
    clearSnackBars();
    showSnackBar(SnackBar(content: Text(text)));
  }

  /// [message] with Undo: see [undoSnackBar].
  void sayUndo(UserSettings settings, String message, VoidCallback undo) {
    clearSnackBars();
    showSnackBar(undoSnackBar(settings, message, undo));
  }
}

/// A short message at the bottom of the screen, replacing any other.
void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).say(text);

/// Shows [undoSnackBar] in [context]'s messenger, replacing any other.
void showUndo(
  BuildContext context,
  String message,
  Future<void> Function() undo,
) =>
    ScaffoldMessenger.of(context)
        .sayUndo(TendScope.read(context).settings, message, undo);

/// One tap done. Count items add one. Shows the undo toast.
Future<void> doneWithUndo(
  BuildContext context,
  ItemView view, {
  String? slot,
}) async {
  final c = TendScope.read(context);
  final entry = await c.markDone(view, slot: slot);
  if (entry == null || !context.mounted) return;
  showUndo(context, _doneMessage(context, c, view), () => c.undo(entry));
}

String _doneMessage(BuildContext context, TendController c, ItemView view) {
  // A Together item: the partner sees the new total (UX 3.1).
  final together = context
      .getInheritedWidgetOfExactType<SocialScope>()
      ?.notifier
      ?.together(view.item);
  if (together != null && !together.waiting) {
    final who = together.partnerName ?? 'They';
    return together.goal == null
        ? 'Done. $who will see it.'
        : 'Done. $who will see ${together.total} of '
              '${together.goal!.perMonth}.';
  }
  final after = c.reads.viewFor(view.item);
  if (after.isDue) {
    return '${view.item.name}: ${statusLine(after, h24: c.settings.clock24)}';
  }
  return 'Done: ${view.item.name}';
}

Future<void> skipWithUndo(BuildContext context, ItemView view) async {
  final c = TendScope.read(context);
  final entry = await c.skip(view);
  if (entry == null || !context.mounted) return;
  showUndo(context, 'Skipped ${view.item.name}', () => c.undo(entry));
}

/// Asks how many, for a counted item. Returns null if dismissed.
Future<num?> askAmount(BuildContext context, ItemView view) =>
    showModalBottomSheet<num>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AmountSheet(
        unit: unitWord(view),
        wholeOnly: countedTrack(view)?.measurement.type == MeasureType.count,
        max: amountLimit(context, view),
      ),
    );

/// The most one entry of [view]'s counted track may add, from the person's
/// settings (E4, QS69), or null for no limit.
num? amountLimit(BuildContext context, ItemView view) {
  final track = countedTrack(view);
  return track == null
      ? null
      : maxAmountFor(track, TendScope.read(context).settings);
}

/// What is wrong with [text] as an amount, or null when it is fine. [max]
/// is the most one entry may add.
String? amountProblem(String text, {required bool wholeOnly, num? max}) {
  final v = num.tryParse(text.trim().replaceAll(',', '.'));
  if (v == null || v.isNaN || v.isInfinite) return 'Type a number, like 2';
  if (v <= 0) return 'It needs to be more than 0';
  if (wholeOnly && v != v.roundToDouble()) return 'Whole numbers only';
  if (max != null && v > max) return 'That’s more than ${formatAmount(max)}';
  return null;
}

class AmountSheet extends StatefulWidget {
  const AmountSheet({
    super.key,
    required this.unit,
    this.wholeOnly = false,
    this.max,
  });
  final String unit;

  /// The most one entry may add, or null for no limit.
  final num? max;

  /// Counts take whole numbers ("times"); amounts like litres may be decimal.
  final bool wholeOnly;

  @override
  State<AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<AmountSheet> {
  final _controller = TextEditingController();
  String? _problem;

  void _submit() {
    final text = _controller.text;
    final problem = amountProblem(
      text,
      wholeOnly: widget.wholeOnly,
      max: widget.max,
    );
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.pop(context, num.parse(text.trim().replaceAll(',', '.')));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.margin,
          Space.x4,
          Space.margin,
          Space.x16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('How many ${widget.unit}?', style: context.type.title2),
            const SizedBox(height: Space.x16),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              style: context.type.title3,
              decoration: InputDecoration(errorText: _problem),
              onChanged: (_) {
                if (_problem != null) setState(() => _problem = null);
              },
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: Space.x16),
            TendButton(
              label: 'Add',
              tone: TendButtonTone.ink,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// "I did it on another day": opens the calendar of past days (UX 3.2,
/// LogDay.dc.html). Logging counts for the period that day falls in (FP1),
/// so today's is untouched.
Future<void> logEarlier(BuildContext context, ItemView view) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LogDayScreen(itemId: view.item.id),
      ),
    );

/// Pause (UX 3.2, PauseSheet.dc.html): until a day or until the person
/// resumes. No confirmation screen: it pauses and offers Undo. Either kind
/// can be ended early with Resume (L4: an end only moves earlier).
Future<void> pauseFlow(BuildContext context, Item item) async {
  final c = TendScope.read(context);
  final result = await showTendSheet<_PauseChoice>(
    context,
    builder: (_) => _PauseSheet(item: item, today: c.today),
  );
  if (result == null || !context.mounted) return;
  final today = c.today;
  final backOn = result.backOn;
  // The sheet offers the day it is back; the pause ends the day before,
  // since a pause covers its last day (QS29).
  await c.pause(item, until: backOn?.addDays(-1));
  if (!context.mounted) return;
  showUndo(
    context,
    backOn == null
        ? '${item.name} paused'
        : '${item.name} paused until ${formatDate(backOn, today)}',
    () => c.resume(item),
  );
}

/// The pause sheet's quick "back on" days: the start of next week, of the
/// week after, and of the first week of next month, on the person's week
/// start (T2, QS53).
List<LocalDate> pauseBackOnDates(LocalDate today, WeekGrid grid) {
  LocalDate nextWeek(LocalDate d) => grid.weekOf(d).$2.addDays(1);
  final a = nextWeek(today);
  final b = nextWeek(a);
  var c = today.firstOfMonth.addMonths(1);
  while (grid.weekOf(c).$1 != c) {
    c = c.addDays(1);
  }
  return [a, b, if (c != a && c != b) c];
}

class _PauseChoice {
  const _PauseChoice(this.backOn);

  /// The first day it is back on Today; null for "until I resume".
  final LocalDate? backOn;
}

class _PauseSheet extends StatefulWidget {
  const _PauseSheet({required this.item, required this.today});
  final Item item;
  final LocalDate today;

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

/// Why a past day could not be logged, in words fit to show (UX spec 3.6).
String notLoggableText(NotLoggable reason) => switch (reason) {
  NotLoggable.future => 'That day hasn’t come yet.',
  NotLoggable.beforeStart => 'That day is before this started.',
  NotLoggable.notDue => 'It wasn’t due that day.',
  NotLoggable.other => 'Couldn’t log that day.',
};
