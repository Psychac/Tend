import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/main.dart';
import 'package:tend/platform/device_settings.dart';

import 'support/fixtures.dart';

/// Stands in for the phone: reports [info], records pages opened and ticks.
class FakeDevice implements DeviceSettings {
  FakeDevice(this.info_);
  DeviceInfo info_;
  final opened = <ChecklistStep>[];
  final ticks = <ChecklistStep>{};
  bool canOpen = true;
  bool wasOffered = false;

  @override
  Future<DeviceInfo> info() async => info_;

  @override
  Future<bool> open(ChecklistStep step) async {
    opened.add(step);
    return canOpen;
  }

  @override
  Future<Set<ChecklistStep>> ticked() async => {...ticks};

  @override
  Future<void> setTicked(ChecklistStep step, bool on) async =>
      on ? ticks.add(step) : ticks.remove(step);

  @override
  Future<bool> offered() async => wasOffered;

  @override
  Future<void> setOffered() async => wasOffered = true;
}

Future<void> _openChecklist(WidgetTester tester, FakeDevice device) async {
  phoneSize(tester);
  final c = await make();
  await tester.pumpWidget(TendApp(controller: c, device: device));
  await tester.pumpAndSettle();
  await tester.tap(find.text('You').last);
  await tester.pumpAndSettle();
  await tapKey(tester, 'reminders');
  final row = find.byKey(const ValueKey('reminder-checklist'));
  await tester.scrollUntilVisible(row, 200);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.text('Make sure reminders arrive'), findsOneWidget);
}

void main() {
  group('first-run checklist (tech spec section 8)', () {
    test('a Xiaomi phone gets Autostart and its own battery saver', () {
      const xiaomi = DeviceInfo(manufacturer: 'Xiaomi', ignoringBattery: true);
      expect(xiaomi.steps.first, ChecklistStep.autostart);
      expect(xiaomi.known(ChecklistStep.battery), isTrue);
      // Older MIUI may not set Android's flag, so off proves nothing.
      const old = DeviceInfo(manufacturer: 'Redmi', ignoringBattery: false);
      expect(old.known(ChecklistStep.battery), isNull);
      const pixel = DeviceInfo(manufacturer: 'Google', ignoringBattery: true);
      expect(pixel.steps, isNot(contains(ChecklistStep.autostart)));
      expect(pixel.known(ChecklistStep.battery), isTrue);
    });

    testWidgets('on Xiaomi: the HyperOS steps, each opens its page', (
      tester,
    ) async {
      final device = FakeDevice(
        const DeviceInfo(manufacturer: 'Xiaomi', exactAlarms: true),
      );
      await _openChecklist(tester, device);
      expect(find.text('Autostart'), findsOneWidget);
      expect(find.text('Battery saver: No restrictions'), findsOneWidget);
      expect(find.text('Floating notifications'), findsOneWidget);
      // Exact alarms are reported on, so nothing to open there.
      expect(find.text('On'), findsOneWidget);
      expect(find.byKey(const ValueKey('open-exactAlarms')), findsNothing);

      await tapKey(tester, 'open-autostart');
      expect(device.opened, [ChecklistStep.autostart]);
    });

    testWidgets('reads the phone again on coming back from its settings', (
      tester,
    ) async {
      const off = DeviceInfo(
        manufacturer: 'Google',
        ignoringBattery: false,
        exactAlarms: true,
        popsUp: true,
      );
      final device = FakeDevice(off);
      await _openChecklist(tester, device);
      expect(find.text('Off'), findsOneWidget);
      expect(find.textContaining('Turn these on once'), findsOneWidget);
      await tapKey(tester, 'open-battery');

      device.info_ = const DeviceInfo(
        manufacturer: 'Google',
        ignoringBattery: true,
        exactAlarms: true,
        popsUp: true,
      );
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(find.text('Off'), findsNothing);
      expect(find.textContaining('Everything is on'), findsOneWidget);
      expect(device.ticks, isEmpty);
    });

    testWidgets('HyperOS: only Floating notifications is left to tick', (
      tester,
    ) async {
      final device = FakeDevice(
        const DeviceInfo(
          manufacturer: 'Xiaomi',
          autostart: true,
          ignoringBattery: true,
          exactAlarms: true,
          popsUp: true,
        ),
      );
      await _openChecklist(tester, device);
      expect(find.text('On'), findsNWidgets(3));
      expect(find.textContaining('doesn’t tell Tend'), findsOneWidget);
      await tapKey(tester, 'tick-notifications');
      expect(find.textContaining('Everything is on'), findsOneWidget);
    });

    testWidgets('a step the phone cannot report is ticked by hand', (
      tester,
    ) async {
      final device = FakeDevice(const DeviceInfo(manufacturer: 'Xiaomi'));
      await _openChecklist(tester, device);
      await tapKey(tester, 'tick-autostart');
      expect(device.ticks, {ChecklistStep.autostart});
      await tapKey(tester, 'tick-autostart');
      expect(device.ticks, isEmpty);
    });

    testWidgets('a page that will not open says where to look', (tester) async {
      final device = FakeDevice(const DeviceInfo(manufacturer: 'Google'))
        ..canOpen = false;
      await _openChecklist(tester, device);
      expect(find.text('Autostart'), findsNothing);
      await tapKey(tester, 'open-notifications');
      expect(find.textContaining('Settings, Apps, Tend'), findsOneWidget);
    });
  });
}
