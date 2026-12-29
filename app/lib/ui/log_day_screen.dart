import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'counting.dart';
import 'feedback.dart';
import 'kit.dart';
import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// "I did it on another day" (UX spec 3.2, LogDay.dc.html): a month calendar
/// of the last 60 days. Done days are filled with the item's colour, missed
/// days are grey and partly done ones a light shade of the colour, both
/// tappable; today and later are not here. A line says
/// what logging will do before it happens.
class LogDayScreen extends StatefulWidget {
  const LogDayScreen({super.key, required this.itemId});
  final String itemId;

  /// How far back a day can be logged.
  static const daysBack = 60;

  @override
  State<LogDayScreen> createState() => _LogDayScreenState();
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _dayLetters = ['S', 'M', 'T', 'W', 'T', 'F', 'S']; // by weekday0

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

  LocalDate _shiftMonth(LocalDate m, int by) {
    final i = m.year * 12 + (m.month - 1) + by;
    return LocalDate(i ~/ 12, i % 12 + 1, 1);
  }

  Future<void> _save(ItemView view) async {
    final date = _picked;
    if (date == null || _saving) return;
    final c = TendScope.read(context);
    num? amount;
    if (countedTrack(view) != null) {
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
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(c.whyNotLoggedOn(view, date))));
      return;
    }
    showUndo(
      context,
      'Logged ${view.item.name} for ${formatDate(date, c.today)}',
      () => c.undo(entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final item = c.itemById(widget.itemId);
    if (item == null) return const Scaffold();
    final view = c.viewFor(item);
    final today = c.today;
    final oldest = today.addDays(-LogDayScreen.daysBack);
    final start = item.versions
        .map((v) => v.effectiveFrom)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final done = c.doneDays(item, days: LogDayScreen.daysBack + 1);
    final partly = partlyDoneDays(view);
    final hue = ItemPalette.of(item.colour);
    final thisMonth = LocalDate(today.year, today.month, 1);
    final firstMonth = LocalDate(oldest.year, oldest.month, 1);
    final canNext = _month.isBefore(thisMonth);
    final canPrev = firstMonth.isBefore(_month);

    // The grid starts on the person's week start (T2).
    final weekStart0 = c.settings.weekStart % 7; // DateTime 1..7 to 0..6
    final lead = (_month.weekday0 - weekStart0 + 7) % 7;
    final next = _shiftMonth(_month, 1);
    final days = next.addDays(-1).day;

    final picked = _picked;
    final pickedName = picked == null ? null : formatDate(picked, today);

    return Scaffold(
      appBar: AppBar(
        title: const Text('I did it on another day'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          120,
        ),
        children: [
          SheetHeader(
            title: item.name,
            subtitle: 'Pick the day you did it',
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
                        '${_months[_month.month - 1]} ${_month.year}',
                        style: t.headline,
                      ),
                    ),
                    _MonthButton(
                      label: 'Earlier month',
                      icon: UiIcon.back,
                      onTap: canPrev
                          ? () => setState(() {
                              _month = _shiftMonth(_month, -1);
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
                              _month = _shiftMonth(_month, 1);
                              _picked = null;
                            })
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: Space.x12),
                GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.05,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Center(
                        child: Text(
                          _dayLetters[(weekStart0 + i) % 7],
                          style: t.caption.copyWith(letterSpacing: 0),
                        ),
                      ),
                    for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                    for (var d = 1; d <= days; d++)
                      _dayCell(
                        context,
                        LocalDate(_month.year, _month.month, d),
                        today: today,
                        oldest: oldest,
                        start: start,
                        done: done,
                        partly: partly.containsKey(
                          LocalDate(_month.year, _month.month, d),
                        ),
                        hue: hue,
                        part: ItemPalette.partOf(item.colour),
                      ),
                  ],
                ),
                const SizedBox(height: Space.x12),
                Wrap(
                  spacing: 14,
                  runSpacing: Space.x4,
                  children: [
                    _Legend(color: hue, label: 'Already done'),
                    if (partly.isNotEmpty)
                      _Legend(
                        color: ItemPalette.partOf(item.colour),
                        label: 'Partly done',
                      ),
                    _Legend(color: colors.hairline, label: 'Missed'),
                    Text(
                      'Up to ${LogDayScreen.daysBack} days back',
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
              picked == null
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
            14,
            Space.margin,
            Space.x12,
          ),
          child: TendButton(
            key: const ValueKey('log-save'),
            tone: TendButtonTone.ink,
            label: picked == null
                ? 'Pick a day'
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
    required LocalDate today,
    required LocalDate oldest,
    required LocalDate start,
    required Set<LocalDate> done,
    required bool partly,
    required Color hue,
    required Color part,
  }) {
    final colors = context.colors;
    final t = context.type;
    final isToday = date == today;
    final isDone = !partly && done.contains(date);
    final off =
        !date.isBefore(today) ||
        date.isBefore(oldest) ||
        date.isBefore(start) ||
        isDone;
    final picked = date == _picked;
    final bg = picked
        ? colors.ink
        : isDone
        ? hue
        : off
        ? Colors.transparent
        : partly
        ? part
        : colors.hairline;
    final fg = picked || isDone
        ? colors.card
        : off
        ? colors.muted
        : colors.ink;
    final name = '${date.day} ${_months[date.month - 1]}';
    return Semantics(
      label: isDone
          ? '$name, already done'
          : off
          ? '$name, not available'
          : partly
          ? '$name, partly done'
          : '$name, missed',
      selected: picked,
      button: !off,
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('log-day-${date.toIso()}'),
        onTap: off
            ? null
            : () => setState(() => _picked = picked ? null : date),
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

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: context.type.label.weight(FontWeight.w600)),
    ],
  );
}
