import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A step of the first-run checklist (tech spec section 8): a phone setting
/// that decides whether reminders arrive on time.
enum ChecklistStep {
  /// Xiaomi (HyperOS): without it no background task runs at all.
  autostart,

  /// Battery saver "No restrictions" (Xiaomi), or not optimised.
  battery,

  /// Floating notifications, so a reminder shows over what is on screen.
  notifications,

  /// Alarms and reminders, so a reminder comes on the minute.
  exactAlarms,
}

/// What the phone says about reminders arriving.
class DeviceInfo {
  const DeviceInfo({
    this.manufacturer = '',
    this.ignoringBattery,
    this.exactAlarms,
  });

  final String manufacturer;

  /// Null when the phone cannot say.
  final bool? ignoringBattery;
  final bool? exactAlarms;

  /// Xiaomi, Redmi and POCO phones run HyperOS (or MIUI), which needs
  /// Autostart and has its own battery saver.
  bool get isXiaomi =>
      const {'xiaomi', 'redmi', 'poco'}.contains(manufacturer.toLowerCase());

  /// The steps for this phone, in the order to do them.
  List<ChecklistStep> get steps => [
    if (isXiaomi) ChecklistStep.autostart,
    ChecklistStep.battery,
    ChecklistStep.notifications,
    ChecklistStep.exactAlarms,
  ];

  /// Whether [step] is known to be done without asking the person.
  bool? known(ChecklistStep step) => switch (step) {
    // HyperOS's own battery saver is separate from Android's flag.
    ChecklistStep.battery => isXiaomi ? null : ignoringBattery,
    ChecklistStep.exactAlarms => exactAlarms,
    _ => null,
  };
}

/// The phone's settings pages and what it reports, plus which steps the
/// person has ticked. Tests use a fake.
abstract class DeviceSettings {
  Future<DeviceInfo> info();

  /// Opens the settings page for [step]. Returns false if none would open.
  Future<bool> open(ChecklistStep step);

  /// Steps the person ticked themselves (the phone cannot tell).
  Future<Set<ChecklistStep>> ticked();
  Future<void> setTicked(ChecklistStep step, bool on);

  /// Whether the checklist has been offered after reminders were allowed.
  Future<bool> offered();
  Future<void> setOffered();
}

/// Android, through the `app.tend/system` channel in `MainActivity`.
class PlatformDeviceSettings implements DeviceSettings {
  const PlatformDeviceSettings();

  static const _channel = MethodChannel('app.tend/system');
  static const _tickedKey = 'checklist.ticked';
  static const _offeredKey = 'checklist.offered';

  @override
  Future<DeviceInfo> info() async {
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('info');
      if (m == null) return const DeviceInfo();
      return DeviceInfo(
        manufacturer: m['manufacturer'] as String? ?? '',
        ignoringBattery: m['ignoringBattery'] as bool?,
        exactAlarms: m['exactAlarms'] as bool?,
      );
    } on Exception {
      return const DeviceInfo();
    }
  }

  @override
  Future<bool> open(ChecklistStep step) async {
    try {
      return await _channel.invokeMethod<bool>('open', step.name) ?? false;
    } on Exception {
      return false;
    }
  }

  @override
  Future<Set<ChecklistStep>> ticked() async {
    final names = (await SharedPreferences.getInstance()).getStringList(
      _tickedKey,
    );
    return {
      for (final s in ChecklistStep.values)
        if (names?.contains(s.name) ?? false) s,
    };
  }

  @override
  Future<void> setTicked(ChecklistStep step, bool on) async {
    final now = await ticked();
    on ? now.add(step) : now.remove(step);
    await (await SharedPreferences.getInstance()).setStringList(_tickedKey, [
      for (final s in now) s.name,
    ]);
  }

  @override
  Future<bool> offered() async =>
      (await SharedPreferences.getInstance()).getBool(_offeredKey) ?? false;

  @override
  Future<void> setOffered() async =>
      (await SharedPreferences.getInstance()).setBool(_offeredKey, true);
}
