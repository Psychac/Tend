import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import 'counting.dart';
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
  showUndo(context, _doneMessage(c, view), () => c.undo(entry));
}

String _doneMessage(TendController c, ItemView view) {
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

/// Asks how many, for a counted item. Returns null if dismissed.
Future<num?> askAmount(BuildContext context, ItemView view) =>
    showModalBottomSheet<num>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AmountSheet(
        unit: unitOf(view),
        wholeOnly: countedTrack(view)?.measurement.type == MeasureType.count,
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
  const AmountSheet({super.key, required this.unit, this.wholeOnly = false});
  final String unit;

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

/// "I did it yesterday": asks for a day, then logs the item as done for the
/// period that day falls in (FP1), so today's is untouched. Offers undo.
Future<void> logEarlier(BuildContext context, ItemView view) async {
  final c = TendScope.of(context);
  final today = c.today;
  final picked = await showDatePicker(
    context: context,
    helpText: 'Which day?',
    initialDate: _asDateTime(today.addDays(-1)),
    firstDate: _asDateTime(today.addDays(-60)),
    lastDate: _asDateTime(today),
  );
  if (picked == null || !context.mounted) return;
  final date = _asLocalDate(picked);

  num? amount;
  if (countedTrack(view) != null) {
    amount = await askAmount(context, view);
    if (amount == null || amount <= 0 || !context.mounted) return;
  }
  final entry = await c.markDoneOn(view, date, amount: amount);
  if (!context.mounted) return;
  if (entry == null) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(c.whyNotLoggedOn(view, date))),
      );
    return;
  }
  showUndo(
    context,
    'Logged ${view.item.name} for ${formatDate(date, today)}',
    () => c.undo(entry),
  );
}

/// Pause: until the person resumes, or until a day. Either can be ended
/// early with Resume (spec L4: an end only moves earlier).
Future<void> pauseFlow(BuildContext context, Item item) async {
  final c = TendScope.of(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.x8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x4,
                Space.margin,
                Space.x8,
              ),
              child: Text('Pause ${item.name}', style: ctx.type.title2),
            ),
            ActionRow(
              key: const ValueKey('pause-open'),
              icon: Icons.pause_outlined,
              title: 'Until I resume',
              onTap: () => Navigator.pop(ctx, 'open'),
            ),
            ActionRow(
              key: const ValueKey('pause-until'),
              icon: Icons.event_outlined,
              title: 'Until a day',
              subtitle: 'Ends by itself, or resume sooner',
              onTap: () => Navigator.pop(ctx, 'until'),
            ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  final today = c.today;
  if (choice == 'open') {
    await c.pause(item);
    if (context.mounted) {
      showUndo(context, 'Paused ${item.name}', () => c.resume(item));
    }
    return;
  }
  final picked = await showDatePicker(
    context: context,
    helpText: 'Pause until',
    initialDate: _asDateTime(today.addDays(7)),
    firstDate: _asDateTime(today),
    lastDate: _asDateTime(today.addDays(365)),
  );
  if (picked == null || !context.mounted) return;
  final until = _asLocalDate(picked);
  await c.pause(item, until: until);
  if (!context.mounted) return;
  showUndo(
    context,
    'Paused ${item.name} until ${formatDate(until, today)}',
    () => c.resume(item),
  );
}
