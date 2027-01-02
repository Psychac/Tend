import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'primitives.dart';
import 'tokens.dart';

/// The shared pieces of the redesign (UX spec 8, docs/design/screens). Each
/// names the design file it follows. Screens are built from these and the
/// tokens, never from raw values.

// ───────────────────────────── Cards ─────────────────────────────

/// A white card on paper: radius 20, padding 16. Groups rows and fields.
class TendCard extends StatelessWidget {
  const TendCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.x16),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? context.colors.card,
      borderRadius: Corner.radius(Corner.lg),
    ),
    child: child,
  );
}

/// An item's icon on its colour: a 10% tint with the icon in the colour, or,
/// when [filled] (a done tile), white at 20% with a white icon.
class IconSquare extends StatelessWidget {
  const IconSquare({
    super.key,
    required this.iconKey,
    required this.colourKey,
    this.size = Dim.iconSquare,
    this.filled = false,
  });

  final String iconKey;
  final String colourKey;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final look = context.itemLook(colourKey);
    return AnimatedContainer(
      duration: reduceMotion(context) ? Duration.zero : Fade.fill,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled
            ? context.colors.onItem.withValues(alpha: 0.2)
            : look.tint,
        borderRadius: Corner.radius(Corner.sm),
      ),
      alignment: Alignment.center,
      child: LineIcon(
        iconKey,
        size: size * 20 / 36,
        color: filled ? context.colors.onItem : look.line,
      ),
    );
  }
}

/// A thin progress bar (tiles 4 px, sheets 6 px).
class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.trackColor,
    this.height = 4,
  });

  final double value;
  final Color color;
  final Color? trackColor;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: trackColor ?? context.colors.track),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(end: value.clamp(0.0, 1.0)),
            duration: reduceMotion(context) ? Duration.zero : Fade.progress,
            curve: Curves.easeOut,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              child: ColoredBox(color: color),
            ),
          ),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Today ─────────────────────────────

/// A Today tile (TodayRefined.dc.html): 124 tall, radius 20, white until
/// done, then filled with the item's colour. Tap scales to 96%; done fills
/// in 250 ms and pops the tick.
class ItemTile extends StatelessWidget {
  const ItemTile({
    super.key,
    required this.name,
    required this.iconKey,
    required this.colourKey,
    required this.meta,
    required this.done,
    required this.semanticLabel,
    this.progress,
    this.badge,
    this.onTap,
    this.onLongPress,
    this.minHeight = Dim.tile,
    this.iconSize = Dim.iconSquare,
    this.selected,
  });

  final String name;
  final String iconKey;
  final String colourKey;

  /// At least this tall (124 on Today); grows with large text.
  final double minHeight;
  final double iconSize;

  /// Set on a tile picked from a set (the first-run presets): read as
  /// selected or not.
  final bool? selected;

  /// The line under the name ("Every day", "3 of 8 glasses", "Done").
  final String meta;
  final bool done;

  /// For counted items: how far along, 0 to 1. Shows a bar.
  final double? progress;

  /// Drawn where the tick would be: the other person's face on a Together
  /// tile (UX 3.1).
  final Widget? badge;

  /// What a tap does, read by screen readers ("Mark done: Vitamins").
  final String semanticLabel;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final look = context.itemLook(colourKey);
    final fill = reduceMotion(context) ? Duration.zero : Fade.fill;
    final fg = done ? c.onItem : c.ink;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      pressedScale: Fade.pressScale,
      haptic: true,
      selected: selected,
      semanticLabel: semanticLabel,
      child: AnimatedContainer(
        duration: fill,
        curve: Curves.easeOut,
        constraints: BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.all(Space.x16),
        decoration: BoxDecoration(
          color: done ? look.fill : c.card,
          borderRadius: Corner.radius(Corner.lg),
        ),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconSquare(
                    iconKey: iconKey,
                    colourKey: colourKey,
                    size: iconSize,
                    filled: done,
                  ),
                  badge ?? TickMark(done: done, colour: look.fill),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.callout.copyWith(color: fg),
                  ),
                  if (progress != null) ...[
                    const SizedBox(height: Space.x8),
                    ProgressBar(
                      value: progress!,
                      color: done ? c.onItem : look.line,
                      trackColor: done
                          ? c.onItem.withValues(alpha: 0.3)
                          : c.track,
                    ),
                  ],
                  const SizedBox(height: Space.x8),
                  Text(
                    meta,
                    // Wraps rather than hide its end, which is often the
                    // part that matters ("Waiting since 6 Dec").
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: t.subhead.copyWith(
                      color: done ? c.onItem.withValues(alpha: 0.9) : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round tick on a tile: an empty ring, or white with the item's colour
/// tick when done. Pops with a slight overshoot.
class TickMark extends StatelessWidget {
  const TickMark({super.key, required this.done, required this.colour});
  final bool done;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduce = reduceMotion(context);
    return AnimatedScale(
      scale: done ? 1.1 : 1,
      duration: reduce ? Duration.zero : Fade.pop,
      curve: Fade.overshoot,
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : Fade.standard,
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: done ? c.onItem : Colors.transparent,
          border: Border.all(color: done ? c.onItem : c.control, width: 2),
        ),
        alignment: Alignment.center,
        child: done
            ? LineIcon.ui(
                UiIcon.tick,
                size: 14,
                color: colour,
                strokeWidth: 3.2,
              )
            : null,
      ),
    );
  }
}

/// Two tiles per row, [gap] apart (12 unless given).
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.gap = Space.inGroup});
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < children.length; i += 2) ...[
        if (i > 0) SizedBox(height: gap),
        // A pair shares one height, the taller of the two.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: children[i]),
              SizedBox(width: gap),
              Expanded(
                child: i + 1 < children.length
                    ? children[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

/// A group's name and a note on the right ("2 left", "All done").
class GroupHeader extends StatelessWidget {
  const GroupHeader({super.key, required this.name, this.note});
  final String name;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 24),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(name, style: t.headline),
            ),
          ),
          if (note != null && note!.isNotEmpty) Text(note!, style: t.subhead),
        ],
      ),
    );
  }
}

/// A finished group, folded to one row ("Morning · 3 done · Show").
class FoldedGroup extends StatelessWidget {
  const FoldedGroup({
    super.key,
    required this.name,
    required this.doneLine,
    required this.onTap,
  });

  final String name;
  final String doneLine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return Pressable(
      onTap: onTap,
      pressedScale: 0.98,
      semanticLabel: '$name, $doneLine',
      child: Container(
        height: Dim.folded,
        padding: const EdgeInsets.symmetric(horizontal: Space.x16),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: Corner.radius(Corner.lg),
        ),
        child: ExcludeSemantics(
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.ink),
                alignment: Alignment.center,
                child: LineIcon.ui(
                  UiIcon.tick,
                  size: 14,
                  color: c.onInk,
                  strokeWidth: 3.2,
                ),
              ),
              const SizedBox(width: Space.x12),
              Expanded(child: Text(name, style: t.callout)),
              Text(doneLine, style: t.subhead),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ring at the top of Today: done out of total, in the accent.
class DayRing extends StatelessWidget {
  const DayRing({super.key, required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final value = total == 0 ? 0.0 : done / total;
    return Semantics(
      label: '$done of $total done',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: Dim.ring,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value),
          duration: reduceMotion(context) ? Duration.zero : Fade.ring,
          curve: Fade.overshoot,
          builder: (_, v, child) => CustomPaint(
            painter: _RingPainter(v, c.hairline, c.accent),
            child: child,
          ),
          child: Center(
            child: Text.rich(
              TextSpan(
                text: '$done',
                style: t.title3,
                children: [TextSpan(text: '/$total', style: t.subhead)],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.track, this.color);
  final double value;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 8.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2 + 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (value > 0) {
      canvas.drawArc(
        r,
        -math.pi / 2,
        math.pi * 2 * value.clamp(0.0, 1.0),
        false,
        p..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

// ───────────────────────────── Sheets ─────────────────────────────

/// Opens a bottom sheet in the redesign style (TodayActions.dc.html): white,
/// top corners 28, a handle, padding 8 20 28, scrolls if tall.
Future<T?> showTendSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  showDragHandle: false,
  useSafeArea: true,
  builder: (context) => TendSheet(child: builder(context)),
);

/// The body of a bottom sheet: handle, then [child], clear of the keyboard.
class TendSheet extends StatelessWidget {
  const TendSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x8,
            Space.margin,
            Space.x24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.control,
                    borderRadius: BorderRadius.circular(Corner.tick),
                  ),
                ),
              ),
              const SizedBox(height: Space.x16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// The top of an item's sheet: its icon square, name and one line.
class SheetHeader extends StatelessWidget {
  const SheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.iconKey,
    this.colourKey,
  });

  final String title;
  final String? subtitle;
  final String? iconKey;
  final String? colourKey;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Row(
      children: [
        if (iconKey != null && colourKey != null) ...[
          IconSquare(
            iconKey: iconKey!,
            colourKey: colourKey!,
            size: Dim.iconSquareLarge,
          ),
          const SizedBox(width: Space.x12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text(title, style: t.title3)),
              if (subtitle != null) ...[
                const SizedBox(height: Space.x2),
                Text(subtitle!, style: t.subhead),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A − number + stepper. At [StepSize.large] (TodayActions.dc.html): white
/// 52 px buttons on a field card, a big number and its [unitLine] between
/// them, filling the row. Smaller sizes sit inline: the buttons and the
/// number in a fixed-width box, as wide as they need. [keyPrefix] keys the
/// parts `prefix-less`, `prefix-value` and `prefix-more`.
class CountStepper extends StatelessWidget {
  const CountStepper({
    super.key,
    required this.value,
    this.unitLine,
    required this.onMinus,
    required this.onPlus,
    this.size = StepSize.large,
    this.fill,
    this.lessLabel = 'One less',
    this.moreLabel = 'One more',
    this.keyPrefix,
  });

  final String value;
  final String? unitLine;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final StepSize size;

  /// Behind the signs; the card colour when null.
  final Color? fill;
  final String lessLabel;
  final String moreLabel;
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    Key? key(String part) =>
        keyPrefix == null ? null : ValueKey('$keyPrefix-$part');
    Widget button(String text, String label, VoidCallback? onTap, Key? k) =>
        StepButton(
          key: k,
          text: text,
          label: label,
          onTap: onTap,
          size: size,
          fill: fill,
        );
    final less = button('−', lessLabel, onMinus, key('less'));
    final more = button('+', moreLabel, onPlus, key('more'));
    final said = unitLine == null ? value : '$value $unitLine';
    if (size != StepSize.large) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          less,
          Semantics(
            liveRegion: true,
            label: said,
            excludeSemantics: true,
            child: SizedBox(
              width: Dim.stepValue,
              child: Text(
                value,
                key: key('value'),
                textAlign: TextAlign.center,
                style: size == StepSize.medium ? t.largeTitle : t.title3,
              ),
            ),
          ),
          more,
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        less,
        Expanded(
          child: Semantics(
            liveRegion: true,
            label: said,
            excludeSemantics: true,
            child: Column(
              key: key('value'),
              children: [
                RollingText(value, style: t.numeralLarge),
                if (unitLine != null)
                  Text(
                    unitLine!,
                    style: t.subhead.weight(FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ),
        ),
        more,
      ],
    );
  }
}

/// How big a step button is: [large] beside a count (on a field card),
/// [medium] in a sheet, [small] in a row (the smallest tap target).
enum StepSize { small, medium, large }

/// A − or + button that moves a number by one step. Faded and inert when
/// [onTap] is null.
class StepButton extends StatelessWidget {
  const StepButton({
    super.key,
    required this.text,
    required this.label,
    this.onTap,
    this.size = StepSize.large,
    this.fill,
  });

  final String text;

  /// What a screen reader says ("One more").
  final String label;
  final VoidCallback? onTap;
  final StepSize size;

  /// Behind the sign; the card colour when null.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final (side, corner, style) = switch (size) {
      StepSize.large => (Dim.stepper, Corner.md, t.title1),
      StepSize.medium => (Space.x48, Corner.md, t.title2),
      StepSize.small => (Space.hit, Corner.sm, t.title3),
    };
    final tap = onTap;
    return Opacity(
      opacity: tap == null ? 0.4 : 1,
      child: Pressable(
        onTap: tap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                tap();
              },
        pressedScale: 0.92,
        semanticLabel: label,
        child: Container(
          width: side,
          height: side,
          decoration: BoxDecoration(
            color: fill ?? context.colors.card,
            borderRadius: Corner.radius(corner),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(child: Text(text, style: style)),
        ),
      ),
    );
  }
}

/// A tappable word in the sentence that builds an item ("every day"):
/// tinted, with a dotted underline, and a stronger tint while its picker
/// is [open].
class SentenceWord extends StatelessWidget {
  const SentenceWord({
    super.key,
    required this.text,
    required this.open,
    required this.onTap,
    this.hint,
  });

  final String text;
  final bool open;
  final VoidCallback onTap;

  /// What the word picks, said before it ("How often").
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final said = hint == null ? text : '$hint: $text';
    return Pressable(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      pressedScale: 0.97,
      semanticLabel: '$said, ${open ? 'open' : 'tap to change'}',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: Fade.state,
          padding: const EdgeInsets.symmetric(horizontal: Space.x8),
          decoration: BoxDecoration(
            color: open ? colors.accentTintOpen : colors.accentTint,
            borderRadius: BorderRadius.circular(Corner.xs),
          ),
          child: Text(
            text,
            style: context.type.sentence.copyWith(
              color: colors.accentText,
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.dotted,
              decorationColor: colors.accentText,
            ),
          ),
        ),
      ),
    );
  }
}

/// A row in a card or list with a faint line under it, unless it is the
/// [last]. With [onTap] it dims while pressed; a [semanticLabel] stands in
/// for the row's own text.
class CardRow extends StatelessWidget {
  const CardRow({
    super.key,
    required this.child,
    this.last = false,
    this.padding = EdgeInsets.zero,
    this.minHeight = 0,
    this.onTap,
    this.dim = 0.5,
    this.semanticLabel,
  });
  final Widget child;
  final bool last;
  final EdgeInsetsGeometry padding;
  final double minHeight;
  final VoidCallback? onTap;
  final double dim;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: padding,
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(bottom: BorderSide(color: context.colors.rowLine)),
      ),
      child: semanticLabel == null ? child : ExcludeSemantics(child: child),
    );
    if (onTap == null) {
      return semanticLabel == null
          ? row
          : Semantics(label: semanticLabel, child: row);
    }
    return Pressable(
      onTap: onTap,
      pressedScale: 1,
      dim: dim,
      semanticLabel: semanticLabel,
      child: row,
    );
  }
}

/// A row in a sheet's action list: icon, label, a line under it, 52 tall,
/// a faint line below (TodayActions.dc.html).
class SheetRow extends StatelessWidget {
  const SheetRow({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.subtitle,
    this.color,
    this.last = false,
  });

  final String label;
  final String? subtitle;
  final UiIcon? icon;
  final VoidCallback onTap;

  /// For a row that takes something away (Archive): the danger colour.
  final Color? color;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return CardRow(
      onTap: onTap,
      dim: 0.4,
      last: last,
      minHeight: 52,
      padding: const EdgeInsets.symmetric(vertical: Space.x8),
      child: Row(
        children: [
          if (icon != null) ...[
            LineIcon.ui(icon!, size: 22, color: color ?? c.inkSecondary),
            const SizedBox(width: Space.x16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: t.callout.copyWith(color: color)),
                if (subtitle != null) Text(subtitle!, style: t.subhead),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One choice of a few (PauseSheet.dc.html): a white card with a radio dot,
/// a label and a line under it; the picked one has an ink border.
class RadioCard extends StatelessWidget {
  const RadioCard({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return Pressable(
      onTap: onTap,
      pressedScale: 0.98,
      child: Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: AnimatedContainer(
          duration: Fade.state,
          padding: const EdgeInsets.all(Space.x16),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: Corner.radius(Corner.md),
            border: Border.all(color: selected ? c.ink : c.track, width: 2),
          ),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? c.ink : c.dashed,
                    width: 2,
                  ),
                ),
                alignment: Alignment.center,
                child: AnimatedContainer(
                  duration: Fade.state,
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? c.ink : Colors.transparent,
                  ),
                ),
              ),
              const SizedBox(width: Space.x12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: t.headline),
                    if (subtitle != null) ...[
                      const SizedBox(height: Space.x2),
                      Text(subtitle!, style: t.subhead),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Navigation ───────────────────────────

/// The floating add button (TodayRefined.dc.html): 56 px, radius 20, the
/// accent, a soft shadow. Sits 20 from the right edge above the tab bar.
class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: 'Add something',
      child: Pressable(
        key: const ValueKey('add'),
        pressedScale: 0.94,
        minSize: Dim.addButton,
        haptic: true,
        semanticLabel: 'Add something',
        onTap: onTap,
        child: Container(
          width: Dim.addButton,
          height: Dim.addButton,
          decoration: BoxDecoration(
            color: c.accent,
            borderRadius: Corner.radius(Corner.lg),
            boxShadow: floatShadow(c),
          ),
          alignment: Alignment.center,
          child: LineIcon.ui(UiIcon.add, color: c.onAccent, strokeWidth: 2.6),
        ),
      ),
    );
  }
}

/// Places the add button 20 from the right and 16 above the tab bar.
class AddButtonLocation extends FloatingActionButtonLocation {
  const AddButtonLocation();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) {
    final x = g.scaffoldSize.width - g.floatingActionButtonSize.width - 20;
    final bottom = g.contentBottom - Space.x16;
    final snack = g.snackBarSize.height;
    final y =
        bottom -
        g.floatingActionButtonSize.height -
        (snack > 0 ? snack + Space.x12 : 0);
    return Offset(x, y);
  }
}

/// One tab in the bar.
class TabSpec {
  const TabSpec(this.label, this.icon, {this.dot = false});
  final String label;
  final UiIcon icon;

  /// A small accent dot on the icon: something new behind this tab.
  final bool dot;
}

/// The bottom tab bar: paper, a hairline on top, line icons over 11 px
/// labels; the current tab in ink, the others secondary.
class TendTabBar extends StatelessWidget {
  const TendTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
  });

  final List<TabSpec> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.paper,
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: SafeArea(
        top: false,
        // Grows with large text instead of clipping.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Dim.tabBar),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: Pressable(
                    onTap: () => onSelect(i),
                    pressedScale: 0.94,
                    minSize: Dim.tabBar,
                    child: Semantics(
                      selected: i == index,
                      hint: tabs[i].dot ? 'Something new' : null,
                      child: Padding(
                        padding: const EdgeInsets.only(top: Space.x8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                LineIcon.ui(
                                  tabs[i].icon,
                                  color: i == index ? c.ink : c.inkSecondary,
                                ),
                                if (tabs[i].dot)
                                  Positioned(
                                    key: ValueKey('tab-dot-$i'),
                                    top: -1,
                                    right: -3,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: c.accent,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: c.paper,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: Space.x4),
                            // One line, and the same size for every tab:
                            // past 1.4 the longest would not fit a narrow
                            // phone, and the icon is large text's help.
                            MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.4,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  tabs[i].label,
                                  style: t.caption
                                      .weight(
                                        i == index
                                            ? FontWeight.w800
                                            : FontWeight.w700,
                                      )
                                      .copyWith(
                                        letterSpacing: 0,
                                        color: i == index
                                            ? c.ink
                                            : c.inkSecondary,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A text field on the paper: a white box, an ink outline when focused (and
/// when it has text, if [outlineWhenFilled]).
class TendField extends StatelessWidget {
  const TendField({
    super.key,
    required this.controller,
    required this.hint,
    this.label,
    this.keyboardType,
    this.autofocus = false,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
    this.onSubmitted,
    this.maxLength,
    this.textInputAction,
    this.style,
    this.outlineWhenFilled = false,
  });

  final TextEditingController controller;
  final String hint;

  /// Read by screen readers.
  final String? label;
  final TextInputType? keyboardType;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int? maxLength;
  final TextInputAction? textInputAction;

  /// The typed text; title 3 when null.
  final TextStyle? style;
  final bool outlineWhenFilled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: Corner.radius(Corner.md),
      borderSide: BorderSide(color: c, width: 2),
    );
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textCapitalization: textCapitalization,
      maxLength: maxLength,
      textInputAction: textInputAction,
      style: style ?? context.type.title3,
      decoration: InputDecoration(
        hintText: hint,
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        counterText: '',
        filled: true,
        fillColor: colors.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.x16,
          vertical: Space.x16,
        ),
        enabledBorder: border(
          outlineWhenFilled && controller.text.isNotEmpty
              ? colors.ink
              : colors.card,
        ),
        focusedBorder: border(colors.ink),
      ),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    );
  }
}

/// A card with a heading, a line explaining it and, 12 below, each of
/// [children] (a setting's choices, a status and a button).
class ExplainedCard extends StatelessWidget {
  const ExplainedCard({
    super.key,
    required this.title,
    required this.explain,
    this.children = const [],
  });

  final String title;
  final String explain;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return TendCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: t.headline)),
          const SizedBox(height: Space.x2),
          Text(explain, style: t.subhead.copyWith(height: 1.45)),
          for (final child in children) ...[
            const SizedBox(height: Space.x12),
            child,
          ],
        ],
      ),
    );
  }
}

/// A heading and a line beside a switch, read as one control. Clicks on
/// change.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.switchKey,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.headline),
                const SizedBox(height: Space.x2),
                Text(subtitle, style: t.subhead.copyWith(height: 1.45)),
              ],
            ),
          ),
          const SizedBox(width: Space.x12),
          Switch(
            key: switchKey,
            value: value,
            onChanged: (v) {
              HapticFeedback.selectionClick();
              onChanged(v);
            },
          ),
        ],
      ),
    );
  }
}
