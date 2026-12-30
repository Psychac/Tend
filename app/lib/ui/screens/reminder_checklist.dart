import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/device_settings.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// The words for each step; Xiaomi's settings have their own names.
(String, String) _words(ChecklistStep step, bool xiaomi) => switch (step) {
  ChecklistStep.autostart => (
    'Autostart',
    'Turn on Autostart for Tend. Without it, Tend cannot keep reminders '
        'topped up while it is closed.',
  ),
  ChecklistStep.battery =>
    xiaomi
        ? (
            'Battery saver: No restrictions',
            'So the phone does not hold reminders back to save power.',
          )
        : (
            'Battery: Unrestricted',
            'So the phone does not hold reminders back to save power.',
          ),
  ChecklistStep.notifications =>
    xiaomi
        ? (
            'Floating notifications',
            'Turn them on, so a reminder shows over whatever is on screen.',
          )
        : ('Pop on screen', 'So a reminder shows over whatever is on screen.'),
  ChecklistStep.exactAlarms => (
    'Alarms and reminders',
    'Lets a reminder come on the minute, not a few minutes late.',
  ),
};

/// Make sure reminders arrive (tech spec section 8): the phone settings that
/// hold reminders back, each with a button to its page. What the phone can
/// report ticks itself; the rest the person ticks once done.
class ReminderChecklistScreen extends StatefulWidget {
  const ReminderChecklistScreen({super.key});

  @override
  State<ReminderChecklistScreen> createState() =>
      _ReminderChecklistScreenState();
}

class _ReminderChecklistScreenState extends State<ReminderChecklistScreen>
    with WidgetsBindingObserver {
  DeviceInfo? _info;
  Set<ChecklistStep> _ticked = {};
  late DeviceSettings _device;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _device = TendScope.deviceOf(context);
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _read();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from a settings page: read what changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _read();
  }

  Future<void> _read() async {
    final info = await _device.info();
    final ticked = await _device.ticked();
    if (!mounted) return;
    setState(() {
      _info = info;
      _ticked = ticked;
    });
  }

  Future<void> _tick(ChecklistStep step, bool on) async {
    unawaited(HapticFeedback.selectionClick());
    setState(() => on ? _ticked.add(step) : _ticked.remove(step));
    await _device.setTicked(step, on);
  }

  Future<void> _open(ChecklistStep step) async {
    final opened = await _device.open(step);
    if (!opened && mounted) {
      showMessage(
        context,
        'Could not open that page. Look in Settings, Apps, Tend.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final info = _info;

    Widget row(ChecklistStep step) {
      final (title, explain) = _words(step, info!.isXiaomi);
      final known = info.known(step);
      final done = known ?? _ticked.contains(step);
      return Padding(
        padding: const EdgeInsets.only(bottom: Space.x8),
        child: TendCard(
          key: ValueKey('step-${step.name}'),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                checked: done,
                label: known == null ? 'Mark $title as done' : title,
                child: Pressable(
                  key: ValueKey('tick-${step.name}'),
                  // What the phone reports is not the person's to tick.
                  onTap: known == null ? () => _tick(step, !done) : null,
                  child: Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? colors.on : null,
                      border: done
                          ? null
                          : Border.all(color: colors.hairline, width: 2),
                    ),
                    child: done
                        ? LineIcon.ui(
                            UiIcon.tick,
                            size: 16,
                            color: colors.onInk,
                            strokeWidth: 3,
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: Space.x12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.headline),
                    const SizedBox(height: Space.x2),
                    Text(explain, style: t.subhead),
                    if (known == true)
                      Text('On', style: t.subhead.copyWith(color: colors.on))
                    else if (known == false)
                      Text(
                        'Off',
                        style: t.subhead.copyWith(color: colors.warning),
                      )
                    else if (!done)
                      Text(
                        'Your phone doesn’t tell Tend about this one. Tick '
                        'it once it’s on.',
                        style: t.subhead,
                      ),
                  ],
                ),
              ),
              if (known != true)
                TextButton(
                  key: ValueKey('open-${step.name}'),
                  onPressed: () => _open(step),
                  child: const Text('Open'),
                ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('Make sure reminders arrive', style: t.headline),
      ),
      body: info == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x8,
                Space.margin,
                Space.x40,
              ),
              children: [
                Text(
                  info.steps.every((s) => info.known(s) ?? _ticked.contains(s))
                      ? 'Everything is on, so reminders can arrive on time.'
                      : info.isXiaomi
                      ? 'Xiaomi phones hold back apps to save battery, and '
                            'that can stop reminders. Turn these on once.'
                      : 'Some phones hold back apps to save battery, and '
                            'that can delay reminders. Turn these on once.',
                  style: t.subhead.copyWith(height: 1.45),
                ),
                const SizedBox(height: Space.x16),
                for (final step in info.steps) row(step),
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
            key: const ValueKey('checklist-done'),
            label: 'Done',
            tone: TendButtonTone.ink,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
  }
}
