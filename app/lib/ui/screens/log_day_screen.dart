import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../feedback.dart';
import '../kit/dates.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'amount_sheet.dart';

/// "I did it on another day" (UX spec 3.2, LogDay.dc.html): a month calendar
/// that goes back to the month the item started (QS53). Done days are filled with the item's colour, missed
/// days are grey and tappable; today and later are not here. A line says
/// what logging will do before it happens.
class LogDayScreen extends StatefulWidget {
  const LogDayScreen({super.key, required this.itemId});
  final String itemId;

  @override
  State<LogDayScreen> createState() => _LogDayScreenState();
}

class _LogDayScreenState extends State<LogDayScreen> {
  /// The first day of the month on show.
  late LocalDate _month;
  LocalDate? _picked;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final today = TendScope.read(context).today;
    _month = LocalDate(today.year, today.month, 1);
  }

  Future<void> _save(ItemView view) async {
    final date = _picked;
    if (date == null || _saving) return;
    final c = TendScope.read(context);
    num? amount;
    if (countedTrack(view) != null && kindOf(view.version) != HabitKind.stop) {
      amount = await askAmount(context, view, left: partlyDoneDays(view)[date]);
      if (amount == null || amount <= 0 || !mounted) return;
    }
    setState(() => _saving = true);
    final entry = await c.markDoneOn(view, date, amount: amount);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _picked = null;
    });
    if (entry == null) {
      showMessage(context, notLoggableText(c.reads.whyNotLoggable(view, date)));
      return;
    }
    showUndo(
      context,
      withWin(
        c,
        view,
        'Logged ${view.item.name} for ${formatDate(date, c.today)}',
      ),
      () => c.undo(entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final item = c.reads.itemById(widget.itemId);
    if (item == null) return const Scaffold();
    final view = c.reads.viewFor(item);
    final today = c.today;
    // Any day since the item started can be logged (QS53).
    final start = item.firstStart;
    final avoided = isAvoided(item);
    final done = avoided
        ? useDays(view).toSet()
        : c.reads.doneDays(item, days: null);
    final partly = partlyDoneDays(view);
    final hue = ItemPalette.of(item.colour);
    final thisMonth = LocalDate(today.year, today.month, 1);
    final firstMonth = LocalDate(start.year, start.month, 1);
    final canNext = _month.isBefore(thisMonth);
    final canPrev = firstMonth.isBefore(_month);

    // The grid starts on the person's week start (T2).
    final weekStart = c.settings.weekGrid.weekStartOn(today);
    final lead = WeekGrid.daysIntoRow(_month, weekStart);
    final days = _month.lastOfMonth.day;

    final picked = _picked;
    final pickedName = picked == null ? null : formatDate(picked, today);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          avoided ? 'It was on another day' : 'I did it on another day',
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.pageEnd,
        ),
        children: [
          SheetHeader(
            title: item.name,
            subtitle: avoided ? 'Pick the day' : 'Pick the day you did it',
            iconKey: item.icon,
            colourKey: item.colour,
          ),
          const SizedBox(height: Space.x16),
          TendCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${monthName(_month.month)} ${_month.year}',
                        style: t.headline,
                      ),
                    ),
                    _MonthButton(
                      label: 'Earlier month',
                      icon: UiIcon.back,
                      onTap: canPrev
                          ? () => setState(() {
                              _month = _month.addMonths(-1);
                              _picked = null;
                            })
                          : null,
                    ),
                    const SizedBox(width: Space.x4),
                    _MonthButton(
                      label: 'Later month',
                      icon: UiIcon.open,
                      onTap: canNext
                          ? () => setState(() {
                              _month = _month.addMonths(1);
                              _picked = null;
                            })
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: Space.x12),
                DayGrid(
                  weekStart: weekStart,
                  cellAspectRatio: 1.05,
                  cells: [
                    for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                    for (var d = 1; d <= days; d++)
                      _dayCell(
                        context,
                        LocalDate(_month.year, _month.month, d),
                        item: item,
                        today: today,
                        done: done,
                        partly: partly,
                        hue: hue,
                      ),
                  ],
                ),
                const SizedBox(height: Space.x12),
                Wrap(
                  spacing: Space.x12,
                  runSpacing: Space.x4,
                  children: [
                    DayKey(
                      fill: hue,
                      label: avoided ? 'Logged' : 'Already done',
                    ),
                    if (partly.isNotEmpty)
                      DayKey(
                        fill: ItemPalette.partOf(item.colour),
                        label: 'Partly done',
                      ),
                    DayKey(
                      fill: colors.hairline,
                      label: avoided ? 'Nothing logged' : 'Missed',
                    ),
                    Text(
                      'Back to ${plainDate(start)}',
                      style: t.label.weight(FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.x16),
          TendCard(
            child: Text(
              avoided
                  ? picked == null
                        ? 'Tap a day to log it there. Today is not here; use '
                              'the tile on Today for that.'
                        : 'It counts for $pickedName. Today stays as it is.'
                  : picked == null
                  ? '${partly.isEmpty ? 'Grey days were missed. Tap one to mark it done.' : 'Grey days were missed, light ones partly done. Tap one to log it.'} Today '
                        'and future days are not here; tap the tile on Today '
                        'for those.'
                  : 'It counts for $pickedName, the day it was due. Today '
                        'stays as it is.',
              style: t.body,
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x16,
            Space.margin,
            Space.x12,
          ),
          child: TendButton(
            key: const ValueKey('log-save'),
            tone: TendButtonTone.ink,
            label: picked == null
                ? 'Pick a day'
                : avoided
                ? 'Log it for $pickedName'
                : partly.containsKey(picked)
                ? 'Log more for $pickedName'
                : 'Mark $pickedName done',
            onPressed: picked == null || _saving ? null : () => _save(view),
          ),
        ),
      ),
    );
  }

  Widget _dayCell(
    BuildContext context,
    LocalDate date, {
    required Item item,
    required LocalDate today,
    required Set<LocalDate> done,
    required Map<LocalDate, num> partly,
    required Color hue,
  }) {
    final colors = context.colors;
    final t = context.type;
    final state = TendScope.read(context).reads
        .dayState(item, date, done, partly: partly);
    final isToday = date == today;
    final isDone = state == DayState.done;
    // Only a missed day can be logged; a paused one had nothing due (QS74).
    // A limit can have more on a day that has some.
    final avoided = isAvoided(item);
    // So can what is left of a partly done one.
    final isPartly = state == DayState.partly;
    final more = (avoided && isDone) || isPartly;
    final off = state != DayState.missed && !(more && !isToday);
    final picked = date == _picked;
    final bg = picked
        ? colors.ink
        : isDone
        ? hue
        : isPartly
        ? ItemPalette.partOf(item.colour)
        : off
        ? Colors.transparent
        : colors.hairline;
    final fg = picked || isDone
        ? colors.card
        : off && !isPartly
        ? colors.muted
        : colors.ink;
    final name = '${date.day} ${monthName(date.month)}';
    final pick = off
        ? null
        : () => setState(() => _picked = picked ? null : date);
    // excludeSemantics drops the detector's own action, so the tap is given
    // here too, for screen readers (QS70).
    return Semantics(
      label: switch (state) {
        DayState.done => avoided ? '$name, logged' : '$name, already done',
        DayState.partly => '$name, partly done',
        DayState.paused => '$name, paused',
        DayState.missed => avoided ? '$name, nothing logged' : '$name, missed',
        DayState.today || DayState.coming => '$name, not available',
      },
      selected: picked,
      button: !off,
      onTap: pick,
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('log-day-${date.toIso()}'),
        onTap: pick,
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: Corner.radius(Corner.sm),
            border: isToday ? Border.all(color: hue, width: 2) : null,
          ),
          alignment: Alignment.center,
          child: Text(
            '${date.day}',
            style: t.subhead.weight(FontWeight.w700).copyWith(color: fg),
          ),
        ),
      ),
    );
  }
}

class _MonthButton extends StatelessWidget {
  const _MonthButton({required this.label, required this.icon, this.onTap});
  final String label;
  final UiIcon icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        pressedScale: 0.92,
        child: Container(
          width: Space.hit,
          height: Space.hit,
          decoration: BoxDecoration(
            color: colors.field,
            borderRadius: Corner.radius(Corner.sm),
          ),
          alignment: Alignment.center,
          child: LineIcon.ui(icon, size: 18, strokeWidth: 2.4),
        ),
      ),
    );
  }
}
