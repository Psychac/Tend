import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../platform/build_info.dart';
import '../../state/controller.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import '../shell.dart';
import 'import_screen.dart';
import 'settings_screen.dart';

/// You (UX spec 3.8, YouTab.dc.html): this week at a glance, backups and
/// settings. Nothing here is needed to start using the app.
class YouScreen extends StatelessWidget {
  const YouScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final active = c.activeItems.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x24,
        Space.margin,
        Space.pageEnd,
      ),
      children: [
        Semantics(header: true, child: Text('You', style: t.largeTitle)),
        const SizedBox(height: Space.x20),
        if (active > 0) ...[
          _ThisWeek(
            glance: WeekGlance.of(
              c.activeItems.map(c.viewFor),
              today: c.today,
              grid: c.settings.weekGrid,
            ),
          ),
          const SizedBox(height: Space.x20),
        ],
        // Until storage is read there is nothing true to save, and bringing
        // in a backup or changing settings would save over what is stored.
        if (c.canWrite) ...[
          const _GroupLabel('Your data'),
          TendCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _Row(
                  key: const ValueKey('export'),
                  icon: _Glyph.down,
                  title: 'Save a backup',
                  subtitle: 'Everything, as one file',
                  onTap: () => _save(context, c),
                ),
                _Row(
                  key: const ValueKey('import'),
                  icon: _Glyph.up,
                  title: 'Bring in a backup',
                  subtitle: 'From a file or pasted text',
                  chevron: true,
                  onTap: () async {
                    final seeToday = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(builder: (_) => const ImportScreen()),
                    );
                    if (seeToday == true && context.mounted) {
                      Shell.selectTab(context, ShellTab.today);
                    }
                  },
                ),
                _Row(
                  key: const ValueKey('export-copy'),
                  icon: _Glyph.copy,
                  title: 'Copy backup as text',
                  subtitle: 'If saving a file does not work',
                  last: true,
                  onTap: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    await Clipboard.setData(
                      ClipboardData(text: c.exportJson()),
                    );
                    messenger
                      ..clearSnackBars()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Backup copied. Paste it somewhere safe.',
                          ),
                        ),
                      );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.x20),
        ],
        const _GroupLabel('App'),
        TendCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (c.canWrite)
                _Row(
                  key: const ValueKey('settings'),
                  icon: _Glyph.sliders,
                  title: 'Settings',
                  chevron: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  ),
                ),
              _Row(
                icon: _Glyph.info,
                title: 'About Tend',
                subtitle:
                    'Version $appVersion · $active ${active == 1 ? 'thing' : 'things'}'
                    ' · works offline',
                last: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _save(BuildContext context, TendController c) async {
    final files = TendScope.filesOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = 'tend-backup-${c.today.toIso()}.json';
    String? message;
    try {
      if (await files.saveText(name, c.exportJson())) message = 'Saved $name';
    } catch (_) {
      message = 'Couldn’t save the file. Try copying it as text instead.';
    }
    if (message == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// The words for the week so far (UX spec 3.8).
extension WeekGlanceLine on WeekGlance {
  /// One plain, kind line about the week.
  String line() {
    final today = days.last;
    final past = days.where((d) => d != today && (due[d] ?? 0) > 0).toList();
    if (past.isEmpty && (due[today] ?? 0) == 0) {
      return 'A fresh week. Nothing was due yet.';
    }
    if (past.isNotEmpty && past.every(complete)) {
      return complete(today)
          ? 'Every day done so far.'
          : 'Every day done so far. Today is still open.';
    }
    final quiet = past.lastWhere((d) => !complete(d), orElse: () => today);
    final afterQuiet = past.where((d) => d.isAfter(quiet)).toList();
    if (quiet != today &&
        (afterQuiet.isNotEmpty || complete(today)) &&
        afterQuiet.every(complete)) {
      return 'Back on track after a quiet ${weekdayName(quiet.weekday0)}.';
    }
    if (complete(today)) return 'Today is done.';
    return doneTotal == 0
        ? 'Nothing done yet this week. One thing is a start.'
        : '$doneTotal done this week. Keep going.';
  }
}

class _ThisWeek extends StatelessWidget {
  const _ThisWeek({required this.glance});
  final WeekGlance glance;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final g = glance;
    final today = g.days.last;
    final doneTotal = g.doneTotal;
    final percent = doneTotal == 0
        ? null
        : (g.onTime * 100 / doneTotal).round();
    final green = ItemPalette.of('green');

    Widget number(String value, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(Space.x12),
        decoration: BoxDecoration(
          color: colors.paper,
          borderRadius: Corner.radius(Corner.md),
        ),
        child: Semantics(
          label: '$value $label',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RollingText(value, style: t.title2),
              const SizedBox(height: Space.x2),
              Text(label, style: t.label),
            ],
          ),
        ),
      ),
    );

    return TendCard(
      key: const ValueKey('this-week'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.x8,
            children: [
              Semantics(
                header: true,
                child: Text('This week', style: t.headline),
              ),
              Text(
                g.days.length == 1
                    ? 'Today'
                    : '${formatDate(g.days.first, c.today)} – today',
                style: t.subhead,
              ),
            ],
          ),
          const SizedBox(height: Space.x16),
          SizedBox(
            height: 92,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, d) in g.days.indexed) ...[
                  if (i > 0) const SizedBox(width: Space.x8),
                  Expanded(
                    child: _Bar(
                      label: d == today ? 'Today' : weekdayShort(d.weekday0),
                      fraction: (g.due[d] ?? 0) == 0
                          ? 0
                          : g.done[d]! / g.due[d]!,
                      color: d == today
                          ? colors.accent
                          : g.complete(d)
                          ? green
                          : colors.control,
                      isToday: d == today,
                      semantics:
                          '${d == today ? 'Today' : weekdayName(d.weekday0)}: '
                          '${g.done[d]} of ${g.due[d]} done',
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.x16),
          Row(
            children: [
              number('$doneTotal', 'done'),
              const SizedBox(width: Space.x8),
              number(percent == null ? '–' : '$percent%', 'on time'),
              const SizedBox(width: Space.x8),
              number('${g.bestStreak}', 'best streak'),
            ],
          ),
          const SizedBox(height: Space.x16),
          Text(
            g.line(),
            key: const ValueKey('week-line'),
            style: t.chip.copyWith(color: green),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.fraction,
    required this.color,
    required this.isToday,
    required this.semantics,
  });
  final String label;
  final double fraction;
  final Color color;
  final bool isToday;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final height = 8 + 56 * fraction.clamp(0.0, 1.0);
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AnimatedContainer(
            duration: reduceMotion(context) ? Duration.zero : Fade.fill,
            curve: Fade.overshoot,
            height: height,
            constraints: const BoxConstraints(maxWidth: 36),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(Corner.xs),
            ),
          ),
          const SizedBox(height: Space.x8),
          Text(
            label,
            style: t.caption.copyWith(
              color: isToday ? colors.ink : colors.inkSecondary,
              letterSpacing: 0,
            ),
            maxLines: 1,
            overflow: TextOverflow.clip,
          ),
        ],
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: Space.x4, bottom: Space.x8),
    child: Semantics(
      header: true,
      child: Text(text, style: context.type.subhead.weight(FontWeight.w700)),
    ),
  );
}

/// The line icons on You (YouTab.dc.html), drawn from their SVG paths.
enum _Glyph { down, up, copy, sliders, info }

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);
  final _Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), p);
    switch (glyph) {
      case _Glyph.down:
        line(12, 4, 12, 15);
        canvas.drawPath(
          Path()
            ..moveTo(7, 10)
            ..lineTo(12, 15)
            ..lineTo(17, 10),
          p,
        );
        line(5, 20, 19, 20);
      case _Glyph.up:
        line(12, 15, 12, 4);
        canvas.drawPath(
          Path()
            ..moveTo(7, 9)
            ..lineTo(12, 4)
            ..lineTo(17, 9),
          p,
        );
        line(5, 20, 19, 20);
      case _Glyph.copy:
        canvas
          ..drawRect(const Rect.fromLTRB(8, 8, 19, 20), p)
          ..drawPath(
            Path()
              ..moveTo(5, 16)
              ..lineTo(5, 4)
              ..lineTo(16, 4),
            p,
          );
      case _Glyph.sliders:
        line(4, 7, 14, 7);
        line(18, 7, 20, 7);
        line(4, 17, 8, 17);
        line(12, 17, 20, 17);
        canvas
          ..drawCircle(const Offset(16, 7), 2, p)
          ..drawCircle(const Offset(10, 17), 2, p);
      case _Glyph.info:
        canvas.drawCircle(const Offset(12, 12), 8, p);
        line(12, 11, 12, 16);
        line(12, 8, 12, 8.01);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.chevron = false,
    this.last = false,
  });
  final _Glyph icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool chevron;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.x16,
        vertical: Space.x16,
      ),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: colors.rowLine)),
      ),
      child: Row(
        children: [
          CustomPaint(
            size: const Size.square(22),
            painter: _GlyphPainter(icon, colors.inkSecondary),
          ),
          const SizedBox(width: Space.x16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.callout),
                if (subtitle != null) ...[
                  const SizedBox(height: Space.x2),
                  Text(subtitle!, style: t.subhead),
                ],
              ],
            ),
          ),
          if (chevron)
            LineIcon.ui(
              UiIcon.chevron,
              size: 18,
              color: colors.inkSecondary,
              strokeWidth: 2.4,
            ),
        ],
      ),
    );
    if (onTap == null) return Semantics(container: true, child: row);
    return Pressable(
      onTap: onTap,
      pressedScale: 1,
      dim: 0.5,
      semanticLabel: subtitle == null ? title : '$title. $subtitle',
      child: ExcludeSemantics(child: row),
    );
  }
}
