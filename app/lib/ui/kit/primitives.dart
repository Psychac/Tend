import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Wraps anything tappable. Reacts on touch-down (not release) with a spring
/// scale and a dim, hands back to a spring on release, cancels if the finger
/// drags away. Guarantees a 44 × 44 hit target.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
    this.dim = 0.0,
    this.semanticLabel,
    this.minSize = Space.hit,
    this.haptic = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;

  /// How much to fade the child while pressed (0 to 1).
  final double dim;
  final String? semanticLabel;
  final double minSize;

  /// Light impact on tap, for things that commit.
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  void _to(double target) {
    if (reduceMotion(context)) {
      _c.value = target;
      return;
    }
    _c.animateWith(
      SpringSimulation(TendSpring.press, _c.value, target, _c.velocity),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    // Its own node, so a tap target never merges with its neighbours.
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _to(1) : null,
        onTapCancel: enabled ? () => _to(0) : null,
        onTapUp: enabled ? (_) => _to(0) : null,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.lightImpact();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                _to(0);
                widget.onLongPress!();
              },
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.minSize,
            minHeight: widget.minSize,
          ),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              final p = _c.value;
              return Opacity(
                opacity: (1 - widget.dim * p).clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 1 - (1 - widget.pressedScale) * p,
                  child: child,
                ),
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A main button (AddFlow.dc.html): 56 tall, radius 16, 17 px at 800.
/// [TendButtonTone.primary] is the accent (Save, key actions); `ink` is the
/// dark button inside cards and sheets; `secondary` is the accent tint;
/// `quiet` sits on the field colour. Disabled shows hairline grey.
///
/// An [onPressed] that returns a future takes no more taps until it ends,
/// so a second tap on Save cannot save twice (QS27). It keeps its look
/// meanwhile, so a quick save does not flash grey.
class TendButton extends StatefulWidget {
  const TendButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.tone = TendButtonTone.primary,
    this.expand = true,
  });

  final String label;
  final FutureOr<void> Function()? onPressed;
  final IconData? icon;
  final TendButtonTone tone;
  final bool expand;

  @override
  State<TendButton> createState() => _TendButtonState();
}

class _TendButtonState extends State<TendButton> {
  bool _busy = false;

  Future<void> _press() async {
    if (_busy) return;
    final done = widget.onPressed?.call();
    if (done is! Future) return;
    _busy = true;
    try {
      await done;
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final TendButton(:label, :icon, :tone, :expand) = widget;
    final enabled = widget.onPressed != null;
    final (bg, fg) = !enabled
        ? (c.hairline, c.inkSecondary)
        : switch (tone) {
            TendButtonTone.primary => (c.accent, c.onAccent),
            TendButtonTone.ink => (c.ink, c.card),
            TendButtonTone.secondary => (c.accentTint, c.accentText),
            TendButtonTone.quiet => (c.field, c.ink),
          };
    return Pressable(
      onTap: enabled ? _press : null, // _press ignores taps while busy
      haptic: true,
      pressedScale: 0.97,
      minSize: Dim.button,
      child: AnimatedContainer(
        duration: Fade.state,
        constraints: const BoxConstraints(minHeight: Dim.button),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.x20,
          vertical: Space.x12,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: Corner.radius(Corner.md),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: Space.x8),
            ],
            Flexible(
              child: Text(
                label,
                style: context.type.button.copyWith(color: fg),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum TendButtonTone { primary, ink, secondary, quiet }

/// A round chip (AddFlow.dc.html): 40 tall inside a 44 tap target, 14 px
/// at 700. Picked is ink with white text; otherwise the field colour, or
/// white when [onCard] is false. [dashed] is the "Custom…" kind that opens
/// more choices.
class TendChip extends StatelessWidget {
  const TendChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
    this.dashed = false,
    this.onCard = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final IconData? icon;
  final bool dashed;

  /// Chips on a white card use the field colour; on paper they are white.
  final bool onCard;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = selected ? c.card : c.ink;
    final bg = selected
        ? c.ink
        : (dashed || !onCard)
        ? c.card
        : c.field;
    Widget body = AnimatedContainer(
      duration: Fade.state,
      curve: Curves.easeInOut,
      height: Dim.chip,
      padding: const EdgeInsets.symmetric(horizontal: Space.x16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: Corner.radius(Corner.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: Space.x8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.chip.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
    if (dashed) {
      body = CustomPaint(foregroundPainter: _DashedPill(c.dashed), child: body);
    }
    return Pressable(
      onTap: onTap,
      pressedScale: 0.96,
      minSize: Space.hit,
      child: Semantics(
        selected: selected,
        child: Center(widthFactor: 1, child: body),
      ),
    );
  }
}

class _DashedPill extends CustomPainter {
  _DashedPill(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.75),
      Radius.circular(size.height / 2),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    for (final m in (Path()..addRRect(r)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill old) => old.color != color;
}

/// Icon-only button: scales to 0.88 and dims on touch-down, 44 × 44 target.
class TendIconButton extends StatelessWidget {
  const TendIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: label,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.88,
        dim: 0.4,
        semanticLabel: label,
        child: SizedBox(
          width: Space.hit,
          height: Space.hit,
          child: Icon(icon, size: 22, color: color ?? c.inkSecondary),
        ),
      ),
    );
  }
}

/// The circle at the start of a Today row. Draws a check when completed, then
/// hands over to [onDone]. Count items show a plus and just bump.
class CheckButton extends StatefulWidget {
  const CheckButton({
    super.key,
    required this.onDone,
    this.count = false,
    required this.label,
  });

  final VoidCallback onDone;
  final bool count;
  final String label;

  @override
  State<CheckButton> createState() => _CheckButtonState();
}

class _CheckButtonState extends State<CheckButton>
    with TickerProviderStateMixin {
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: Fade.draw,
  );
  late final AnimationController _pop = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  bool _busy = false;

  @override
  void dispose() {
    _draw.dispose();
    _pop.dispose();
    super.dispose();
  }

  void _springTo(double target) {
    if (reduceMotion(context)) {
      _pop.value = target;
      return;
    }
    _pop.animateWith(
      SpringSimulation(TendSpring.bouncy, _pop.value, target, _pop.velocity),
    );
  }

  Future<void> _tap() async {
    if (_busy) return;
    if (widget.count) {
      unawaited(HapticFeedback.lightImpact());
      _pop.value = 0.86;
      _springTo(1);
      widget.onDone();
      return;
    }
    _busy = true;
    unawaited(HapticFeedback.mediumImpact());
    _pop.value = 0.86;
    _springTo(1);
    if (reduceMotion(context)) {
      _draw.value = 1;
    } else {
      await _draw.forward();
    }
    if (!mounted) return;
    widget.onDone();
    _busy = false;
    // The row usually leaves; if it stays (undo), reset quietly.
    if (mounted) _draw.value = 0;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: widget.label,
      child: Pressable(
        onTap: _tap,
        pressedScale: 0.9,
        semanticLabel: widget.label,
        child: SizedBox(
          width: Space.hit,
          height: Space.hit,
          child: Center(
            child: AnimatedBuilder(
              animation: Listenable.merge([_draw, _pop]),
              builder: (_, _) => Transform.scale(
                scale: _pop.value,
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CustomPaint(
                    painter: _CheckPainter(
                      progress: _draw.value,
                      ring: c.inkTertiary,
                      fill: c.accent,
                      mark: c.onAccent,
                      plus: widget.count,
                      plusColor: c.accent,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({
    required this.progress,
    required this.ring,
    required this.fill,
    required this.mark,
    required this.plus,
    required this.plusColor,
  });

  final double progress;
  final Color ring;
  final Color fill;
  final Color mark;
  final bool plus;
  final Color plusColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    final fillT = Curves.easeOut.transform((progress * 2).clamp(0.0, 1.0));
    canvas.drawCircle(
      center,
      r - 0.75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Color.lerp(ring, fill, fillT)!,
    );
    if (fillT > 0) {
      canvas.drawCircle(center, (r - 0.75) * fillT, Paint()..color = fill);
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (plus) {
      stroke.color = plusColor;
      canvas
        ..drawLine(center.translate(-5, 0), center.translate(5, 0), stroke)
        ..drawLine(center.translate(0, -5), center.translate(0, 5), stroke);
      return;
    }
    if (progress <= 0) return;
    stroke.color = mark;
    final path = Path()
      ..moveTo(center.dx - 5.5, center.dy + 0.5)
      ..lineTo(center.dx - 1.5, center.dy + 4.5)
      ..lineTo(center.dx + 6, center.dy - 3.5);
    final t = ((progress - 0.35) / 0.65).clamp(0.0, 1.0);
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), stroke);
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.ring != ring || old.fill != fill;
}

/// The title at the top of a root screen (TodayRefined.dc.html): an
/// optional small line above (the date), 30 px at 800, a line below.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.count,
    this.countUnit,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;

  /// A number shown before [countUnit] that rolls when it changes.
  final int? count;
  final String? countUnit;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x24,
        Space.margin,
        Space.x8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) ...[
            Text(eyebrow!, style: t.subhead),
            const SizedBox(height: Space.x4),
          ],
          Semantics(header: true, child: Text(title, style: t.largeTitle)),
          if (subtitle != null) ...[
            const SizedBox(height: Space.x4),
            Text(subtitle!, style: t.body.copyWith(color: t.subhead.color)),
          ],
          if (count != null) ...[
            const SizedBox(height: Space.x8),
            Row(
              children: [
                RollingText('$count', style: t.subhead),
                Flexible(child: Text(' $countUnit', style: t.subhead)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A group's name above its rows: 15 px at 800, no box.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.top = Space.group});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(Space.margin, top, Space.margin, Space.x8),
    child: Semantics(
      header: true,
      child: Text(text, style: context.type.headline),
    ),
  );
}

/// A faint line between rows, inset to line up with the row text.
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.indent = Space.margin});
  final double indent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: indent, right: Space.margin),
    child: Divider(color: context.colors.rowLine, thickness: 1, height: 1),
  );
}

/// Empty and finished states: a large mark, a title, one line, one optional
/// action. Sits slightly above the middle.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final UiIcon icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    return Align(
      alignment: const Alignment(0, -0.25),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.x40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: Corner.radius(Corner.lg),
              ),
              alignment: Alignment.center,
              child: LineIcon.ui(icon, size: 32, color: c.muted),
            ),
            const SizedBox(height: Space.x20),
            Text(title, style: t.title2, textAlign: TextAlign.center),
            const SizedBox(height: Space.x8),
            Text(
              body,
              style: t.body.copyWith(color: c.inkSecondary),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: Space.x24), action!],
          ],
        ),
      ),
    );
  }
}

/// Placeholder tiles shaped like Today's tiles. Appears only after 300 ms so a
/// fast load never flashes it; pulses slowly (still when Reduce Motion is on).
class TodaySkeleton extends StatefulWidget {
  const TodaySkeleton({super.key});

  @override
  State<TodaySkeleton> createState() => _TodaySkeletonState();
}

class _TodaySkeletonState extends State<TodaySkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: Fade.pulse,
  );
  Timer? _delay;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _delay = Timer(Fade.skeletonDelay, () {
      if (!mounted) return;
      setState(() => _show = true);
      if (!reduceMotion(context)) _pulse.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: c.paper,
        borderRadius: Corner.radius(Corner.xs),
      ),
    );
    Widget tile(int i) => Container(
      height: Dim.tile,
      padding: const EdgeInsets.all(Space.x16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: Corner.radius(Corner.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: Dim.iconSquare,
            height: Dim.iconSquare,
            decoration: BoxDecoration(
              color: c.paper,
              borderRadius: Corner.radius(Corner.sm),
            ),
          ),
          const Spacer(),
          bar(90.0 - (i % 3) * 14, 14),
          const SizedBox(height: Space.x8),
          bar(60, 10),
        ],
      ),
    );
    return ExcludeSemantics(
      child: AnimatedOpacity(
        opacity: _show ? 1 : 0,
        duration: Fade.standard,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (_, child) =>
              Opacity(opacity: 1 - 0.4 * _pulse.value, child: child),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x16,
              Space.margin,
              0,
            ),
            child: Column(
              children: [
                for (var r = 0; r < 3; r++) ...[
                  if (r > 0) const SizedBox(height: Space.inGroup),
                  Row(
                    children: [
                      Expanded(child: tile(r * 2)),
                      const SizedBox(width: Space.inGroup),
                      Expanded(child: tile(r * 2 + 1)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A quiet inline banner for a problem that still lets you keep working.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(Space.x16, Space.x8, Space.x16, 0),
        padding: const EdgeInsets.only(left: Space.x16),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: Corner.shape(Corner.md),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: context.type.subhead.copyWith(color: c.ink),
              ),
            ),
            Pressable(
              onTap: onAction,
              dim: 0.4,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.x16,
                  vertical: Space.x12,
                ),
                child: Text(
                  actionLabel,
                  style: context.type.headline.copyWith(color: c.accent),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text that rolls digit by digit when it changes. Tabular figures keep the
/// width steady. With Reduce Motion it just crossfades.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final reduce = reduceMotion(context);
    final s = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final chars = text.split('');
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < chars.length; i++)
            ClipRect(
              child: AnimatedSwitcher(
                duration: reduce ? Fade.standard : Fade.roll,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) {
                  if (reduce) {
                    return FadeTransition(opacity: anim, child: child);
                  }
                  final incoming =
                      child.key == ValueKey('${chars.length - i}:${chars[i]}');
                  final offset = Tween<Offset>(
                    begin: Offset(0, incoming ? 0.6 : -0.6),
                    end: Offset.zero,
                  ).animate(anim);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(position: offset, child: child),
                  );
                },
                child: Text(
                  chars[i],
                  key: ValueKey('${chars.length - i}:${chars[i]}'),
                  style: s,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
