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

/// What the circle on a row is for.
enum CircleKind {
  /// An empty ring: one tap is Done.
  open,

  /// Filled with a tick: a tap takes it back.
  done,

  /// A ring with a plus, filling as it counts up.
  count,
}

/// A row on Today (Main.dc.html): full width, the icon, the name and one
/// line. The row opens the thing; only the circle at its end finishes it.
class ItemRow extends StatelessWidget {
  const ItemRow({
    super.key,
    required this.name,
    required this.iconKey,
    required this.colourKey,
    required this.line,
    required this.onOpen,
    this.circle,
    this.circleLabel,
    this.onCircle,
    this.progress,
    this.badge,
    this.end,
    this.dim = false,
    this.first = false,
  });

  final String name;
  final String iconKey;
  final String colourKey;
  final String line;
  final VoidCallback onOpen;

  /// Null for a row with nothing to finish.
  final CircleKind? circle;

  /// What the circle does, for screen readers ("Mark done: Vitamins").
  final String? circleLabel;
  final VoidCallback? onCircle;

  /// How far a count is, 0 to 1.
  final double? progress;

  /// The other person's face, beside the circle.
  final Widget? badge;

  /// A few words at the end of the row, for one with no circle.
  final String? end;

  /// For something paused or archived.
  final bool dim;

  /// The first of its section has no line above it.
  final bool first;

  bool get done => circle == CircleKind.done;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return ColoredBox(
      color: c.card,
      child: Stack(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Pressable(
                    onTap: onOpen,
                    onLongPress: onOpen,
                    pressedScale: 1,
                    dim: 0.4,
                    minSize: Dim.row,
                    semanticLabel: [name, line, ?end].join('. '),
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          Space.margin,
                          Space.x8,
                          circle == null ? Space.margin : Space.x8,
                          Space.x8,
                        ),
                        child: Row(
                          children: [
                            Opacity(
                              opacity: done || dim ? 0.55 : 1,
                              child: IconSquare(
                                iconKey: iconKey,
                                colourKey: colourKey,
                                size: Dim.rowIcon,
                              ),
                            ),
                            const SizedBox(
                              width: Dim.rowText - Dim.rowIcon - Space.margin,
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    name,
                                    style: done || dim
                                        ? t.rowName
                                              .weight(FontWeight.w600)
                                              .copyWith(color: c.inkSecondary)
                                        : t.rowName,
                                  ),
                                  Text(line, style: t.subhead),
                                ],
                              ),
                            ),
                            if (badge != null) ...[
                              const SizedBox(width: Space.x8),
                              badge!,
                            ],
                            if (end != null) _RowEnd(end!, quiet: dim),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (circle != null)
                  SizedBox(
                    width: Dim.circleHit,
                    child: Pressable(
                      onTap: onCircle,
                      haptic: true,
                      pressedScale: 0.9,
                      semanticLabel: circleLabel,
                      child: Center(
                        child: DoneCircle(kind: circle!, progress: progress),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (!first)
            Positioned(
              left: Dim.rowText,
              right: 0,
              top: 0,
              height: 1,
              child: ColoredBox(color: c.rowLine),
            ),
        ],
      ),
    );
  }
}

/// The few words at the end of a row, kept to a part of it so the name
/// always has room.
class _RowEnd extends StatelessWidget {
  const _RowEnd(this.text, {this.quiet = true});
  final String text;
  final bool quiet;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * 0.34,
    ),
    padding: const EdgeInsets.only(left: Space.x12),
    child: Text(
      text,
      textAlign: TextAlign.right,
      style: quiet
          ? context.type.subhead
          : context.type.subhead
                .weight(FontWeight.w700)
                .copyWith(color: context.colors.ink),
    ),
  );
}

/// A row that goes somewhere (Buttons.dc.html): an icon, a name, a line under
/// it or a few words at its end, and an arrow.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.arrow = true,
    this.first = false,
    this.room = 0,
  });

  final UiIcon icon;
  final String title;
  final String? subtitle;

  /// What is chosen now: "Monday".
  final String? value;

  /// Null for a row that only says something.
  final VoidCallback? onTap;

  /// Off for a row that does its thing at once.
  final bool arrow;
  final bool first;

  /// Kept clear at the end, for what is laid over it.
  final double room;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x8,
        Space.x16,
        Space.x8,
      ),
      child: Row(
        children: [
          SizedBox(
            width: Dim.rowIcon,
            child: Center(child: LineIcon.ui(icon, size: 22, color: c.ink)),
          ),
          const SizedBox(width: Dim.rowText - Dim.rowIcon - Space.margin),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, style: t.rowName),
                if (subtitle != null) Text(subtitle!, style: t.subhead),
              ],
            ),
          ),
          if (value != null) _RowEnd(value!),
          if (room > 0) SizedBox(width: room),
          if (onTap != null && arrow) ...[
            const SizedBox(width: Space.x8),
            LineIcon.ui(UiIcon.chevron, size: 20, color: c.inkSecondary),
          ],
        ],
      ),
    );
    return ColoredBox(
      color: c.card,
      child: Stack(
        children: [
          onTap == null
              ? ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Dim.row),
                  child: Semantics(container: true, child: row),
                )
              : Pressable(
                  onTap: onTap,
                  pressedScale: 1,
                  dim: 0.4,
                  minSize: Dim.row,
                  semanticLabel: [title, ?value, ?subtitle].join('. '),
                  child: ExcludeSemantics(child: row),
                ),
          if (!first)
            Positioned(
              left: Dim.rowText,
              right: 0,
              top: 0,
              height: 1,
              child: ColoredBox(color: c.rowLine),
            ),
        ],
      ),
    );
  }
}

/// The circle that finishes something: an empty ring, a filled one with a
/// tick, or a plus in a ring that fills as it counts.
class DoneCircle extends StatelessWidget {
  const DoneCircle({super.key, required this.kind, this.progress});
  final CircleKind kind;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduce = reduceMotion(context);
    final done = kind == CircleKind.done;
    final ring = AnimatedContainer(
      duration: reduce ? Duration.zero : Fade.standard,
      width: Dim.circle,
      height: Dim.circle,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? c.accent : c.accent.withValues(alpha: 0),
        border: Border.all(
          color: done
              ? c.accent
              : (progress ?? 0) > 0
              ? c.rowLine
              : c.circle,
          width: (progress ?? 0) > 0 && !done ? 3 : 2,
        ),
      ),
      alignment: Alignment.center,
      child: switch (kind) {
        CircleKind.open => null,
        CircleKind.done => LineIcon.ui(
          UiIcon.tick,
          size: 18,
          color: c.onAccent,
          strokeWidth: 3,
        ),
        CircleKind.count => LineIcon.ui(
          UiIcon.add,
          size: 16,
          color: c.ink,
          strokeWidth: 3,
        ),
      },
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(end: done ? 0 : progress ?? 0),
      duration: reduce ? Duration.zero : Fade.progress,
      builder: (_, v, child) => CustomPaint(
        foregroundPainter: v == 0 ? null : _ArcPainter(v, c.accent),
        child: child,
      ),
      child: ring,
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 3.0;
    canvas.drawArc(
      (Offset.zero & size).deflate(stroke / 2),
      -math.pi / 2,
      math.pi * 2 * value.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.value != value || old.color != color;
}

/// One of a few answers, across the page (ShareHow.dc.html): an icon, what it
/// means, and the circle that says it is picked.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.first = false,
  });

  final UiIcon icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  /// Off the row at the top, which has no line above it.
  final bool first;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    inMutuallyExclusiveGroup: true,
    child: Stack(
      alignment: Alignment.centerRight,
      children: [
        NavRow(
          icon: icon,
          title: title,
          subtitle: subtitle,
          arrow: false,
          first: first,
          onTap: onTap,
          room: Dim.circle + Space.x12,
        ),
        IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.only(right: Space.margin),
            child: DoneCircle(
              kind: selected ? CircleKind.done : CircleKind.open,
            ),
          ),
        ),
      ],
    ),
  );
}

/// What a page is for, at its foot and under the thumb: the main button last.
/// It goes in the page's body, so the keyboard lifts it.
class PageActions extends StatelessWidget {
  const PageActions({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x8,
        Space.margin,
        Space.x12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(height: Space.x8),
            child,
          ],
        ],
      ),
    ),
  );
}

/// The heading over a section of full-width rows.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Space.margin,
      Space.x20,
      Space.margin,
      Space.x8,
    ),
    child: Semantics(
      header: true,
      child: Text(name, style: context.type.headline),
    ),
  );
}

/// The top of Today (Main.dc.html): the date, what is for now, the rest of
/// the day, and one bar. Pale while the day is open, deep once it is done.
class DayHeader extends StatelessWidget {
  const DayHeader({
    super.key,
    required this.date,
    required this.title,
    required this.line,
    this.done = 0,
    this.total = 0,
  });

  final String date;
  final String title;
  final String line;
  final int done;

  /// With none, there is no bar.
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final over = total > 0 && done >= total;
    final fg = over ? c.onHeaderDone : c.onHeader;
    final how = reduceMotion(context) ? Duration.zero : Fade.header;
    final small = t.body.copyWith(color: fg);
    return AnimatedContainer(
      duration: how,
      color: over ? c.headerDone : c.header,
      padding: EdgeInsets.fromLTRB(
        Space.margin,
        MediaQuery.paddingOf(context).top + Space.x20,
        Space.margin,
        Space.x24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(date, style: small),
          const SizedBox(height: Space.x4),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(title, style: t.largeTitle.copyWith(color: fg)),
          ),
          const SizedBox(height: Space.x4),
          Text(line, style: small),
          if (total > 0) ...[
            const SizedBox(height: Space.x16),
            Semantics(
              label: '$done of $total done',
              child: ProgressBar(
                value: done / total,
                color: over ? c.onHeaderDone : c.accent,
                trackColor: c.headerTrack,
                height: Dim.headerBar,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What was finished before Today was opened, on one line: "6 done today",
/// and their names. A tap shows them.
class FinishedLine extends StatelessWidget {
  const FinishedLine({
    super.key,
    required this.title,
    required this.names,
    required this.onTap,
  });
  final String title;
  final String names;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return ColoredBox(
      color: c.card,
      child: Pressable(
        onTap: onTap,
        pressedScale: 1,
        dim: 0.4,
        minSize: Dim.row,
        semanticLabel: '$title. $names. Show',
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.margin,
              vertical: Space.x8,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: Dim.rowIcon,
                  child: LineIcon.ui(UiIcon.tick, color: c.accent),
                ),
                const SizedBox(width: Dim.rowText - Dim.rowIcon - Space.margin),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.rowName),
                      Text(names, style: t.subhead),
                    ],
                  ),
                ),
                const SizedBox(width: Space.x8),
                LineIcon.ui(UiIcon.down, size: 20, color: c.inkSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
    this.large = false,
  });

  final String title;

  /// For a sheet that is all about one thing.
  final bool large;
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
              Semantics(
                header: true,
                child: Text(title, style: large ? t.title2 : t.title3),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: Space.x2),
                Text(
                  subtitle!,
                  style: large
                      ? t.body.copyWith(color: t.subhead.color)
                      : t.subhead,
                ),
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

/// A phrase of the add sentence that can be tapped: underlined, and tinted
/// while its panel is open. [after] is the comma or full stop that follows.
class SentenceWord extends StatelessWidget {
  const SentenceWord({
    super.key,
    required this.text,
    required this.open,
    required this.onTap,
    this.hint,
    this.after = '',
  });

  final String text;
  final bool open;
  final VoidCallback onTap;

  /// What the phrase picks, said before it ("How often").
  final String? hint;
  final String after;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final said = hint == null ? text : '$hint: $text';
    final style = context.type.sentence;
    return Pressable(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      pressedScale: 0.98,
      semanticLabel: '$said, ${open ? 'open' : 'tap to change'}',
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: text,
                style: TextStyle(
                  color: colors.accentText,
                  backgroundColor: open ? colors.accentTint : null,
                  decoration: TextDecoration.underline,
                  decorationColor: colors.accentText,
                  decorationThickness: 1.5,
                ),
              ),
              TextSpan(text: after),
            ],
          ),
          style: style,
        ),
      ),
    );
  }
}

/// The outline of a box to type in on a white panel, where white on white
/// would not show.
OutlineInputBorder fieldOutline(Color color) => OutlineInputBorder(
  borderRadius: Corner.radius(Corner.sm),
  borderSide: BorderSide(color: color, width: 1.5),
);

/// A number to type, with − and + that only nudge it (rule 29). What is not
/// a number yet changes nothing, and leaving the box puts back the last one.
class NumberBox extends StatefulWidget {
  const NumberBox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.min = 1,
    this.max = 999,
    this.step = 1,
    this.decimal = false,
    this.before,
    this.after,
    this.keyPrefix,
  });

  /// Null while it is still to be chosen.
  final num? value;
  final ValueChanged<num> onChanged;

  /// Read by screen readers.
  final String label;
  final num min;
  final num max;
  final num step;
  final bool decimal;

  /// Words on either side: "Every", "days".
  final String? before;
  final String? after;
  final String? keyPrefix;

  @override
  State<NumberBox> createState() => _NumberBoxState();
}

class _NumberBoxState extends State<NumberBox> {
  late final _text = TextEditingController(text: _shown);
  final _focus = FocusNode();

  String get _shown => switch (widget.value) {
    null => '',
    final n when n == n.roundToDouble() => '${n.toInt()}',
    final n => '$n',
  };

  num? get _typed => num.tryParse(_text.text.replaceAll(',', '.'));

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _text.text.length,
        );
      } else {
        _text.text = _shown;
      }
    });
  }

  @override
  void didUpdateWidget(NumberBox old) {
    super.didUpdateWidget(old);
    if (_typed != widget.value && widget.value != old.value) {
      _text.text = _shown;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _nudge(num by) {
    final next = ((widget.value ?? widget.min) + by).clamp(
      widget.min,
      widget.max,
    );
    _text.text = next == next.roundToDouble() ? '${next.toInt()}' : '$next';
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final value = widget.value;
    Key? key(String part) =>
        widget.keyPrefix == null ? null : ValueKey('${widget.keyPrefix}-$part');
    final size = MediaQuery.textScalerOf(context).scale(t.title3.fontSize!);
    return Row(
      children: [
        StepButton(
          key: key('less'),
          text: '−',
          label: 'Less',
          fill: colors.field,
          size: StepSize.small,
          onTap: value != null && value - widget.step >= widget.min
              ? () => _nudge(-widget.step)
              : null,
        ),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.x8,
            children: [
              if (widget.before case final word?) Text(word, style: t.chip),
              SizedBox(
                width: size * 0.66 * math.max(3, _text.text.length) + Space.x24,
                child: TextField(
                  key: key('value'),
                  controller: _text,
                  focusNode: _focus,
                  textAlign: TextAlign.center,
                  style: t.title3,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: widget.decimal,
                  ),
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(widget.decimal ? r'[\d.,]' : r'\d'),
                    ),
                    LengthLimitingTextInputFormatter(7),
                  ],
                  decoration: InputDecoration(
                    hintText: '…',
                    isDense: true,
                    fillColor: colors.card,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: Space.x8,
                      vertical: Space.x12,
                    ),
                    enabledBorder: fieldOutline(colors.circle),
                    focusedBorder: fieldOutline(colors.ink),
                    semanticCounterText: widget.label,
                  ),
                  onChanged: (_) {
                    setState(() {});
                    final n = _typed;
                    // "1" may be the start of "15": too little sets nothing.
                    if (n == null || n < widget.min) return;
                    widget.onChanged(n > widget.max ? widget.max : n);
                  },
                ),
              ),
              if (widget.after case final word?) Text(word, style: t.chip),
            ],
          ),
        ),
        StepButton(
          key: key('more'),
          text: '+',
          label: 'More',
          fill: colors.field,
          size: StepSize.small,
          onTap: value == null || value < widget.max
              ? () => _nudge(value == null ? 0 : widget.step)
              : null,
        ),
      ],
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
          decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: LineIcon.ui(
            UiIcon.add,
            size: 26,
            color: c.onAccent,
            strokeWidth: 2.4,
          ),
        ),
      ),
    );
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

/// The bottom tab bar: a card with a hairline on top, line icons over 11 px
/// labels, the current tab in ink, and [middle] (the add button) between the
/// two halves.
class TendTabBar extends StatelessWidget {
  const TendTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
    this.middle,
  });

  final List<TabSpec> tabs;
  final Widget? middle;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.card,
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: SafeArea(
        top: false,
        // Grows with large text instead of clipping.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Dim.tabBar),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++) ...[
                if (middle != null && i == tabs.length ~/ 2) middle!,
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
                                  strokeWidth: i == index ? 2.4 : 2,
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
                                          color: c.card,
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
    this.underlined = false,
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

  /// A bare line to write on, wrapping as it grows: the name on Add.
  final bool underlined;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (underlined) return _line(context);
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

  Widget _line(BuildContext context) {
    final colors = context.colors;
    UnderlineInputBorder border(Color c) => UnderlineInputBorder(
      borderSide: BorderSide(color: c, width: 2),
      borderRadius: BorderRadius.zero,
    );
    final text = style ?? context.type.title1;
    return TextField(
      controller: controller,
      autofocus: autofocus,
      // A long line wraps; return still means done.
      minLines: 1,
      maxLines: 4,
      keyboardType: TextInputType.text,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction ?? TextInputAction.done,
      style: text,
      decoration: InputDecoration(
        hintText: hint,
        hintMaxLines: 2,
        hintStyle: text.copyWith(color: colors.inkSecondary),
        filled: false,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: Space.x8),
        enabledBorder: border(colors.ink),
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
