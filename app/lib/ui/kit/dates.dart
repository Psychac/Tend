import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import 'kit.dart';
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
    this.cellHeight,
    this.gap = Space.x8,
  });
  final int weekStart;
  final List<Widget> cells;
  final double cellAspectRatio;

  /// A fixed height for every cell, in place of [cellAspectRatio].
  final double? cellHeight;

  /// Between the cells of a row; 0 lets days join.
  final double gap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return GridView(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: Space.x8,
        crossAxisSpacing: gap,
        childAspectRatio: cellAspectRatio,
        mainAxisExtent: cellHeight,
      ),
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

/// How a day is drawn on [FiveWeeks].
enum DayMark {
  /// Just its number: coming, not due, or a miss that ended a streak.
  plain,

  /// Done or kept. Days in a row join into one band.
  band,

  /// Missed, and the streak went on over it (K8): a thin line that ties the
  /// bands on either side together.
  link,

  /// Partly done.
  part,

  /// Paused.
  paused,

  /// A use over the limit, or a slip.
  over,
}

/// One day on [FiveWeeks]: what it is, and what a tap does.
class DayCell {
  const DayCell({
    required this.mark,
    required this.said,
    this.quiet = false,
    this.noted = false,
    this.onTap,
  });
  final DayMark mark;

  /// How it went, as it is read out; empty when there is nothing to say.
  final String said;

  /// Outside what is counted: still to come, or before it began.
  final bool quiet;
  final bool noted;
  final VoidCallback? onTap;
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.cell,
    required this.look,
    required this.isToday,
    required this.joinsLeft,
    required this.joinsRight,
  });
  final LocalDate day;
  final DayCell cell;
  final ItemLook look;
  final bool isToday;
  final bool joinsLeft;
  final bool joinsRight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final band = cell.mark == DayMark.band;
    final over = cell.mark == DayMark.over;
    const round = Radius.circular(Dim.calendarDay / 2);
    final ink = over
        ? c.onInk
        : cell.quiet
        ? c.muted
        : band || isToday || cell.mark == DayMark.part
        ? c.ink
        : c.inkSecondary;
    final number = Text(
      '${day.day}',
      style: (band || isToday ? t.chip.weight(FontWeight.w800) : t.chip)
          .copyWith(color: ink),
    );
    Widget body = Container(
      key: ValueKey('grid-${day.toIso()}'),
      decoration: BoxDecoration(
        color: switch (cell.mark) {
          DayMark.band => look.band(context),
          _ => null,
        },
        borderRadius: BorderRadius.horizontal(
          left: joinsLeft ? Radius.zero : round,
          right: joinsRight ? Radius.zero : round,
        ),
      ),
      alignment: Alignment.center,
      // As wide as the day, so a line reaches the bands beside it.
      child: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (cell.mark == DayMark.link)
              Positioned.fill(
                child: Center(
                  child: Container(
                    width: double.infinity,
                    height: Space.x4,
                    color: look.band(context),
                  ),
                ),
              ),
            if (cell.mark == DayMark.link)
              ColoredBox(
                color: c.paper,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                  child: number,
                ),
              )
            else
              Container(
                width: Dim.calendarDay,
                height: Dim.calendarDay,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: switch (cell.mark) {
                    DayMark.over => c.inkSecondary,
                    DayMark.part => look.part,
                    _ => null,
                  },
                  border: isToday
                      ? Border.all(color: look.line, width: 2)
                      : null,
                ),
                child: number,
              ),
            if (cell.noted)
              Align(
                alignment: const Alignment(0, 0.8),
                child: Container(
                  width: Space.x4,
                  height: Space.x4,
                  decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
                ),
              ),
          ],
        ),
      ),
    );
    if (cell.mark == DayMark.paused) {
      body = CustomPaint(foregroundPainter: DashedRing(c.muted), child: body);
    }
    // excludeSemantics drops the detector's own action, so the tap is given
    // here too, for screen readers (QS70).
    return Semantics(
      label: [
        '${day.day} ${monthName(day.month)}',
        if (cell.said.isNotEmpty) cell.said,
        if (cell.noted) 'has a note',
      ].join(', '),
      button: cell.onTap != null,
      onTap: cell.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: cell.onTap,
        child: body,
      ),
    );
  }
}

/// An item page's history (Habit.dc.html): five weeks ending this week,
/// starting on the week-start day (N4), on the page itself. Days done in a
/// row join into bands, so a rhythm shows rather than a wall of boxes.
class FiveWeeks extends StatelessWidget {
  const FiveWeeks({
    super.key,
    required this.today,
    required this.grid,
    required this.look,
    required this.cell,
    this.hint,
  });
  final LocalDate today;
  final WeekGrid grid;
  final ItemLook look;
  final DayCell Function(LocalDate day) cell;
  final String? hint;

  /// The first day shown.
  static LocalDate startOf(LocalDate today, WeekGrid grid) =>
      grid.rowStartOf(today).addDays(-28);

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final start = startOf(today, grid);
    final cells = [for (var i = 0; i < 35; i++) cell(start.addDays(i))];
    bool banded(int i) => cells[i].mark == DayMark.band;
    final marks = {for (final c in cells) c.mark};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The hint goes under the dates when large text leaves no room.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: Space.x8,
          children: [
            Text(
              '${start.day} ${monthName(start.month)} to today',
              style: t.headline,
            ),
            if (hint case final hint?) Text(hint, style: t.subhead),
          ],
        ),
        const SizedBox(height: Space.x8),
        DayGrid(
          weekStart: grid.weekStartOn(today),
          gap: 0,
          cellHeight: Dim.calendarDay,
          cells: [
            for (final (i, c) in cells.indexed)
              _Day(
                day: start.addDays(i),
                cell: c,
                look: look,
                isToday: start.addDays(i) == today,
                joinsLeft: banded(i) && i % 7 > 0 && banded(i - 1),
                joinsRight: banded(i) && i % 7 < 6 && banded(i + 1),
              ),
          ],
        ),
        // Only the marks that do not explain themselves, when they are there.
        for (final (mark, words) in const [
          (DayMark.link, 'A line is a day you missed and the streak forgave'),
          (DayMark.part, 'A lighter circle is a day partly done'),
          (DayMark.paused, 'A dashed circle is a paused day'),
        ])
          if (marks.contains(mark))
            Padding(
              padding: const EdgeInsets.only(top: Space.x8),
              child: Text(words, style: t.subhead),
            ),
      ],
    );
  }
}

/// A day's band on a calendar: the item's colour, light enough for ink.
extension DayBand on ItemLook {
  Color band(BuildContext context) => line.withValues(
    alpha: Theme.of(context).brightness == Brightness.dark ? 0.38 : 0.18,
  );
}

/// A dashed circle, for a paused day.
class DashedRing extends CustomPainter {
  DashedRing(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Path()
      ..addOval(
        Rect.fromCircle(
          center: size.center(Offset.zero),
          radius: size.shortestSide / 2 - 1,
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    for (final m in ring.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedRing old) => old.color != color;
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
