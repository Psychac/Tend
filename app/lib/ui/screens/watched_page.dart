import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/dates.dart';
import '../kit/kit.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'amount_sheet.dart';
import 'note_sheet.dart';

// The parts of the item page that a limit and something to stop have of their
// own (UX spec 3.10): the numbers, and the calendar.

/// A limit: its streak of kept periods, the best, and the average. Something to
/// stop: the days so far, the longest, and how many of the last 28 were
/// without (AV1), since a slip after a good month leaves the first at 0.
class WatchedStats extends StatelessWidget {
  const WatchedStats({super.key, required this.view});
  final ItemView view;

  @override
  Widget build(BuildContext context) {
    final look = context.itemLook(view.item.colour);
    if (kindOf(view.version) == HabitKind.stop) {
      final s = stopCountOf(view);
      return StatCards(
        key: const ValueKey('watched-stats'),
        look: look,
        stats: [
          ('${s.days}', s.days == 1 ? 'day so far' : 'days so far'),
          ('${s.longest}', 'the longest'),
          (
            '${s.recentKept}',
            s.recentDays == 1
                ? 'of 1 day without'
                : 'of the last ${s.recentDays} days',
          ),
        ],
      );
    }
    final average = averageUse(view);
    final per = limitPeriodOf(view);
    return StatCards(
      key: const ValueKey('watched-stats'),
      look: look,
      stats: [
        // The same streak as any habit's, one miss forgiven (K4), so the same
        // words: "in a row" would not be true.
        (
          '${view.streak.current}',
          '${per == null ? 'day' : quotaPeriodWord(per)} streak',
        ),
        ('${view.streak.best}', 'best streak'),
        (
          average == null
              ? '–'
              : formatAmount(num.parse(average.toStringAsFixed(1))),
          'average a ${per == null ? 'day' : quotaPeriodWord(per)}',
        ),
      ],
    );
  }
}

/// Five weeks of a limit, each day kept, over or not known, or of something
/// to stop, with only the slips marked (AV8). Nothing is red. A tap opens the
/// day, and logs nothing by itself.
class WatchedCalendar extends StatelessWidget {
  const WatchedCalendar({
    super.key,
    required this.view,
    required this.archived,
  });
  final ItemView view;
  final bool archived;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final today = c.today;
    final grid = c.settings.weekGrid;
    final start = FiveWeeks.startOf(today, grid);
    final days = watchedDays(view, start, start.addDays(34));
    final noted = {for (final e in notesOf(view, c.userId)) e.occurredOn};
    final look = context.itemLook(view.item.colour);
    final stop = kindOf(view.version) == HabitKind.stop;
    final first = view.item.firstStart;

    return FiveWeeks(
      today: today,
      grid: grid,
      hint: archived ? null : 'Tap a day to change it',
      keys: [
        if (stop)
          DayKey(fill: colors.inkSecondary, label: 'Slipped')
        else ...[
          DayKey(fill: look.fill, label: 'Kept'),
          DayKey(fill: colors.inkSecondary, label: 'Over'),
          DayKey(fill: colors.hairline, label: 'Not known'),
          DayKey(fill: colors.card, dashed: colors.muted, label: 'Paused'),
        ],
      ],
      cell: (day) {
        final how = days[day]!;
        final isToday = day == today;
        final outside = day.isAfter(today) || day.isBefore(first);
        final (fill, ink) = switch (how) {
          WatchedDay.kept => (look.fill, colors.onItem),
          WatchedDay.over ||
          WatchedDay.slipped => (colors.inkSecondary, colors.onInk),
          WatchedDay.unknown => (colors.hairline, colors.inkSecondary),
          WatchedDay.paused => (colors.card, colors.inkSecondary),
          WatchedDay.plain => (
            isToday ? colors.card : Colors.transparent,
            isToday
                ? look.line
                : outside
                ? colors.muted
                : colors.inkSecondary,
          ),
        };
        return DayCell(
          day: day,
          said: watchedDayWord(how),
          fill: fill,
          ink: ink,
          outline: isToday && how == WatchedDay.plain ? look.line : null,
          dashed: how == WatchedDay.paused,
          noted: noted.contains(day),
          onTap: archived || outside || how == WatchedDay.paused
              ? null
              : () => _openDay(context, view, day, how),
        );
      },
    );
  }
}

enum _DayAction { some, none, takeBack, note }

/// One day's sheet: how it went, and what can be put right about it.
Future<void> _openDay(
  BuildContext context,
  ItemView view,
  LocalDate day,
  WatchedDay how,
) async {
  final c = TendScope.read(context);
  final stop = kindOf(view.version) == HabitKind.stop;
  final last = c.reads.lastUseOn(view, day);
  final note = noteEntryOn(view, day, c.userId);
  final period = view.periods
      .where((p) => p.occurrence.contains(day))
      .lastOrNull;
  // "None" is for a day: a week with nothing logged is answered on Today.
  final canSayNone =
      !stop &&
      period != null &&
      limitPeriodOf(view) == null &&
      period.result.state != PeriodState.completed &&
      period.result.progress == 0;
  final rows = [
    // A slip is a day: a second one on it would change nothing.
    if (period != null && !(stop && how == WatchedDay.slipped))
      (
        _DayAction.some,
        UiIcon.add,
        stop ? 'I slipped that day' : 'Add some',
        null,
      ),
    if (canSayNone)
      (_DayAction.none, UiIcon.tick, 'None that day', 'It counts as kept'),
    if (last != null)
      (
        _DayAction.takeBack,
        UiIcon.back,
        stop ? 'Take back the slip' : 'Take back the last one',
        'Logged by mistake',
      ),
    if (note != null)
      (
        _DayAction.note,
        UiIcon.edit,
        note.note == null ? 'Add a note' : 'Change the note',
        note.note != null
            ? oneLine(note.note!)
            : how == WatchedDay.over || how == WatchedDay.slipped
            ? 'What led to it'
            : 'How it went, or what to remember',
      ),
  ];
  final picked = await showTendSheet<_DayAction>(
    context,
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: capitalise(formatDate(day, c.today)),
          subtitle: '${view.item.name} · ${watchedDayLine(view, day, how)}',
        ),
        const SizedBox(height: Space.x8),
        for (final (i, (action, icon, label, subtitle)) in rows.indexed)
          SheetRow(
            key: ValueKey('day-${action.name}'),
            icon: icon,
            label: label,
            subtitle: subtitle,
            last: i == rows.length - 1,
            onTap: () => Navigator.pop(sheet, action),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  switch (picked) {
    case _DayAction.some:
      final amount = stop ? null : await askAmount(context, view);
      if (!context.mounted || (!stop && (amount ?? 0) <= 0)) return;
      final messenger = ScaffoldMessenger.of(context);
      final entry = await c.markDoneOn(view, day, amount: amount);
      if (entry == null) {
        messenger.say(notLoggableText(c.reads.whyNotLoggable(view, day)));
        return;
      }
      messenger.sayUndo(
        c.settings,
        'Logged ${view.item.name} for ${formatDate(day, c.today)}',
        () => c.undo(entry),
      );
    case _DayAction.none:
      await sayNoneWithUndo(context, view, period!.occurrence.key, on: day);
    case _DayAction.takeBack:
      final messenger = ScaffoldMessenger.of(context);
      await c.undo(last!);
      messenger.sayUndo(
        c.settings,
        'Took back the last one',
        () => c.redo(last),
      );
    case _DayAction.note:
      await editNote(context, view.item, day);
  }
}
