import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// Asks how many, for a counted item. Returns null if dismissed. With [left],
/// what a partly done day still needs, it asks how many more and has that
/// filled in.
Future<num?> askAmount(BuildContext context, ItemView view, {num? left}) =>
    showModalBottomSheet<num>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AmountSheet(
        unit: unitWord(view),
        wholeOnly: countedTrack(view)?.measurement.type == MeasureType.count,
        max: amountLimit(context, view),
        left: left,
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

class AmountSheet extends StatefulWidget {
  const AmountSheet({
    super.key,
    required this.unit,
    this.wholeOnly = false,
    this.max,
    this.left,
  });
  final String unit;

  /// How many more would finish the day, filled in to start with.
  final num? left;

  /// The most one entry may add, or null for no limit.
  final num? max;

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
    final text = formatAmount(n);
    return TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      ),
    );
  }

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
