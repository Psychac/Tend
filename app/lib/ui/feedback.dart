import '../social/app_social.dart';

import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import 'counting.dart';
import 'kit.dart';
import 'log_day_screen.dart';
import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// Shows a short message with Undo for about 5 seconds. Undo, never confirm.
void showUndo(
  BuildContext context,
  String message,
  Future<void> Function() undo,
) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 5),
      action: SnackBarAction(label: 'Undo', onPressed: undo),
    ),
  );
}

/// One tap done. Count items add one. Shows the undo toast.
Future<void> doneWithUndo(
  BuildContext context,
  ItemView view, {
  String? slot,
}) async {
  final c = TendScope.of(context);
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
  final after = c.viewFor(view.item);
  if (after.isDue) return '${view.item.name}: ${statusLine(after)}';
  return 'Done: ${view.item.name}';
}

Future<void> skipWithUndo(BuildContext context, ItemView view) async {
  final c = TendScope.of(context);
  final entry = await c.skip(view);
  if (entry == null || !context.mounted) return;
  showUndo(context, 'Skipped ${view.item.name}', () => c.undo(entry));
}

/// Asks how many, for a counted item. Returns null if dismissed. With [left],
/// what a partly done day still needs, it asks how many more and has that
/// filled in.
Future<num?> askAmount(BuildContext context, ItemView view, {num? left}) =>
    showModalBottomSheet<num>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AmountSheet(
        unit: unitOf(view),
        wholeOnly: countedTrack(view)?.measurement.type == MeasureType.count,
        left: left,
      ),
    );

/// The largest amount one entry may add (N2): far above any real count,
/// low enough to catch a slip of the keyboard.
const maxAmount = 100000;

/// What is wrong with [text] as an amount, or null when it is fine.
String? amountProblem(String text, {required bool wholeOnly}) {
  final v = num.tryParse(text.trim().replaceAll(',', '.'));
  if (v == null || v.isNaN || v.isInfinite) return 'Type a number, like 2';
  if (v <= 0) return 'It needs to be more than 0';
  if (wholeOnly && v != v.roundToDouble()) return 'Whole numbers only';
  if (v > maxAmount) return 'That’s more than $maxAmount';
  return null;
}

class AmountSheet extends StatefulWidget {
  const AmountSheet({
    super.key,
    required this.unit,
    this.wholeOnly = false,
    this.left,
  });
  final String unit;

  /// How many more would finish the day, filled in to start with.
  final num? left;

  /// Counts take whole numbers ("times"); amounts like litres may be decimal.
  final bool wholeOnly;

  @override
  State<AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<AmountSheet> {
  late final _controller = _filledIn(widget.left);
  String? _problem;

  /// Selected, so typing replaces it.
  static TextEditingController _filledIn(num? n) {
    if (n == null) return TextEditingController();
    final text = n == n.roundToDouble() ? '${n.round()}' : '$n';
    return TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      ),
    );
  }

  void _submit() {
    final text = _controller.text;
    final problem = amountProblem(text, wholeOnly: widget.wholeOnly);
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
            Text(
              'How many ${widget.left == null ? '' : 'more '}${widget.unit}?',
              style: context.type.title2,
            ),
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

DateTime _asDateTime(LocalDate d) => DateTime(d.year, d.month, d.day);

LocalDate _asLocalDate(DateTime d) => LocalDate(d.year, d.month, d.day);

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
  await c.pause(item, until: result.until);
  if (!context.mounted) return;
  showUndo(
    context,
    result.until == null
        ? '${item.name} paused'
        : '${item.name} paused until ${formatDate(result.until!, today)}',
    () => c.resume(item),
  );
}

class _PauseChoice {
  const _PauseChoice(this.until);
  final LocalDate? until;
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
  late final List<LocalDate> _quick = _quickDates(widget.today);
  late LocalDate _end = _quick[1];

  /// Next Monday, the Monday after, and the first Monday of next month.
  static List<LocalDate> _quickDates(LocalDate today) {
    LocalDate nextMonday(LocalDate from) {
      var d = from.addDays(1);
      while (d.weekday0 != 1) {
        d = d.addDays(1);
      }
      return d;
    }

    final a = nextMonday(today);
    final b = a.addDays(7);
    final firstOfNext = today.month == 12
        ? LocalDate(today.year + 1, 1, 1)
        : LocalDate(today.year, today.month + 1, 1);
    var c = firstOfNext;
    while (c.weekday0 != 1) {
      c = c.addDays(1);
    }
    return [a, b, if (c != a && c != b) c];
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      helpText: 'Back on',
      initialDate: _asDateTime(widget.today.addDays(7)),
      firstDate: _asDateTime(widget.today),
      lastDate: _asDateTime(widget.today.addDays(365)),
    );
    if (picked == null || !mounted) return;
    setState(() => _end = _asLocalDate(picked));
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
          style: t.subhead.copyWith(fontSize: 14),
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
