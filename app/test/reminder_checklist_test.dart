import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/main.dart';
import 'package:tend/platform/device_settings.dart';
import 'package:tend/state/controller.dart';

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
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = TendController(
    store: MemoryStore(),
    timezone: 'UTC',
    clock: () => DateTime.utc(2026, 11, 17, 9),
  );
  await c.load();
  await tester.pumpWidget(TendApp(controller: c, device: device));
  await tester.pumpAndSettle();
  await tester.tap(find.text('You').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('settings')));
  await tester.pumpAndSettle();
  final row = find.byKey(const ValueKey('reminder-checklist'));
  await tester.scrollUntilVisible(row, 200);
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.text('Make sure reminders arrive'), findsOneWidget);
}

void main() {
  group('first-run checklist (tech spec section 8)', () {
    test('a Xiaomi phone gets Autostart and its own battery saver', () {
      const xiaomi = DeviceInfo(manufacturer: 'Xiaomi', ignoringBattery: true);
      expect(xiaomi.steps.first, ChecklistStep.autostart);
      // Android's battery flag does not cover HyperOS's battery saver.
      expect(xiaomi.known(ChecklistStep.battery), isNull);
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
      expect(find.text('Already on.'), findsOneWidget);
      expect(find.byKey(const ValueKey('open-exactAlarms')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('open-autostart')));
      await tester.pumpAndSettle();
      expect(device.opened, [ChecklistStep.autostart]);
    });

    testWidgets('a step the phone cannot report is ticked by hand', (
      tester,
    ) async {
      final device = FakeDevice(const DeviceInfo(manufacturer: 'Xiaomi'));
      await _openChecklist(tester, device);
      await tester.tap(find.byKey(const ValueKey('tick-autostart')));
      await tester.pumpAndSettle();
      expect(device.ticks, {ChecklistStep.autostart});
      await tester.tap(find.byKey(const ValueKey('tick-autostart')));
      await tester.pumpAndSettle();
      expect(device.ticks, isEmpty);
    });

    testWidgets('a page that will not open says where to look', (tester) async {
      final device = FakeDevice(const DeviceInfo(manufacturer: 'Google'))
        ..canOpen = false;
      await _openChecklist(tester, device);
      expect(find.text('Autostart'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('open-notifications')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Settings, Apps, Tend'), findsOneWidget);
    });
  });
}
