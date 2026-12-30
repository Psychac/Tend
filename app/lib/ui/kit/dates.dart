import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import 'kit.dart';
import 'primitives.dart';
import 'tokens.dart';

/// The date pieces shared by the schedule sheet, item detail and Log a day:
/// a row of date cards, a month grid with its key, and the due-date picker.

/// "Coming up" over the next [dates] as small cards, or over [note] when
/// there are no dates to show ("Never due…"). Read as one line.
class ComingUpDates extends StatelessWidget {
  const ComingUpDates({
    super.key,
    required this.dates,
    required this.today,
    this.note,
    this.count = 4,
    this.bigHeading = false,
    this.h24 = false,
  });

  final List<ComingUpDate> dates;
  final LocalDate today;
  final String? note;
  final int count;

  /// Off a card: a 15/800 "Coming up" heading and white date cards, rather
  /// than a small label and paper-coloured boxes.
  final bool bigHeading;

  /// 24-hour times, for dates that have times of their own.
  final bool h24;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final note = this.note;
    return Semantics(
      label:
          note ??
          'Coming up: ${dates.map((d) => _said(d, today, h24)).join(', ')}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bigHeading)
            Padding(
              padding: const EdgeInsets.only(left: Space.x4),
              child: Text('Coming up', style: t.headline),
            )
          else
            Text('COMING UP', style: t.label.copyWith(letterSpacing: 0.5)),
          const SizedBox(height: Space.x8),
          if (note != null)
            Padding(
              padding: EdgeInsets.only(left: bigHeading ? Space.x4 : 0),
              child: Text(note, style: t.subhead),
            )
          else
            DateCards(
              dates: dates,
              today: today,
              count: count,
              onCard: !bigHeading,
              h24: h24,
            ),
        ],
      ),
    );
  }
}

/// "Sat, 10 km, Long run".
String _said(ComingUpDate d, LocalDate today, bool h24) => [
  formatDate(d.date, today),
  ...ownWords(d.name, d.amount, slots: d.slots, h24: h24),
].join(', ');

/// The next dates as small cards: the weekday (or "Today") over the day, and
/// under it the amount and name of a day that has its own.
///
/// [onCard] is for a row inside a white card: paper-coloured boxes with a
/// smaller day. Off a card each date is a white card of its own.
class DateCards extends StatelessWidget {
  const DateCards({
    super.key,
    required this.dates,
    required this.today,
    required this.count,
    this.onCard = false,
    this.h24 = false,
  });
  final List<ComingUpDate> dates;
  final LocalDate today;

  /// How many slots the row has; missing dates leave a slot empty.
  final int count;
  final bool onCard;
  final bool h24;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    Widget card(ComingUpDate next) {
      final d = next.date;
      final face = Column(
        children: [
          Text(
            d == today ? 'Today' : weekdayShort(d.weekday0),
            style: t.caption.copyWith(letterSpacing: 0),
          ),
          Text('${d.day}', style: onCard ? t.entry : t.title3),
          for (final word in ownWords(
            next.name,
            next.amount,
            slots: next.slots,
            h24: h24,
          ))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.x4),
              child: Text(
                word,
                style: t.caption.copyWith(letterSpacing: 0),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      );
      const padding = EdgeInsets.symmetric(vertical: Space.x8);
      return Semantics(
        label: _said(next, today, h24),
        excludeSemantics: true,
        child: onCard
            ? Container(
                padding: padding,
                decoration: BoxDecoration(
                  color: colors.paper,
                  borderRadius: Corner.radius(Corner.sm),
                ),
                child: face,
              )
            : TendCard(padding: padding, child: face),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: Space.x8),
          Expanded(
            child: i < dates.length ? card(dates[i]) : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }
}

/// A month-style grid: the weekday letters from ISO weekday [weekStart]
/// (1 Monday to 7 Sunday), then the day cells in sevens.
class DayGrid extends StatelessWidget {
  const DayGrid({
    super.key,
    required this.weekStart,
    required this.cells,
    this.cellAspectRatio = 1,
  });
  final int weekStart;
  final List<Widget> cells;
  final double cellAspectRatio;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: Space.x8,
      crossAxisSpacing: Space.x8,
      childAspectRatio: cellAspectRatio,
      children: [
        for (var i = 0; i < 7; i++)
          Center(
            child: Text(
              weekdayLetter(weekStart + i),
              style: t.caption.copyWith(letterSpacing: 0),
            ),
          ),
        ...cells,
      ],
    );
  }
}

/// One entry in a day grid's key: a small square and what it means. A
/// [dashed] colour draws the square's outline dashed (paused days).
class DayKey extends StatelessWidget {
  const DayKey({
    super.key,
    required this.fill,
    required this.label,
    this.dashed,
  });
  final Color fill;
  final Color? dashed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(Corner.tick),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed case final dashed?)
          CustomPaint(foregroundPainter: DashedBox(dashed), child: box)
        else
          box,
        const SizedBox(width: Space.x4),
        Text(label, style: context.type.label.weight(FontWeight.w600)),
      ],
    );
  }
}

/// One day on [FiveWeeks]: its number on [fill], with a dot when it has a
/// note.
class DayCell extends StatelessWidget {
  const DayCell({
    super.key,
    required this.day,
    required this.said,
    required this.fill,
    required this.ink,
    this.outline,
    this.dashed = false,
    this.noted = false,
    this.onTap,
  });
  final LocalDate day;

  /// How it went, as it is read out; empty when there is nothing to say.
  final String said;
  final Color fill;
  final Color ink;

  /// The ring round today.
  final Color? outline;
  final bool dashed;
  final bool noted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cell = Container(
      key: ValueKey('grid-${day.toIso()}'),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(Corner.xs),
        border: outline == null ? null : Border.all(color: outline!, width: 2),
      ),
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            '${day.day}',
            style: context.type.caption.copyWith(letterSpacing: 0, color: ink),
          ),
          if (noted)
            Align(
              alignment: const Alignment(0, 0.75),
              child: Container(
                width: Space.x4,
                height: Space.x4,
                decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
              ),
            ),
        ],
      ),
    );
    // excludeSemantics drops the detector's own action, so the tap is given
    // here too, for screen readers (QS70).
    return Semantics(
      label: [
        '${day.day} ${monthName(day.month)}',
        if (said.isNotEmpty) said,
        if (noted) 'has a note',
      ].join(', '),
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: dashed
            ? CustomPaint(
                foregroundPainter: DashedBox(context.colors.muted),
                child: cell,
              )
            : cell,
      ),
    );
  }
}

/// An item page's history: five weeks ending this week, starting on the
/// week-start day (N4), each day drawn by [cell], with what the colours mean
/// under it.
class FiveWeeks extends StatelessWidget {
  const FiveWeeks({
    super.key,
    required this.today,
    required this.grid,
    required this.cell,
    required this.keys,
    this.hint,
  });
  final LocalDate today;
  final WeekGrid grid;
  final DayCell Function(LocalDate day) cell;
  final List<DayKey> keys;
  final String? hint;

  /// The first day shown.
  static LocalDate startOf(LocalDate today, WeekGrid grid) =>
      grid.rowStartOf(today).addDays(-28);

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final start = startOf(today, grid);
    final end = start.addDays(34);
    final title = start.month == end.month
        ? monthName(start.month)
        : '${monthName(start.month)} – ${monthName(end.month)}';
    return TendCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The hint goes under the month when large text leaves no room.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.x8,
            children: [
              Text(title, style: t.headline),
              if (hint case final hint?) Text(hint, style: t.label),
            ],
          ),
          const SizedBox(height: Space.x12),
          DayGrid(
            weekStart: grid.weekStartOn(today),
            cells: [for (var i = 0; i < 35; i++) cell(start.addDays(i))],
          ),
          const SizedBox(height: Space.x12),
          Wrap(spacing: Space.x12, runSpacing: Space.x4, children: keys),
        ],
      ),
    );
  }
}

/// An item page's numbers side by side, the first on the item's colour.
class StatCards extends StatelessWidget {
  const StatCards({super.key, required this.stats, required this.look});

  /// Each number and what it is.
  final List<(String, String)> stats;
  final ItemLook look;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    // Equal heights when one label takes two lines.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (value, label)) in stats.indexed) ...[
            if (i > 0) const SizedBox(width: Space.x8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(Space.x12),
                decoration: BoxDecoration(
                  color: i == 0 ? look.fill : colors.card,
                  borderRadius: Corner.radius(Corner.md),
                ),
                child: Semantics(
                  label: '$value $label',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // "100%" in large text is wider than a third.
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: RollingText(
                          value,
                          style: t.numeralSmall.copyWith(
                            color: i == 0 ? colors.onItem : colors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.x2),
                      Text(
                        label,
                        style: t.label.copyWith(
                          color: i == 0
                              ? colors.onItem.withValues(alpha: 0.9)
                              : colors.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A dashed rounded outline, for paused days and their key.
class DashedBox extends CustomPainter {
  DashedBox(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.5),
      Radius.circular(size.shortestSide < 20 ? Corner.tick : Corner.xs),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    for (final m in (Path()..addRRect(r)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 4) {
        canvas.drawPath(m.extractPath(d, d + 2), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBox old) => old.color != color;
}

/// Asks for a date, by default a due date from today up to five years
/// ahead, starting on [initial] or a week from [today]. [first], [last] and
/// [helpText] change the range and the heading. Null when the person backs
/// out.
Future<LocalDate?> pickDueDate(
  BuildContext context, {
  required LocalDate today,
  LocalDate? initial,
  LocalDate? first,
  LocalDate? last,
  String helpText = 'Due by',
}) async {
  DateTime at(LocalDate d) => DateTime(d.year, d.month, d.day);
  final picked = await showDatePicker(
    context: context,
    helpText: helpText,
    initialDate: at(initial ?? today.addDays(7)),
    firstDate: at(first ?? today),
    lastDate: last == null
        ? DateTime(today.year + 5, today.month, today.day)
        : at(last),
  );
  return picked == null
      ? null
      : LocalDate(picked.year, picked.month, picked.day);
}
