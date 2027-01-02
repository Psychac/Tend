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
    this.selected,
    this.inMutuallyExclusiveGroup = false,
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

  /// Whether this choice is picked, for screen readers. It belongs on the
  /// button's own node, so it is set here, not by a [Semantics] around it
  /// (QS71). Null for things that are not a choice.
  final bool? selected;

  /// One of a set where a single choice is picked (a radio group).
  final bool inMutuallyExclusiveGroup;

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
      selected: widget.selected,
      inMutuallyExclusiveGroup: widget.inMutuallyExclusiveGroup ? true : null,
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

/// A round button with only an icon (Buttons.dc.html): back, close and more,
/// at the top of a page. [label] is read out and shown on a long press.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final UiIcon icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: label,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.92,
        semanticLabel: label,
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            width: Dim.round,
            height: Dim.round,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c.card),
            alignment: Alignment.center,
            child: LineIcon.ui(icon, size: 22, color: c.ink, strokeWidth: 2.2),
          ),
        ),
      ),
    );
  }
}

/// The top of a page one level down: a round back button (or close, where
/// leaving drops what was not saved), an optional title and one more button.
class PageBar extends StatelessWidget implements PreferredSizeWidget {
  const PageBar({
    super.key,
    this.title,
    this.middle,
    this.trailing,
    this.close = false,
    this.onBack,
  });
  final String? title;

  /// In place of [title]: where the person is in a few steps.
  final Widget? middle;

  /// What back does, when it is not leaving the page.
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool close;

  @override
  Size get preferredSize => const Size.fromHeight(Dim.pageBar);

  @override
  Widget build(BuildContext context) => AppBar(
    automaticallyImplyLeading: false,
    toolbarHeight: Dim.pageBar,
    titleSpacing: Space.x16,
    title: Row(
      children: [
        RoundButton(
          icon: close ? UiIcon.close : UiIcon.back,
          label: close ? 'Close' : 'Back',
          onTap: onBack ?? () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: Space.x12),
        Expanded(
          child: title == null
              ? middle ?? const SizedBox.shrink()
              : Semantics(
                  header: true,
                  child: Text(
                    title!,
                    style: context.type.title3,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A button beside another (Buttons.dc.html): an icon and a word on a card,
/// for what is not the main thing to do.
class SideButton extends StatelessWidget {
  const SideButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final UiIcon icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Pressable(
      onTap: onTap,
      haptic: true,
      minSize: Dim.undo,
      child: Container(
        constraints: const BoxConstraints(minHeight: Dim.undo),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.x12,
          vertical: Space.x8,
        ),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: Corner.radius(Corner.md),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LineIcon.ui(icon, size: 20, color: c.ink),
            const SizedBox(width: Space.x8),
            Flexible(child: Text(label, style: context.type.callout)),
          ],
        ),
      ),
    );
  }
}

/// A main button (AddFlow.dc.html): 56 tall, radius 16, 17 px at 800.
/// [TendButtonTone.primary] is the accent (Save, key actions); `ink` is the
/// dark button inside cards and sheets; `secondary` is the accent tint;
/// `quiet` is a card on the page. Disabled shows hairline grey.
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
    this.line,
    this.tone = TendButtonTone.primary,
    this.expand = true,
  });

  final String label;
  final FutureOr<void> Function()? onPressed;
  final IconData? icon;

  /// One of the app's own icons, before the label.
  final UiIcon? line;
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
    final TendButton(:label, :icon, :line, :tone, :expand) = widget;
    final enabled = widget.onPressed != null;
    final (bg, fg) = !enabled
        ? (c.hairline, c.inkSecondary)
        : switch (tone) {
            TendButtonTone.primary => (c.accent, c.onAccent),
            TendButtonTone.ink => (c.ink, c.onInk),
            TendButtonTone.secondary => (c.accentTint, c.accentText),
            TendButtonTone.quiet => (c.card, c.ink),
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
            if (line != null) ...[
              LineIcon.ui(line, size: 22, color: fg, strokeWidth: 2.6),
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
    this.itemIcon,
    this.dashed = false,
    this.onCard = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final IconData? icon;

  /// An item's icon, by its key.
  final String? itemIcon;
  final bool dashed;

  /// Chips on a white card use the field colour; on paper they are white.
  final bool onCard;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = selected ? c.onInk : c.ink;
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
          if (selected) ...[
            LineIcon.ui(UiIcon.tick, size: 16, color: fg, strokeWidth: 2.6),
            const SizedBox(width: Space.x4),
          ] else if (itemIcon != null) ...[
            LineIcon(itemIcon!, size: 18, color: fg),
            const SizedBox(width: Space.x8),
          ] else if (icon != null) ...[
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

/// The title at the top of a root screen (TodayRefined.dc.html): an
/// optional small line above (the date), 30 px at 800, an optional line
/// below, and an optional [trailing] widget beside them. No padding: the
/// screen's list sets the margins.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final text = Column(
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
      ],
    );
    if (trailing == null) return text;
    return Row(
      children: [
        Expanded(child: text),
        const SizedBox(width: Space.x16),
        trailing!,
      ],
    );
  }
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
