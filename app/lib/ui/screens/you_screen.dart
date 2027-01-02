import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/build_info.dart';
import '../../social/app_social.dart';
import '../../state/controller.dart';
import '../../words/looking_back.dart';
import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import '../shell.dart';
import 'import_screen.dart';
import 'looking_back_screen.dart';
import 'people/account_card.dart';
import 'settings_screen.dart';

/// You (UX spec 3.8, You.dc.html): the last week in one line, the settings
/// and the backups, each one tap away. Nothing here is needed to use the app.
class YouScreen extends StatelessWidget {
  const YouScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final s = c.settings;
    final look = TendScope.lookOf(context);
    final social = SocialScope.maybeOf(context);
    void open(Widget page) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => page));

    return ListView(
      padding: const EdgeInsets.only(bottom: Space.pageEnd),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(
            Space.margin,
            Space.x24,
            Space.margin,
            Space.x12,
          ),
          child: ScreenHeader(title: 'You'),
        ),
        if (c.reads.activeItems.isNotEmpty) _lastWeek(context, c, open),
        const SectionHeading('Settings'),
        // Until storage is read, changing a setting or bringing in a backup
        // would save over what is stored.
        if (c.canWrite)
          NavRow(
            key: const ValueKey('reminders'),
            icon: UiIcon.bell,
            title: 'Reminders',
            value: s.reminders ? 'On' : 'Off',
            first: true,
            onTap: () => open(const RemindersScreen()),
          ),
        if (look != null)
          ValueListenableBuilder(
            valueListenable: look,
            builder: (context, chosen, _) => NavRow(
              key: const ValueKey('look'),
              icon: UiIcon.moon,
              title: 'Look',
              value: lookWord(chosen),
              first: !c.canWrite,
              onTap: () => askLook(context, look),
            ),
          ),
        if (c.canWrite) ...[
          NavRow(
            key: const ValueKey('week-start'),
            icon: UiIcon.calendar,
            title: 'Week starts on',
            value: weekdayName(s.weekStart),
            onTap: () => askWeekStart(context),
          ),
          NavRow(
            key: const ValueKey('day-end'),
            icon: UiIcon.clock,
            title: 'My day ends at',
            value: hourLabel(s.dayStartHour, h24: s.clock24),
            onTap: () => askDayEnd(context),
          ),
          NavRow(
            key: const ValueKey('more-settings'),
            icon: UiIcon.sliders,
            title: 'More settings',
            subtitle: 'Most people never need these',
            onTap: () => open(const MoreSettingsScreen()),
          ),
          const SectionHeading('Your data'),
          NavRow(
            key: const ValueKey('export'),
            icon: UiIcon.save,
            title: 'Save a backup',
            subtitle: 'Everything, as one file',
            arrow: false,
            first: true,
            onTap: () => _save(context, c),
          ),
          NavRow(
            key: const ValueKey('import'),
            icon: UiIcon.bring,
            title: 'Bring in a backup',
            subtitle: 'From a file or pasted text',
            onTap: () async {
              final seeToday = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => const ImportScreen()),
              );
              if (seeToday == true && context.mounted) {
                Shell.selectTab(context, ShellTab.today);
              }
            },
          ),
          NavRow(
            key: const ValueKey('export-copy'),
            icon: UiIcon.copy,
            title: 'Copy a backup as text',
            subtitle: 'If saving a file does not work',
            arrow: false,
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(
                ClipboardData(text: c.reads.exportJson()),
              );
              messenger.say('Backup copied. Paste it somewhere safe.');
            },
          ),
        ],
        // No server in this build, no account (TX63).
        if (social != null && social.hasServer)
          NavRow(
            key: const ValueKey('account'),
            icon: UiIcon.you,
            title: 'Account',
            subtitle: social.signedIn
                ? syncStatusLine(social.syncStatus)
                : 'Only needed to share',
            first: !c.canWrite,
            onTap: () => open(const AccountScreen()),
          ),
        Padding(
          padding: const EdgeInsets.all(Space.margin),
          child: Text(
            'Tend $appVersion · works offline',
            key: const ValueKey('about'),
            style: context.type.subhead,
          ),
        ),
      ],
    );
  }

  Widget _lastWeek(
    BuildContext context,
    TendController c,
    void Function(Widget) open,
  ) {
    final review = lastWeekOf(c);
    final nextWeek = c.settings.weekGrid.weekOf(c.today).$2.addDays(1);
    return NavRow(
      key: const ValueKey('last-week'),
      icon: UiIcon.bars,
      title: 'Last week',
      subtitle: review == null
          ? 'Your first look back is ready ${onDayWord(nextWeek, c.today)}'
          : lookingBackHead(review).title,
      first: true,
      onTap: review == null ? null : () => open(const LookingBackScreen()),
    );
  }

  Future<void> _save(BuildContext context, TendController c) async {
    final files = TendScope.filesOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = 'tend-backup-${c.today.toIso()}.json';
    String? message;
    try {
      if (await files.saveText(name, c.reads.exportJson())) {
        message = 'Saved $name';
      }
    } catch (_) {
      message = 'Couldn’t save the file. Try copying it as text instead.';
    }
    if (message == null) return;
    messenger.say(message);
  }
}
