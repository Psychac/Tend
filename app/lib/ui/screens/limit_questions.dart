import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'amount_sheet.dart';

/// "Coffee: none yesterday?" (AV5): asked once, the day after a limit's day,
/// week or month with nothing logged. Left alone, it goes away by itself.
class LimitQuestions extends StatelessWidget {
  const LimitQuestions({super.key, required this.views});
  final List<ItemView> views;

  /// Some was had: how much, for a day; for longer, on which day first.
  Future<void> _some(BuildContext context, ItemView view) async {
    if (limitPeriodOf(view) != null) return logEarlier(context, view);
    final c = TendScope.read(context);
    final day = limitQuestionOf(view)!.occurrence.periodEnd!;
    final amount = await askAmount(context, view);
    if (amount == null || amount <= 0 || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final entry = await c.markDoneOn(view, day, amount: amount);
    if (entry == null) return;
    messenger.sayUndo(
      c.settings,
      'Logged ${view.item.name} for ${formatDate(day, c.today)}',
      () => c.undo(entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return TendCard(
      padding: const EdgeInsets.fromLTRB(
        Space.x16,
        Space.x12,
        Space.x16,
        Space.x8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final v in views)
            // The answers go under the question when they do not fit.
            Wrap(
              key: ValueKey('ask-${v.item.id}'),
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.x12,
              runSpacing: Space.x4,
              children: [
                Text(limitQuestion(v), style: t.chip),
                Wrap(
                  spacing: Space.x8,
                  children: [
                    TendChip(
                      key: ValueKey('ask-none-${v.item.id}'),
                      label: 'None',
                      onTap: () => sayNoneWithUndo(
                        context,
                        v,
                        limitQuestionOf(v)!.occurrence.key,
                        past: true,
                      ),
                    ),
                    TendChip(
                      key: ValueKey('ask-some-${v.item.id}'),
                      label: 'I had some',
                      onTap: () => _some(context, v),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
