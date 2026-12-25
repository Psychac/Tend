import 'package:flutter/foundation.dart';
import 'package:tend_domain/tend_domain.dart';

import '../words/words.dart';

/// How an item is counted, as the add screen offers it (UX spec 3.5, More
/// options).
enum HowCounted { check, count, amount, time }

/// The item the Add or Edit screen is building (UX spec 3.5): every choice on
/// the screen and in More options, and the rules that turn those choices into
/// a schedule, tracks and policy to save.
///
/// The screens only show it and change it through [edit]; the rules live
/// here so they can be tested without a widget. Listeners hear every change.
class ItemDraft extends ChangeNotifier {
  /// A new item, from nothing or a typed [name].
  ItemDraft({required this.today, UserSettings? settings, this.name = ''})
    : settings = settings ?? UserSettings(),
      structure = Structure.simple;

  /// An item being edited: its current definition, and the reminder it has.
  ItemDraft.of(
    Item item, {
    required this.today,
    required ReminderChoice? reminder,
    UserSettings? settings,
  }) : settings = settings ?? UserSettings(),
       structure = item.structure,
       name = item.name {
    final v = currentVersion(item, today);
    colour = item.colour;
    icon = item.icon;
    slots = v.schedule.slots;
    _loadedReminder = reminder;
    _loadedHadSlots = v.schedule.slots.isNotEmpty;
    basePolicy = v.policy;
    grace = v.policy.graceDays;
    _loadedVersion = v;
    warnBefore = v.warnBefore;
    _loadDefinition(v.schedule.rule, v.tracks);
    _miss = v.policy.onMiss;
    _missFor = _chosenWhen!.sentence;
  }

  /// A count target and unit a newly counted item starts with.
  static const startCount = 8;
  static const startMinutes = 20;
  static const startUnit = 'times';
  static const startAmountUnit = 'litres';

  /// The step of the minutes target.
  static const minuteStep = 5;

  /// The day the draft was opened on: the quick picks start from it.
  final LocalDate today;

  /// The person's settings: where day parts fall among specific times.
  final UserSettings settings;

  /// The structure of the item being edited; a new item is simple.
  final Structure structure;

  String name;
  Preset? preset;
  PresetDefinition? _presetDef;
  When? _chosenWhen;
  HowCounted howCounted = HowCounted.check;
  num target = startCount;
  String unit = startUnit;
  List<String> slots = const [];

  /// Extra days before it counts as late; null means the schedule's default.
  int? grace;

  /// Colour and icon (AP1); null means the default a new item gets (AP2).
  String? colour;
  String? icon;

  /// The policy the item had when editing (or the preset's), so switches the
  /// screen does not show are kept.
  Policy basePolicy = const Policy();

  /// The track of the item or preset the draft was filled from. Kept when the
  /// count is unchanged, so details the screen does not show (counting days,
  /// not taps, for the gym preset) survive an edit.
  Track? _baseQuotaTrack;

  /// "If you miss one" (U3, U6): what the person picked, or what the item had
  /// when it was opened. Null means the default for the schedule (D1).
  OnMiss? _miss;

  /// The schedule the loaded choice belongs to. If the person picks another
  /// schedule without touching the choice, the new schedule's default
  /// applies, since the old one was chosen for a different rhythm.
  String? _missFor;

  /// For a chore: the days before it is due that it shows as due soon
  /// (CH2); null uses the setting.
  int? warnBefore;

  /// The version being edited, whose other extra data is kept.
  ItemVersion? _loadedVersion;

  /// Whether "Due soon from" applies: chores, which wait to be done.
  bool get warnApplies => when.rule is AfterCompletion;

  /// The version's extra data to save, with [warnBefore] set (QS54). Empty
  /// when nothing is set, so an edit clears it.
  Map<String, Object?> get extra =>
      (_loadedVersion ??
              draftVersion(
                itemId: 'draft',
                from: today,
                schedule: schedule,
                tracks: tracks,
                policy: basePolicy,
              ))
          .extraWithWarnBefore(warnApplies ? warnBefore : null);

  /// The reminder the person chose on When in the day; null until they do,
  /// so a new item gets the usual one for its times.
  ReminderChoice? reminder;

  /// The item's reminder when editing, and whether it had times then.
  ReminderChoice? _loadedReminder;
  var _loadedHadSlots = false;

  /// Applies [change] and tells the listeners.
  void edit(void Function(ItemDraft draft) change) {
    change(this);
    notifyListeners();
  }

  // ---- Schedule ---------------------------------------------------------

  /// The schedule picked, or the first quick pick until one is.
  When get when => _chosenWhen ?? quickPicks.first;
  set when(When w) => _chosenWhen = w;

  /// Exactly three suggestions: the preset's own first, then common ones.
  List<When> get quickPicks {
    final presetRule = _presetDef?.schedule.rule;
    final presetTarget = _presetDef?.tracks.first.target?.value;
    final candidates = <When>[
      if (presetRule != null)
        When(
          presetRule,
          times: presetRule is PeriodQuota ? presetTarget?.round() : null,
        ),
      When(Every(1, EveryUnit.day, today)), // S2: the daily form
      When(Every(1, EveryUnit.week, today)),
      const When(PeriodQuota(QuotaPeriod.week), times: 3),
      When(Every(1, EveryUnit.month, today)),
    ];
    final seen = <String>{};
    return [
      for (final w in candidates)
        if (seen.add(w.sentence)) w,
    ].take(3).toList();
  }

  /// The chosen times of day, cut to one when the schedule cannot repeat in a
  /// day (only daily and weekday schedules can).
  List<String> get shownSlots =>
      allowsManySlots(when.rule) ? slots : slots.take(1).toList();

  /// Turns [slot] on or off; a schedule that cannot repeat in a day keeps one.
  void toggleSlot(String slot) {
    final current = shownSlots;
    if (current.contains(slot)) {
      slots = [
        for (final x in current)
          if (x != slot) x,
      ];
    } else if (allowsManySlots(when.rule)) {
      slots = normalizeSlots([...current, slot], settings);
    } else {
      slots = [slot];
    }
  }

  /// The schedule to save: the picked rule and times of day.
  Schedule get schedule => Schedule(when.rule, slots: shownSlots);

  /// The reminder to save, as the Reminder row shows it.
  ReminderChoice get shownReminder {
    final chosen = reminder;
    if (chosen != null) return chosen;
    final loaded = _loadedReminder;
    // An edit carries its reminder as saving it would.
    return loaded == null
        ? ReminderChoice.defaultFor(schedule)
        : carriedReminder(
            loaded,
            hadTimes: _loadedHadSlots,
            schedule: schedule,
          );
  }

  // ---- Presets ----------------------------------------------------------

  /// Fills the draft from [p], as it is on [today].
  void pickPreset(Preset p) {
    final def = p.definition(today);
    preset = p;
    _presetDef = def;
    basePolicy = def.policy;
    grace = def.policy.graceDays;
    name = p.name;
    colour = p.colour;
    icon = p.icon;
    slots = def.schedule.slots;
    reminder = null;
    _loadDefinition(def.schedule.rule, def.tracks);
    _miss = def.policy.onMiss;
    _missFor = _miss == null ? null : _chosenWhen!.sentence;
  }

  /// Fills the draft from an existing definition (an edit, or a preset).
  void _loadDefinition(ScheduleRule rule, List<Track> tracks) {
    final track = tracks.isEmpty ? null : tracks.first;
    final value = track?.target?.value;
    _baseQuotaTrack = rule is PeriodQuota ? track : null;
    howCounted = HowCounted.check;
    if (rule is PeriodQuota && value != null) {
      _chosenWhen = When(rule, times: value.round());
      return;
    }
    _chosenWhen = When(rule);
    if (track == null || value == null) return;
    final counted = switch (track.measurement.type) {
      MeasureType.count => HowCounted.count,
      MeasureType.quantity => HowCounted.amount,
      MeasureType.duration => HowCounted.time,
      MeasureType.boolean || MeasureType.rating => null,
    };
    // A per-slot count (one tap per time of day) is "just done" on screen.
    if (counted == null ||
        (counted == HowCounted.count && track.measurement.unit == null)) {
      return;
    }
    howCounted = counted;
    target = value;
    unit = track.measurement.unit ?? startUnit;
  }

  // ---- Counting ---------------------------------------------------------

  /// Switches how it is counted, starting the target and unit afresh.
  void countBy(HowCounted next) {
    if (next == howCounted) return;
    howCounted = next;
    target = next == HowCounted.time ? startMinutes : startCount;
    unit = next == HowCounted.amount ? startAmountUnit : startUnit;
  }

  /// How much one step of the target is.
  int get targetStep => howCounted == HowCounted.time ? minuteStep : 1;

  /// The unit to save: what was typed, or "times".
  String get unitText => unit.trim().isEmpty ? startUnit : unit.trim();

  /// What is measured. "N times a week" counts to N; a counted item counts
  /// to its target; an item due several times a day that is only checked
  /// counts to the number of slots, one tap per slot.
  List<Track> get tracks {
    final w = when;
    if (w.isQuota && w.times != null) {
      final base = _baseQuotaTrack;
      if (base != null && base.target?.value == w.times) return [base];
      return [quotaTrack(w.times!)];
    }
    final goal = Target(Comparator.atLeast, target);
    switch (howCounted) {
      case HowCounted.count:
        return [
          Track(
            id: 'main',
            measurement: Measurement(
              MeasureType.count,
              unit: unitText,
              step: 1,
            ),
            target: goal,
            inputMethod: InputMethod.increment,
          ),
        ];
      case HowCounted.amount:
        return [amountTrack(target, unitText)];
      case HowCounted.time:
        return [
          Track(
            id: 'main',
            measurement: const Measurement(
              MeasureType.duration,
              unit: 'min',
              step: minuteStep,
            ),
            target: goal,
            inputMethod: InputMethod.increment,
          ),
        ];
      case HowCounted.check:
        final n = shownSlots.length;
        return [if (n > 1) perSlotTrack(n) else Track.check()];
    }
  }

  // ---- Misses, grace and pauses ------------------------------------------

  /// Whether "If you miss one" applies: not for a one-off, a schedule counted
  /// from when it was last done (it always waits, CH1), or no schedule.
  bool get missApplies {
    final rule = when.rule;
    return rule is! OneTime && rule is! AfterCompletion && rule is! AsNeeded;
  }

  /// The choice shown and saved for the current schedule.
  OnMiss get miss =>
      (_missFor == null || _missFor == when.sentence ? _miss : null) ??
      _defaultMiss;

  /// Picks what a miss does, for the schedule picked now.
  set miss(OnMiss value) {
    _miss = value;
    _missFor = when.sentence;
  }

  /// What a miss does when the person has not chosen: the default for this
  /// schedule (U2, D1).
  OnMiss get _defaultMiss => defaultOnMiss(
    structure,
    draftVersion(
      itemId: 'draft',
      from: today,
      schedule: schedule,
      tracks: tracks,
      policy: basePolicy,
    ),
  );

  /// Whether the item waits until done, so "While paused" applies (L2b): a
  /// one-off or a chore always waits; a calendar schedule only when "If you
  /// miss one" is "It waits until you do it"; "Just log" never does.
  bool get waits =>
      when.rule is! AsNeeded && (!missApplies || miss == OnMiss.overdue);

  /// The grace days the schedule gets when none are chosen.
  int get defaultGrace => defaultGraceDays(approxPeriodDays(when.rule));

  /// The grace days shown and saved.
  int get shownGrace => grace ?? defaultGrace;

  /// What happens to lateness while paused (L2b).
  PauseLateness get pauseLateness => basePolicy.pauseLateness;
  set pauseLateness(PauseLateness value) =>
      basePolicy = basePolicy.copyWith(pauseLateness: value);

  /// The policy to save.
  Policy get policy {
    final n = shownSlots.length;
    final value = tracks.first.target?.value;
    final perSlot = n > 1 && !when.isQuota && value != null && value % n == 0;
    final p = basePolicy.copyWith(
      graceDays: () => grace,
      slotEvaluation: perSlot ? SlotEvaluation.perSlot : SlotEvaluation.total,
    );
    // U6: the behaviour is saved with the version. One choice on screen sets
    // both switches: missed with a streak, or waiting with none.
    if (!missApplies) return p.withDerivedBehaviour();
    final m = miss;
    return p.copyWith(onMiss: () => m, trackStreak: () => m == OnMiss.fail);
  }
}
