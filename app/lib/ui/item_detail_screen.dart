import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../social/app_social.dart';
import 'add_item_screen.dart';
import 'counting.dart';
import 'feedback.dart';
import 'kit.dart';
import 'people/together_section.dart';
import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// The item page (UX spec 3.4): a habit (ItemPage.dc.html) shows streaks and
/// a five-week calendar; a chore, task or one-off (ItemChore.dc.html) shows a
/// status card and what was done before. Archived ones dim and offer
/// "Bring it back".
class ItemDetailScreen extends StatelessWidget {
  const ItemDetailScreen({super.key, required this.itemId});
  final String itemId;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final item = c.itemById(itemId);
    if (item == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: UiIcon.everything,
          title: 'Not found',
          body: 'This one is no longer here.',
        ),
      );
    }
    final archived = isArchived(item.events);
    final v = c.viewFor(item);
    final slots = v.version.schedule.slots;
    final cover = c.coveringPause(item);
    final canResume = cover != null && cover.itemId == item.id;
    final habit = v.info.trackStreak;
    final doneEntry = c.doneToday(item);
    // Together (v0.2): only when the app has people.
    final social = SocialScope.maybeOf(context);
    final together = social?.together(item);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: LineIcon.ui(UiIcon.back, strokeWidth: 2.2),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          _Menu(
            item: item,
            view: v,
            archived: archived,
            canResume: canResume,
            together: together,
          ),
          const SizedBox(width: Space.x4),
        ],
      ),
      body: Opacity(
        opacity: archived ? 0.6 : 1,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x4,
            Space.margin,
            140,
          ),
          children: [
            if (together != null) ...[
              TogetherChip(view: together),
              const SizedBox(height: Space.x12),
            ],
            // A list gives its children the full width; the square keeps its own.
            Align(
              alignment: Alignment.centerLeft,
              child: IconSquare(
                iconKey: item.icon,
                colourKey: item.colour,
                size: 52,
              ),
            ),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(item.name, style: t.largeTitle),
            ),
            const SizedBox(height: 10),
            Text(
              [
                if (together != null && !together.waiting)
                  togetherSchedules(together)
                else
                  versionSentence(v.version),
                if (slots.isNotEmpty) slotsSentence(slots).toLowerCase(),
              ].join(' · '),
              style: t.body.copyWith(color: colors.inkSecondary),
            ),
            if (cover != null) ...[
              const SizedBox(height: 18),
              _PausedCard(
                text: cover.to == null
                    ? 'Paused until you resume'
                    : 'Paused until ${formatDate(cover.to!, c.today)}',
                onResume: canResume ? () => c.resume(item) : null,
              ),
            ],
            // FP3: kept and counted in history, but no longer on the schedule.
            if (v.unmatchedLogs > 0) ...[
              const SizedBox(height: Space.x8),
              Text(
                v.unmatchedLogs == 1
                    ? '1 time you logged is for a day no longer on the '
                          'schedule, so it doesn’t count.'
                    : '${v.unmatchedLogs} times you logged are for days no '
                          'longer on the schedule, so they don’t count.',
                key: const ValueKey('unmatched-logs'),
                style: t.footnote,
              ),
            ],
            const SizedBox(height: 18),
            if (together != null) ...[
              TogetherSection(view: together, me: social!.me),
              const SizedBox(height: 18),
            ] else if (social != null && !archived) ...[
              AddSomeoneEntry(item: item),
              const SizedBox(height: 18),
            ],
            if (habit) ...[
              _Stats(view: v),
              const SizedBox(height: 18),
              _Calendar(item: item, view: v),
            ] else ...[
              _StatusCard(view: v, doneToday: doneEntry != null),
              const SizedBox(height: 18),
              _DoneBefore(item: item, view: v),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                child: Text(
                  v.info.onMiss == OnMiss.overdue
                      ? 'Chores never count as missed and have no streak. '
                            'Late is fine; the next one is set from the day '
                            'you actually do it.'
                      : 'A missed one counts as missed. Skip it if it does '
                            'not apply.',
                  style: t.subhead,
                ),
              ),
            ],
            _ComingUp(view: v),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            14,
            Space.margin,
            Space.x12,
          ),
          child: archived
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Archived. It is off Today and Everything; its history '
                      'is kept.',
                      textAlign: TextAlign.center,
                      style: t.subhead
                          .weight(FontWeight.w700)
                          .copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: Space.x8),
                    TendButton(
                      key: const ValueKey('restore'),
                      label: 'Bring it back',
                      tone: TendButtonTone.ink,
                      onPressed: () => c.unarchive(item),
                    ),
                  ],
                )
              : Row(
                  children: [
                    if (together != null && !together.waiting) ...[
                      CheerButton(view: together),
                      const SizedBox(width: Space.x12),
                    ],
                    Expanded(
                      child: _DoneButton(
                        view: v,
                        doneEntry: doneEntry,
                        habit: habit,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The ⋯ menu: Edit, Pause or Resume, Log another day, Export, Leave (a
/// Together item), Archive or Bring it back.
class _Menu extends StatelessWidget {
  const _Menu({
    required this.item,
    required this.view,
    required this.archived,
    required this.canResume,
    this.together,
  });

  final Item item;
  final ItemView view;
  final bool archived;
  final bool canResume;
  final TogetherView? together;

  Future<void> _export(BuildContext context) async {
    final c = TendScope.read(context);
    final files = TendScope.filesOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final slug = item.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final name = 'tend-${slug.isEmpty ? 'item' : slug}-${c.today.toIso()}.json';
    String? message;
    try {
      if (await files.saveText(name, c.exportItemJson(item))) {
        message = 'Saved $name';
      }
    } catch (_) {
      message = 'Couldn’t save the file.';
    }
    if (message == null) return;
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _archive(BuildContext context) async {
    final c = TendScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await c.archive(item);
    nav.pop();
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Archived ${item.name}'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => c.unarchive(item),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    PopupMenuItem<String> entry(String value, String label, {Color? color}) =>
        PopupMenuItem<String>(
          key: ValueKey('menu-$value'),
          value: value,
          height: 46,
          child: Text(label, style: t.callout.copyWith(color: color)),
        );
    return PopupMenuButton<String>(
      key: const ValueKey('item-menu'),
      tooltip: 'More actions',
      icon: Icon(Icons.more_horiz, color: colors.ink),
      position: PopupMenuPosition.under,
      onSelected: (v) async {
        switch (v) {
          case 'edit':
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AddItemScreen(existing: item),
                fullscreenDialog: true,
              ),
            );
          case 'pause':
            await pauseFlow(context, item);
          case 'resume':
            await c.resume(item);
          case 'earlier':
            await logEarlier(context, view);
          case 'export':
            await _export(context);
          case 'archive':
            await _archive(context);
          case 'restore':
            await c.unarchive(item);
          case 'leave':
            await leaveTogether(context, together!);
        }
      },
      itemBuilder: (_) => [
        if (!archived) ...[
          entry('edit', 'Edit'),
          canResume ? entry('resume', 'Resume') : entry('pause', 'Pause'),
          entry('earlier', 'Log another day'),
        ],
        entry('export', 'Export'),
        if (together != null) entry('leave', 'Leave'),
        archived
            ? entry('restore', 'Bring it back')
            : entry('archive', 'Archive', color: colors.danger),
      ],
    );
  }
}

class _PausedCard extends StatelessWidget {
  const _PausedCard({required this.text, this.onResume});
  final String text;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    return TendCard(
      padding: const EdgeInsets.only(left: Space.x16),
      child: Row(
        children: [
          LineIcon.ui(
            UiIcon.pause,
            size: 18,
            color: colors.inkSecondary,
            strokeWidth: 2.4,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: t.chip.copyWith(color: colors.inkSecondary),
            ),
          ),
          if (onResume != null)
            Pressable(
              key: const ValueKey('resume'),
              onTap: onResume,
              dim: 0.4,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.x16,
                  vertical: 14,
                ),
                child: Text(
                  'Resume',
                  style: t.chip
                      .weight(FontWeight.w800)
                      .copyWith(color: colors.accentText),
                ),
              ),
            )
          else
            const SizedBox(height: 52),
        ],
      ),
    );
  }
}

/// Current streak (on the item's colour), best streak, and this month.
class _Stats extends StatelessWidget {
  const _Stats({required this.view});
  final ItemView view;

  /// Completed out of the periods judged this month so far; skipped ones do
  /// not count either way. Null before any is judged.
  int? _monthPercent() {
    final today = view.today;
    var done = 0;
    var judged = 0;
    for (final p in view.periods) {
      final start = p.occurrence.periodStart;
      if (start.year != today.year || start.month != today.month) continue;
      switch (p.result.state) {
        case PeriodState.completed:
          done++;
          judged++;
        case PeriodState.partial || PeriodState.failed:
          judged++;
        default:
      }
    }
    return judged == 0 ? null : (done * 100 / judged).round();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final hue = ItemPalette.of(view.item.colour);
    final month = _monthPercent();
    Widget stat(String value, String label, {bool filled = false}) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(Space.x12),
        decoration: BoxDecoration(
          color: filled ? hue : colors.card,
          borderRadius: Corner.radius(Corner.md),
        ),
        child: Semantics(
          label: '$value $label',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RollingText(
                value,
                style: t.numeral.copyWith(
                  fontSize: 26,
                  color: filled ? colors.card : colors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: t.label.copyWith(
                  color: filled
                      ? colors.card.withValues(alpha: 0.9)
                      : colors.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final per = view.info.trackStreak ? _unitOf(view) : 'day';
    return Row(
      children: [
        stat('${view.streak.current}', '$per streak', filled: true),
        const SizedBox(width: Space.x8),
        stat('${view.streak.best}', 'best streak'),
        const SizedBox(width: Space.x8),
        stat(month == null ? '–' : '$month%', 'this month'),
      ],
    );
  }

  static String _unitOf(ItemView v) {
    final rule = v.version.schedule.rule;
    if (rule is PeriodQuota) {
      return rule.period == QuotaPeriod.week ? 'week' : 'month';
    }
    if (rule is Every && rule.unit == EveryUnit.week) return 'week';
    return 'day';
  }
}

const _monthNames = [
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

/// Five weeks ending this week, starting on the week-start day (N4). Done
/// days in the item's colour, partly done ones in a light shade of it, missed
/// grey, paused dashed, today outlined. Tapping a past day that is missed or
/// partly done logs it, or the rest of it, for that day.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.item, required this.view});
  final Item item;
  final ItemView view;

  Future<void> _fix(BuildContext context, LocalDate day, {num? left}) async {
    final c = TendScope.read(context);
    num? amount;
    if (countedTrack(view) != null) {
      amount = await askAmount(context, view, left: left);
      if (amount == null || amount <= 0 || !context.mounted) return;
    }
    final entry = await c.markDoneOn(view, day, amount: amount);
    if (!context.mounted) return;
    if (entry == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(c.whyNotLoggedOn(view, day))));
      return;
    }
    showUndo(
      context,
      'Logged ${item.name} for ${formatDate(day, c.today)}',
      () => c.undo(entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final today = c.today;
    final weekStart = c.settings.weekStart;
    final start = weekStartOf(today, weekStart).addDays(-28);
    final end = start.addDays(34);
    final done = c.doneDays(item, days: 36);
    final partly = partlyDoneDays(view);
    final paused = c.pausedDays(item, days: 36);
    final itemStart = item.versions
        .map((v) => v.effectiveFrom)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final hue = ItemPalette.of(item.colour);
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final title = start.month == end.month
        ? _monthNames[start.month - 1]
        : '${_monthNames[start.month - 1]} – ${_monthNames[end.month - 1]}';

    return TendCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(title, style: t.headline)),
              Text('Tap a day to fix it', style: t.label),
            ],
          ),
          const SizedBox(height: Space.x12),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            children: [
              for (var i = 0; i < 7; i++)
                Center(
                  child: Text(
                    letters[(weekStart - 1 + i) % 7],
                    style: t.caption.copyWith(letterSpacing: 0),
                  ),
                ),
              for (var i = 0; i < 35; i++)
                Builder(
                  builder: (context) {
                    final day = start.addDays(i);
                    final future = day.isAfter(today);
                    final isToday = day == today;
                    final left = partly[day];
                    final isPartly = left != null;
                    final isDone = !isPartly && done.contains(day);
                    final isPaused =
                        !isPartly && !isDone && paused.contains(day);
                    final before = day.isBefore(itemStart);
                    final missed =
                        !future &&
                        !isToday &&
                        !isDone &&
                        !isPartly &&
                        !isPaused &&
                        !before;
                    final canFix = missed || (isPartly && !isToday);
                    final kind = isDone
                        ? 'done'
                        : isPartly
                        ? 'partly done'
                        : isToday
                        ? 'today'
                        : isPaused
                        ? 'paused'
                        : future || before
                        ? 'coming'
                        : 'missed';
                    final bg = isDone
                        ? hue
                        : isPartly
                        ? ItemPalette.partOf(item.colour)
                        : missed
                        ? colors.hairline
                        : isToday || isPaused
                        ? colors.card
                        : Colors.transparent;
                    final fg = isDone
                        ? colors.card
                        : isPartly
                        ? colors.ink
                        : isToday
                        ? hue
                        : future || before
                        ? colors.muted
                        : colors.inkSecondary;
                    final cell = Container(
                      key: ValueKey('grid-${day.toIso()}'),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(9),
                        border: isToday && !isDone
                            ? Border.all(color: hue, width: 2)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${day.day}',
                        style: t.caption.copyWith(letterSpacing: 0, color: fg),
                      ),
                    );
                    return Semantics(
                      label: '${day.day} ${_monthNames[day.month - 1]}, $kind',
                      button: canFix,
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: canFix
                            ? () => _fix(context, day, left: left)
                            : null,
                        child: isPaused
                            ? CustomPaint(
                                foregroundPainter: _DashedBox(colors.muted),
                                child: cell,
                              )
                            : cell,
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: Space.x12),
          Wrap(
            spacing: 14,
            runSpacing: Space.x4,
            children: [
              _Key(fill: hue, label: 'Done'),
              if (partly.isNotEmpty)
                _Key(
                  fill: ItemPalette.partOf(item.colour),
                  label: 'Partly done',
                ),
              _Key(fill: colors.hairline, label: 'Missed'),
              _Key(fill: colors.card, dashed: colors.muted, label: 'Paused'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.fill, required this.label, this.dashed});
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
        borderRadius: BorderRadius.circular(3),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dashed == null
            ? box
            : CustomPaint(foregroundPainter: _DashedBox(dashed!), child: box),
        const SizedBox(width: 5),
        Text(label, style: context.type.label.weight(FontWeight.w600)),
      ],
    );
  }
}

class _DashedBox extends CustomPainter {
  _DashedBox(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.5),
      Radius.circular(size.shortestSide < 20 ? 3 : 9),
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
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

/// The chore status card: waiting on a soft tint, or done on the item's
/// colour (ItemChore.dc.html).
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.view, required this.doneToday});
  final ItemView view;
  final bool doneToday;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final today = view.today;
    final hue = ItemPalette.of(view.item.colour);
    final last = view.lastDone == null
        ? null
        : 'last done ${formatDate(view.lastDone!, today)}';
    final next = view.nextDue == null
        ? null
        : 'Next one by ${formatDate(view.nextDue!, today)}';
    final (
      String title,
      String? line,
      Color bg,
      bool filled,
    ) = doneToday && !view.isDue
        ? ('Done today', next, hue, true)
        : view.isOverdue && view.overdueSince != null
        ? (
            'Waiting since ${formatDate(view.overdueSince!, today)}',
            last,
            colors.waitingTint,
            false,
          )
        : view.isDue
        ? ('Due today', last, colors.waitingTint, false)
        : (
            view.nextDue == null
                ? 'Nothing due'
                : 'Next: ${formatDate(view.nextDue!, today)}',
            last,
            colors.card,
            false,
          );
    return TendCard(
      color: bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: t.title2.copyWith(color: filled ? colors.card : colors.ink),
          ),
          if (line != null) ...[
            const SizedBox(height: Space.x4),
            Text(
              line,
              style: t.subhead.copyWith(
                fontSize: 14,
                color: filled
                    ? colors.card.withValues(alpha: 0.9)
                    : bg == colors.waitingTint
                    ? colors.warning
                    : colors.inkSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Done before": the last few times, with how late each one was.
class _DoneBefore extends StatelessWidget {
  const _DoneBefore({required this.item, required this.view});
  final Item item;
  final ItemView view;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final today = c.today;
    final hue = ItemPalette.of(item.colour);
    final days = c.doneDays(item, days: 3650).toList()
      ..sort((a, b) => b.compareTo(a));
    final shown = days.take(5).toList();
    String note(LocalDate day, int i) {
      if (i == days.length - 1) return 'first time';
      for (final p in view.periods) {
        if (!p.occurrence.contains(day)) continue;
        final due = p.occurrence.dueOn;
        if (due == null || !day.isAfter(due)) return 'on time';
        final late = due.daysUntil(day);
        return late == 1 ? '1 day late' : '$late days late';
      }
      return '';
    }

    return TendCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.x16,
              Space.x16,
              Space.x16,
              Space.x8,
            ),
            child: Text('Done before', style: t.headline),
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.x16,
                0,
                Space.x16,
                Space.x16,
              ),
              child: Text('Not done yet', style: t.subhead),
            ),
          for (var i = 0; i < shown.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x16,
                vertical: Space.x12,
              ),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.rowLine)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hue,
                    ),
                    alignment: Alignment.center,
                    child: LineIcon.ui(
                      UiIcon.tick,
                      size: 14,
                      color: colors.card,
                      strokeWidth: 3.2,
                    ),
                  ),
                  const SizedBox(width: Space.x12),
                  Expanded(
                    child: Text(formatDate(shown[i], today), style: t.callout),
                  ),
                  Text(
                    note(shown[i], days.indexOf(shown[i])),
                    style: t.subhead,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The next five dates as small cards.
class _ComingUp extends StatelessWidget {
  const _ComingUp({required this.view});
  final ItemView view;

  static const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final dates = c.nextDatesOf(view);
    if (dates.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: Space.x4),
            child: Semantics(
              header: true,
              child: Text('Coming up', style: t.headline),
            ),
          ),
          const SizedBox(height: Space.x8),
          Row(
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: Space.x8),
                Expanded(
                  child: i < dates.length
                      ? TendCard(
                          padding: const EdgeInsets.symmetric(
                            vertical: Space.x8,
                          ),
                          child: Semantics(
                            label: formatDate(dates[i], c.today),
                            excludeSemantics: true,
                            child: Column(
                              children: [
                                Text(
                                  dates[i] == c.today
                                      ? 'Today'
                                      : _days[dates[i].weekday0],
                                  style: t.caption.copyWith(letterSpacing: 0),
                                ),
                                Text('${dates[i].day}', style: t.title3),
                              ],
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The one big button: done for today, or tap to undo.
class _DoneButton extends StatelessWidget {
  const _DoneButton({
    required this.view,
    required this.doneEntry,
    required this.habit,
  });

  final ItemView view;
  final Entry? doneEntry;
  final bool habit;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final item = view.item;
    final hue = ItemPalette.of(item.colour);
    final colors = context.colors;
    final isDone = doneEntry != null && !view.isDue;
    final isCount = countsEachTap(view);
    final label = isDone
        ? 'Done today · tap to undo'
        : isCount && view.isDue
        ? 'Add one'
        : habit
        ? 'Done for today'
        : 'Done';
    return Pressable(
      key: const ValueKey('item-done'),
      haptic: true,
      pressedScale: 0.97,
      minSize: Dim.button,
      onTap: !isDone && !view.isDue
          ? null
          : () async {
              if (isDone) {
                await c.undo(doneEntry!);
              } else {
                await doneWithUndo(context, view);
              }
            },
      child: AnimatedContainer(
        duration: reduceMotion(context) ? Duration.zero : Fade.fill,
        height: Dim.button,
        decoration: BoxDecoration(
          color: isDone
              ? hue
              : view.isDue
              ? colors.ink
              : colors.hairline,
          borderRadius: Corner.radius(Corner.md),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            LineIcon.ui(
              UiIcon.tick,
              size: 22,
              strokeWidth: 2.8,
              color: isDone || view.isDue ? colors.card : colors.inkSecondary,
            ),
            const SizedBox(width: Space.x8),
            Text(
              isDone || view.isDue ? label : 'Nothing due today',
              style: context.type.button.copyWith(
                color: isDone || view.isDue ? colors.card : colors.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
