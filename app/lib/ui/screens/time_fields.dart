import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// What time of day something is (UX spec 3.5): parts of the day, or exact
/// times, typed. Parts and times replace each other.
class TimeFields extends StatelessWidget {
  const TimeFields({
    super.key,
    required this.slots,
    required this.many,
    required this.onChanged,
    this.anytime = true,
    this.between,
  });
  final List<String> slots;

  /// Whether several a day are allowed.
  final bool many;
  final ValueChanged<List<String>> onChanged;

  /// Whether "Anytime" is what no slots means (and not a cue).
  final bool anytime;

  /// Shown between the parts and the exact times.
  final Widget? between;

  void _pick(BuildContext context, String? part) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    final parts = slots.where(isDayPart).toList();
    if (part == null) {
      onChanged(const []);
    } else if (parts.contains(part)) {
      onChanged([...parts]..remove(part));
    } else {
      onChanged(
        normalizeSlots([
          if (many) ...parts,
          part,
        ], TendScope.read(context).settings),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          many ? 'Part of the day, one or more' : 'Part of the day',
          style: t.subhead,
        ),
        const SizedBox(height: Space.x8),
        Wrap(
          spacing: Space.x8,
          runSpacing: Space.x8,
          children: [
            TendChip(
              key: const ValueKey('slot-anytime'),
              label: 'Anytime',
              selected: anytime && slots.isEmpty,
              onTap: () => _pick(context, null),
            ),
            for (final part in dayParts)
              TendChip(
                key: ValueKey('slot-$part'),
                label: slotLabel(part),
                selected: slots.contains(part),
                onTap: () => _pick(context, part),
              ),
          ],
        ),
        const SizedBox(height: Space.x16),
        if (between case final between?) ...[
          between,
          const SizedBox(height: Space.x16),
        ],
        Text(
          many ? 'Or at an exact time, one or more' : 'Or at an exact time',
          style: t.subhead,
        ),
        const SizedBox(height: Space.x8),
        ClockFields(
          keyPrefix: 'time',
          times: slots.where(isTimeSlot).toList(),
          many: many,
          onChanged: (times) => onChanged(
            normalizeSlots(times, TendScope.read(context).settings),
          ),
        ),
      ],
    );
  }
}

/// Times to type: "710", "7:10" and "9pm" all work. What is not a time yet
/// stays in its box and sets nothing.
class ClockFields extends StatefulWidget {
  const ClockFields({
    super.key,
    required this.keyPrefix,
    required this.times,
    required this.onChanged,
    this.many = false,
    this.removable = true,
  });
  final String keyPrefix;
  final List<String> times;
  final ValueChanged<List<String>> onChanged;
  final bool many;

  /// Whether the last one can be taken away, for no time at all.
  final bool removable;

  @override
  State<ClockFields> createState() => _ClockFieldsState();
}

class _ClockFieldsState extends State<ClockFields> {
  var _fields = <TextEditingController>[];
  var _loaded = false;

  /// The times typed so far, in the order of the boxes.
  List<String> get _typed => [for (final f in _fields) ?readClock(f.text)];

  void _load() {
    final old = _fields;
    final h24 = context.clock24;
    _fields = [
      for (final time in widget.times)
        TextEditingController(text: slotLabel(time, h24: h24)),
      if (widget.times.isEmpty) TextEditingController(),
    ];
    // The boxes still on screen let go of theirs first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final f in old) {
        f.dispose();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  @override
  void didUpdateWidget(ClockFields old) {
    super.didUpdateWidget(old);
    // Changed from elsewhere (a part of the day was picked): start again.
    final typed = _typed.toSet();
    if (typed.length != widget.times.length ||
        !typed.containsAll(widget.times)) {
      _load();
    }
  }

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  void _say() {
    setState(() {});
    final typed = _typed;
    final was = widget.times.toSet();
    if (typed.toSet().length == was.length && was.containsAll(typed)) return;
    widget.onChanged(typed);
  }

  void _remove(int i) {
    final gone = _fields[i];
    _fields = [..._fields]..removeAt(i);
    if (_fields.isEmpty) _fields = [TextEditingController()];
    WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
    _say();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final h24 = context.clock24;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, field) in _fields.indexed) ...[
          if (i > 0) const SizedBox(height: Space.x8),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: ValueKey('${widget.keyPrefix}-$i'),
                  controller: field,
                  textAlign: TextAlign.center,
                  style: t.title3,
                  textInputAction: TextInputAction.done,
                  // The number keyboard has no letters for "9pm".
                  keyboardType: h24
                      ? TextInputType.datetime
                      : TextInputType.text,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: Space.x8,
                      vertical: Space.x12,
                    ),
                    enabledBorder: fieldOutline(colors.circle),
                    focusedBorder: fieldOutline(colors.ink),
                  ),
                  onChanged: (_) => _say(),
                ),
              ),
              const SizedBox(width: Space.x12),
              Expanded(
                flex: 4,
                child: Text(switch (readClock(field.text)) {
                  null => h24 ? 'Like 7:10 or 21:30' : 'Like 7:10 or 9pm',
                  final time => slotLabel(time, h24: h24),
                }, style: t.subhead),
              ),
              if (widget.removable &&
                  (_fields.length > 1 || field.text.isNotEmpty))
                IconButton(
                  key: ValueKey('${widget.keyPrefix}-remove-$i'),
                  tooltip: 'Remove this time',
                  onPressed: () => _remove(i),
                  icon: LineIcon.ui(
                    UiIcon.close,
                    size: 18,
                    color: colors.inkSecondary,
                  ),
                ),
            ],
          ),
        ],
        if (widget.many && readClock(_fields.last.text) != null) ...[
          const SizedBox(height: Space.x8),
          TextButton.icon(
            key: ValueKey('${widget.keyPrefix}-add'),
            onPressed: () =>
                setState(() => _fields = [..._fields, TextEditingController()]),
            icon: const LineIcon.ui(UiIcon.add, size: 18, strokeWidth: 2.6),
            label: const Text('Add another time'),
          ),
        ],
      ],
    );
  }
}
