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
Future<num?> askAmount(BuildContext context, String unit) =>
    showModalBottomSheet<num>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AmountSheet(unit: unit),
    );

class AmountSheet extends StatefulWidget {
  const AmountSheet({super.key, required this.unit});
  final String unit;

  @override
  State<AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<AmountSheet> {
  final _controller = TextEditingController();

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
              onSubmitted: (v) => Navigator.pop(context, num.tryParse(v)),
            ),
            const SizedBox(height: Space.x16),
            TendButton(
              label: 'Add',
              onPressed: () =>
                  Navigator.pop(context, num.tryParse(_controller.text)),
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
    amount = await askAmount(context, unitOf(view));
    if (amount == null || amount <= 0 || !context.mounted) return;
  }
  final entry = await c.markDoneOn(view, date, amount: amount);
  if (!context.mounted) return;
  if (entry == null) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(content: Text('That day is before this started.')),
      );
    return;
  }
  showUndo(
    context,
    'Logged ${view.item.name} for ${formatDate(date, today)}',
    () => c.undo(entry),
  );
}

/// Pause: until the person resumes, or until a day. A pause that has an end
/// date cannot be ended early (spec L4: its end is set once).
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
              subtitle: 'Ends by itself; it can’t be ended early',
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
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text('Paused ${item.name} until ${formatDate(until, today)}'),
        duration: const Duration(seconds: 5),
      ),
    );
}
