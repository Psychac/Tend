import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../social/app_social.dart';
import '../../words/words.dart';
import '../feedback.dart';
import '../kit/dates.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'add_item_screen.dart';
import 'amount_sheet.dart';
import 'line_picker.dart';
import 'note_sheet.dart';
import 'pause_sheet.dart';
import 'people/shared_section.dart';
import 'people/shared_words.dart';
import 'people/together_section.dart';

/// Opens the item's page.
Future<void> openItem(BuildContext context, String itemId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(itemId: itemId)),
    );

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
    final item = c.reads.itemById(itemId);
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
    final v = c.reads.viewFor(item);
    final cover = c.reads.coveringPause(item);
    final canResume = cover != null && cover.itemId == item.id;
    final habit = v.info.trackStreak;
    final next = nextLineOf(v);
    // A day in the history opens its note.
    final noteOn = isArchived(item.events)
        ? null
        : (LocalDate day) => editNote(context, item, day);
    final doneEntry = c.reads.doneToday(item);
    // Together (v0.2): only when the app has people.
    final social = SocialScope.maybeOf(context);
    final together = social?.together(item);
    // Shared (v0.3): done by anyone is done for all.
    final sharing = social?.shared(item);
    final shared = sharing == null || sharing.waiting ? null : sharing;
    final doneByAny = shared == null
        ? doneEntry
        : c.reads.doneTodayByAnyone(item);
    final sharedDone = shared == null || doneByAny == null
        ? null
        : sharedDoneLine(shared, creditOfEntry(v, doneByAny), me: social!.me);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const LineIcon.ui(UiIcon.back, strokeWidth: 2.2),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          _Menu(
            item: item,
            view: v,
            archived: archived,
            canResume: canResume,
            together: together,
            shared: shared,
            creator: item.createdBy == social?.me,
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
            Space.pageEnd + Space.x20,
          ),
          children: [
            if (together != null) ...[
              TogetherChip(view: together),
              const SizedBox(height: Space.x12),
            ],
            if (sharing != null) ...[
              SharedChip(shared: sharing),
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
            const SizedBox(height: Space.x8),
            Semantics(
              header: true,
              child: Text(item.name, style: t.largeTitle),
            ),
            const SizedBox(height: Space.x8),
            Text(
              [
                if (together != null && !together.waiting)
                  togetherSchedules(together)
                else
                  versionSentence(v.version),
                ?timesLine(v.version.schedule, h24: context.clock24),
              ].join(' · '),
              style: t.body.copyWith(color: colors.inkSecondary),
            ),
            if (cover != null) ...[
              const SizedBox(height: Space.x16),
              _PausedCard(
                text: switch (c.reads.backOn(item)) {
                  null => 'Paused until you resume',
                  final back => 'Paused until ${formatDate(back, c.today)}',
                },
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
            const SizedBox(height: Space.x16),
            if (together != null) ...[
              TogetherSection(view: together, me: social!.me),
              const SizedBox(height: Space.x16),
            ] else if (shared == null &&
                social != null &&
                !archived &&
                !isAvoided(item)) ...[
              if (sharing != null) ...[
                const SharedWaiting(),
                const SizedBox(height: Space.x16),
              ],
              AddSomeoneEntry(item: item),
              const SizedBox(height: Space.x16),
            ],
            if (next != null && !archived) ...[
              NextUpCard(
                lines: v.version.schedule.variations!.lines,
                track: mainTrack(v.version),
                nextUp: next,
                onPick: (id) async {
                  if (await c.setNextUp(item, id) || !context.mounted) return;
                  showMessage(context, 'Couldn’t change that.');
                },
              ),
              const SizedBox(height: Space.x16),
            ],
            if (habit) ...[
              _Stats(view: v),
              const SizedBox(height: Space.x16),
              _Calendar(item: item, view: v),
              NotesCard(view: v, canWrite: !archived),
              _SmallWins(view: v),
              if (shared != null) ...[
                const SizedBox(height: Space.x16),
                WhoDidItCard(view: v, onTapMine: noteOn),
              ] else if (next != null) ...[
                const SizedBox(height: Space.x16),
                _DoneBefore(item: item, view: v),
              ],
            ] else ...[
              _StatusCard(
                view: v,
                doneToday: doneByAny != null,
                doneTitle: sharedDone,
              ),
              const SizedBox(height: Space.x16),
              if (shared != null)
                WhoDidItCard(view: v, onTapMine: noteOn)
              else
                _DoneBefore(item: item, view: v),
              NotesCard(view: v, canWrite: !archived),
              const SizedBox(height: Space.x16),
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
            if (shared != null) ...[
              const SizedBox(height: Space.x16),
              SharedNote(shared: shared),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x16,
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
                      style: t.intro.weight(FontWeight.w700),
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
                        doneByOthers: doneEntry == null ? sharedDone : null,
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
/// Together item, or a Shared one someone else made), Archive or Bring it
/// back, and Delete for both (a Shared item's creator, L3).
class _Menu extends StatelessWidget {
  const _Menu({
    required this.item,
    required this.view,
    required this.archived,
    required this.canResume,
    this.together,
    this.shared,
    this.creator = false,
  });

  final Item item;
  final ItemView view;
  final bool archived;
  final bool canResume;
  final TogetherView? together;

  /// Set while someone else is on the item too (12.2).
  final SharedView? shared;

  /// Whether the person made the item.
  final bool creator;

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
      if (await files.saveText(name, c.reads.exportItemJson(item))) {
        message = 'Saved $name';
      }
    } catch (_) {
      message = 'Couldn’t save the file.';
    }
    if (message == null) return;
    messenger.say(message);
  }

  Future<void> _archive(BuildContext context) async {
    final c = TendScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await c.archive(item);
    nav.pop();
    messenger.sayUndo(
      c.settings,
      'Archived ${item.name}${forAll(shared)}',
      () => c.unarchive(item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    PopupMenuItem<_MenuAction> entry(
      _MenuAction value,
      String label, {
      Color? color,
    }) => PopupMenuItem<_MenuAction>(
      key: ValueKey('menu-${value.name}'),
      value: value,
      height: 46,
      child: Text(label, style: t.callout.copyWith(color: color)),
    );
    return PopupMenuButton<_MenuAction>(
      key: const ValueKey('item-menu'),
      tooltip: 'More actions',
      icon: Icon(Icons.more_horiz, color: colors.ink),
      position: PopupMenuPosition.under,
      onSelected: (v) async {
        switch (v) {
          case _MenuAction.edit:
            await openEditor(context, item);
          case _MenuAction.pause:
            await pauseFlow(context, item);
          case _MenuAction.resume:
            await c.resume(item);
          case _MenuAction.earlier:
            await logEarlier(context, view);
          case _MenuAction.export:
            await _export(context);
          case _MenuAction.archive:
            await _archive(context);
          case _MenuAction.restore:
            await c.unarchive(item);
          case _MenuAction.leave:
            if (shared != null) {
              await leaveShared(context, shared!);
            } else {
              await leaveTogether(context, together!);
            }
          case _MenuAction.delete:
            await deleteShared(context, shared!);
        }
      },
      itemBuilder: (_) => [
        if (!archived) ...[
          entry(_MenuAction.edit, 'Edit'),
          canResume
              ? entry(_MenuAction.resume, 'Resume')
              : entry(_MenuAction.pause, 'Pause'),
          entry(_MenuAction.earlier, 'Log another day'),
        ],
        entry(_MenuAction.export, 'Export'),
        if (together != null || (shared != null && !creator))
          entry(_MenuAction.leave, 'Leave'),
        archived
            ? entry(_MenuAction.restore, 'Bring it back')
            : entry(
                _MenuAction.archive,
                'Archive${forAll(shared)}',
                color: colors.danger,
              ),
        if (shared != null && creator)
          entry(_MenuAction.delete, deleteLabel(shared!), color: colors.danger),
      ],
    );
  }
}

/// What the item's menu offers; each one's name is in its key.
enum _MenuAction {
  edit,
  pause,
  resume,
  earlier,
  export,
  archive,
  restore,
  leave,
  delete,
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
          const SizedBox(width: Space.x8),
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
                  vertical: Space.x16,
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
            const SizedBox(height: Space.x48),
        ],
      ),
    );
  }
}

/// Current streak (on the item's colour), best streak, and this month. Shown
/// only for items that keep a streak.
class _Stats extends StatelessWidget {
  const _Stats({required this.view});
  final ItemView view;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final hue = ItemPalette.of(view.item.colour);
    final month = monthPercent(view);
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
                style: t.numeralSmall.copyWith(
                  color: filled ? colors.card : colors.ink,
                ),
              ),
              const SizedBox(height: Space.x2),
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
    return Row(
      children: [
        stat('${view.streak.current}', switch (streakUnitOf(
          view.version.schedule.rule,
        )) {
          final unit? => '${everyUnitWord(unit, 1)} streak',
          null => 'in a row',
        }, filled: true),
        const SizedBox(width: Space.x8),
        stat('${view.streak.best}', 'best streak'),
        const SizedBox(width: Space.x8),
        stat(month == null ? '–' : '$month%', 'this month'),
      ],
    );
  }
}

/// The item's small wins (DV4), newest first: each kind once, with the day it
/// was last reached. Nothing until there is one.
class _SmallWins extends StatelessWidget {
  const _SmallWins({required this.view});
  final ItemView view;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final latest = {for (final w in smallWinsOf(view)) w.kind: w};
    if (latest.isEmpty) return const SizedBox.shrink();
    final wins = latest.values.toList()..sort((a, b) => b.on.compareTo(a.on));
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: TendCard(
        key: const ValueKey('small-wins'),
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
              child: Text('Small wins', style: t.headline),
            ),
            for (final w in wins)
              CardRow(
                last: w == wins.last,
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.x16,
                  vertical: Space.x12,
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(winName(w.kind), style: t.callout)),
                    const SizedBox(width: Space.x12),
                    Text(formatDate(w.on, view.today), style: t.subhead),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Five weeks ending this week, starting on the week-start day (N4). Done
/// days in the item's colour, missed grey, paused dashed, today outlined.
/// Tapping a past day that is not done marks it done for that day.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.item, required this.view});
  final Item item;
  final ItemView view;

  Future<void> _fix(BuildContext context, LocalDate day) async {
    final c = TendScope.read(context);
    num? amount;
    if (countedTrack(view) != null) {
      amount = await askAmount(context, view);
      if (amount == null || amount <= 0 || !context.mounted) return;
    }
    final entry = await c.markDoneOn(view, day, amount: amount);
    if (!context.mounted) return;
    if (entry == null) {
      showMessage(context, notLoggableText(c.reads.whyNotLoggable(view, day)));
      return;
    }
    showUndo(
      context,
      withWin(c, view, 'Logged ${item.name} for ${formatDate(day, c.today)}'),
      () => c.undo(entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final today = c.today;
    final grid = c.settings.weekGrid;
    final weekStart = grid.weekStartOn(today);
    final start = grid.rowStartOf(today).addDays(-28);
    final end = start.addDays(34);
    final done = c.reads.doneDays(item, days: 36);
    final noted = {for (final e in notesOf(view, c.userId)) e.occurredOn};
    final archived = isArchived(item.events);
    final hue = ItemPalette.of(item.colour);
    final title = start.month == end.month
        ? monthName(start.month)
        : '${monthName(start.month)} – ${monthName(end.month)}';

    return TendCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(title, style: t.headline)),
              Text('Tap a day to fix or note it', style: t.label),
            ],
          ),
          const SizedBox(height: Space.x12),
          DayGrid(
            weekStart: weekStart,
            cells: [
              for (var i = 0; i < 35; i++)
                Builder(
                  builder: (context) {
                    final day = start.addDays(i);
                    final state = c.reads.dayState(item, day, done);
                    final isToday = day == today;
                    final isDone = state == DayState.done;
                    final isPaused = state == DayState.paused;
                    final missed = state == DayState.missed;
                    final coming = state == DayState.coming;
                    final kind = state.name;
                    final bg = isDone
                        ? hue
                        : missed
                        ? colors.hairline
                        : isToday || isPaused
                        ? colors.card
                        : Colors.transparent;
                    final fg = isDone
                        ? colors.card
                        : isToday
                        ? hue
                        : coming
                        ? colors.muted
                        : colors.inkSecondary;
                    final cell = Container(
                      key: ValueKey('grid-${day.toIso()}'),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(Corner.xs),
                        border: isToday && !isDone
                            ? Border.all(color: hue, width: 2)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Text(
                            '${day.day}',
                            style: t.caption.copyWith(
                              letterSpacing: 0,
                              color: fg,
                            ),
                          ),
                          if (noted.contains(day))
                            Align(
                              alignment: const Alignment(0, 0.75),
                              child: Container(
                                width: Space.x4,
                                height: Space.x4,
                                decoration: BoxDecoration(
                                  color: fg,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                    final canNote =
                        isDone &&
                        !archived &&
                        noteEntryOn(view, day, c.userId) != null;
                    final fix = missed
                        ? () => _fix(context, day)
                        : canNote
                        ? () => editNote(context, item, day)
                        : null;
                    // excludeSemantics drops the detector's own action, so
                    // the tap is given here too, for screen readers (QS70).
                    return Semantics(
                      label:
                          '${day.day} ${monthName(day.month)}, $kind'
                          '${noted.contains(day) ? ', has a note' : ''}',
                      button: fix != null,
                      onTap: fix,
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: fix,
                        child: isPaused
                            ? CustomPaint(
                                foregroundPainter: DashedBox(colors.muted),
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
            spacing: Space.x12,
            runSpacing: Space.x4,
            children: [
              DayKey(fill: hue, label: 'Done'),
              DayKey(fill: colors.hairline, label: 'Missed'),
              DayKey(fill: colors.card, dashed: colors.muted, label: 'Paused'),
            ],
          ),
        ],
      ),
    );
  }
}

/// The chore status card: waiting on a soft tint, or done on the item's
/// colour (ItemChore.dc.html).
class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.view,
    required this.doneToday,
    this.doneTitle,
  });
  final ItemView view;
  final bool doneToday;

  /// What to say once it is done, on a shared item: "Done by Sam".
  final String? doneTitle;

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
        ? (doneTitle ?? 'Done today', next, hue, true)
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
              style: t.intro.copyWith(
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
    final days = c.reads.doneDays(item, days: null).toList()
      ..sort((a, b) => b.compareTo(a));
    final shown = days.take(5).toList();
    String note(LocalDate day, int i) {
      if (i == days.length - 1) return 'first time';
      return switch (daysLateOn(view, day)) {
        null => '',
        0 => 'on time',
        1 => '1 day late',
        final late => '$late days late',
      };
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
            CardRow(
              last: i == shown.length - 1,
              onTap: isArchived(item.events)
                  ? null
                  : () => editNote(context, item, shown[i]),
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x16,
                vertical: Space.x12,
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(formatDate(shown[i], today), style: t.callout),
                        if (doneLineWord(view, shown[i]) case final word?)
                          Text(word, style: t.subhead),
                      ],
                    ),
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

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final dates = c.reads.nextDatesOf(view);
    if (dates.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: ComingUpDates(
        dates: dates,
        today: c.today,
        count: 5,
        bigHeading: true,
        h24: context.clock24,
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
    this.doneByOthers,
  });

  final ItemView view;
  final Entry? doneEntry;
  final bool habit;

  /// "Done by Sam", when only someone else did it today: nothing here to
  /// undo (SY3).
  final String? doneByOthers;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final item = view.item;
    final kind = kindOf(view.version);
    if (kind != HabitKind.build) {
      final stop = kind == HabitKind.stop;
      return TendButton(
        key: const ValueKey('item-done'),
        label: stop ? 'I slipped' : 'Add one',
        tone: stop ? TendButtonTone.quiet : TendButtonTone.ink,
        // A day with no limit has nothing to add to.
        onPressed: periodNow(view) == null
            ? null
            : () => doneWithUndo(context, view),
      );
    }
    final hue = ItemPalette.of(item.colour);
    final colors = context.colors;
    final isMine = doneEntry != null && !view.isDue;
    final isDone = isMine || (doneByOthers != null && !view.isDue);
    final isCount = countsEachTap(view);
    final label = isMine
        ? 'Done today · tap to undo'
        : isDone
        ? doneByOthers!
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
      onTap: !isMine && !view.isDue
          ? null
          : () async {
              if (isMine) {
                final undone = doneEntry!;
                await c.undo(undone);
                // The note went with it, so the way back is offered.
                if (undone.note != null && context.mounted) {
                  showUndo(
                    context,
                    '${item.name} not done',
                    () => c.redo(undone),
                  );
                }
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
