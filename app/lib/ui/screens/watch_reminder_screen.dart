import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'when_in_day_screen.dart';

/// The reminder of a limit or something to stop (RM7, UX spec 3.10): once a
/// day it says how it stands, so there is only whether and when. Hands back a
/// [ReminderChoice], or null if the person backs out.
class WatchReminderScreen extends StatefulWidget {
  const WatchReminderScreen({
    super.key,
    required this.name,
    required this.reminder,
    required this.example,
  });
  final String name;
  final ReminderChoice reminder;

  /// What the preview says.
  final ItemStatus example;

  @override
  State<WatchReminderScreen> createState() => _WatchReminderScreenState();
}

class _WatchReminderScreenState extends State<WatchReminderScreen> {
  late ReminderChoice _choice = widget.reminder;

  Future<void> _pickTime(String from) async {
    final m = minutesOfClock(from);
    final picked = await showTimePicker(
      context: context,
      helpText: 'Remind me at',
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _choice = _choice.copyWith(
        time: clockOfMinutes(picked.hour * 60 + picked.minute),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final settings = TendScope.of(context).settings;
    final time = _choice.time ?? settings.defaultReminderTime;
    final timeText = slotLabel(time, h24: context.clock24);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('Reminder', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x40,
        ),
        children: [
          TendCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(Space.x16),
                  child: SwitchRow(
                    switchKey: const ValueKey('remind-switch'),
                    title: 'Remind me',
                    subtitle: 'Once a day, it says how it stands',
                    value: _choice.on,
                    onChanged: (on) =>
                        setState(() => _choice = _choice.copyWith(on: on)),
                  ),
                ),
                if (_choice.on) ...[
                  Divider(height: 1, color: colors.hairline),
                  Pressable(
                    key: const ValueKey('watch-time'),
                    semanticLabel: 'At $timeText, change the time',
                    onTap: () => _pickTime(time),
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.all(Space.x16),
                        child: Row(
                          children: [
                            Expanded(child: Text('At', style: t.callout)),
                            Text(
                              timeText,
                              style: t.title3.copyWith(
                                decoration: TextDecoration.underline,
                                decorationStyle: TextDecorationStyle.dotted,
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
          ),
          if (_choice.on) ...[
            if (!settings.reminders)
              Padding(
                padding: const EdgeInsets.only(top: Space.x8),
                child: Text(
                  'Reminders are off in Settings, so none will come until '
                  'they are on again.',
                  style: t.subhead,
                ),
              ),
            ReminderPreview(
              name: widget.name,
              line: watchedLine(widget.example),
            ),
            const SizedBox(height: Space.x12),
            Text(
              'The name shows on your lock screen, where others may see it. '
              'You can give it another name.',
              key: const ValueKey('lock-screen-note'),
              style: t.subhead,
            ),
          ],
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
            key: const ValueKey('use-reminder'),
            label: _choice.on ? 'Remind me at $timeText' : 'No reminder',
            tone: TendButtonTone.ink,
            onPressed: () =>
                Navigator.of(context)
                    .pop(_choice.on ? _choice : ReminderChoice.off),
          ),
        ),
      ),
    );
  }
}
