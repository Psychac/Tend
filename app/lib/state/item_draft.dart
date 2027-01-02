import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import '../words/words.dart';

/// How an item is counted, as the add screen offers it (UX spec 3.5, More
/// options).
enum HowCounted { check, count, amount, time }

/// What was chosen for something to do, kept while the draft is a limit or
/// something to stop, in case it is changed back.
typedef _Doing = ({
  When? when,
  HowCounted howCounted,
  num target,
  String unit,
  Map<int, num> dayTargets,
  Map<int, String> dayNames,
  Map<int, List<String>> dayTimes,
  VariesBy? by,
});

/// One line of the list being built (VR4). Its [id] never changes.
class DraftLine {
  DraftLine(this.id, {this.name = '', required this.amount, this.slots});
  final String id;
  String name;

  /// What it asks for, on a counted item.
  num amount;

  /// Its own times of day (VR9); null for the item's.
  List<String>? slots;
}

/// Each answer of the setup: a phrase of the sentence, a row of All settings
/// and a panel (UX spec 3.5).
enum Setup {
  look,
  what,
  often,
  limit,
  time,
  start,
  end,
  remind,
  much,
  vary,
  miss,
  who,
  note,
}

/// The kinds of rhythm offered under "How often?".
enum Rhythm { daily, weekdays, few, once, quota, monthly, yearly, none }

/// What the name field can say, and a hand can change (AV6a).
enum SetupPart { often, time, much, end, remind, miss }

/// The item the Add or Edit screen is building (UX spec 3.5): every choice on
/// the screen and in More options, and the rules that turn those choices into
/// a schedule, tracks and policy to save.
///
/// The screens only show it and change it through [edit]; the rules live
/// here so they can be tested without a widget. Listeners hear every change.
class ItemDraft extends ChangeNotifier {
  /// A new item, from nothing or a typed [name].
  ItemDraft({required this.today, UserSettings? settings, String name = ''})
    : settings = settings ?? UserSettings(),
      structure = Structure.simple,
      name = name {
    typeName(name);
  }

  /// An item being edited: its current definition, and the reminder it has.
  /// [view] says where its list is, if it has one.
  ItemDraft.of(
    Item item, {
    required this.today,
    required ReminderChoice? reminder,
    UserSettings? settings,
    ItemView? view,
  }) : settings = settings ?? UserSettings(),
       structure = item.structure,
       name = item.name {
    final v = editedVersion(item, today);
    colour = item.colour;
    icon = item.icon;
    slots = v.schedule.slots;
    cue = v.schedule.cue;
    endOn = v.schedule.endOn;
    notes = item.notes ?? '';
    _loadedReminder = reminder;
    _loadedHadSlots = v.schedule.slots.isNotEmpty;
    basePolicy = v.policy;
    grace = v.policy.graceDays;
    _loadedVersion = v;
    kind = kindOf(v);
    _view = view;
    _upWhenOpened = view == null
        ? v.schedule.variations?.start?.lineId
        : nextLineOf(view);
    warnBefore = v.warnBefore;
    _loadDefinition(v.schedule, v.tracks);
    _miss = v.policy.onMiss;
    _missFor = _chosenWhen!.sentence;
  }

  /// What a new limit starts with: 2 times, or an hour.
  static const startLimit = 2;
  static const startLimitMinutes = 60;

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
  When? _chosenWhen;
  HowCounted howCounted = HowCounted.check;

  /// The usual target: every day's, but for the days in [_dayTargets].
  num target = startCount;

  /// The weekdays (ISO) given a target of their own (G3). It can hold days
  /// that no longer count, off or back at the usual number; [ownTargets] is
  /// what is shown and saved.
  Map<int, num> _dayTargets = {};

  /// The weekdays given a name of their own (VR1), as [_dayTargets] is.
  Map<int, String> _dayNames = {};

  /// The weekdays given times of their own (VR9), as [_dayTargets] is.
  Map<int, List<String>> _dayTimes = {};

  /// What decides how one time differs from the next; null when none do.
  /// Changing it keeps what was set, in case it is changed back before saving.
  VariesBy? _by;

  /// The list, in order (VR4). It can hold lines not filled in yet;
  /// [_readyLines] are the ones saved.
  List<DraftLine> _lines = [];

  /// The line picked as next up (VR8); null leaves the one that is up.
  String? _pickedNext;

  /// The line that was up when the item was opened, and its view then.
  String? _upWhenOpened;
  ItemView? _view;

  /// Whether the list goes on after a missed one (VR6), where it can.
  bool _carryOn = false;
  String unit = startUnit;
  List<String> slots = const [];

  /// What it comes right after (CU1); [slots] then hold its part of the day.
  String? cue;

  /// The first day, when it is not today; null for today. For something
  /// counted from the last time, [lastDone] says it instead.
  LocalDate? startsOn;

  /// When a new chore was last done (CH1a); null when that is not known.
  LocalDate? lastDone;

  /// The last day it can come round; null for never ending.
  LocalDate? endOn;

  /// A note kept with the item: a filter's size, an account number.
  String notes = '';

  /// Extra days before it counts as late; null means the schedule's default.
  int? grace;

  /// Colour and icon (AP1); null means the default a new item gets (AP2).
  String? colour;
  String? icon;

  /// Whether someone is asked to join once it is added.
  bool withSomeone = false;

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

  /// The daily rule a day was taken off, put back when no day is off.
  Every? _everyDay;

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
  ReminderChoice? get reminder => isAvoided ? _watchReminder : _reminder;
  set reminder(ReminderChoice? choice) =>
      isAvoided ? _watchReminder = choice : _reminder = choice;

  /// Apart, since a limit's reminder is only a time (RM7): going to a limit
  /// and back keeps both.
  ReminderChoice? _reminder;
  ReminderChoice? _watchReminder;

  /// The item's reminder when editing, and whether it had times then.
  ReminderChoice? _loadedReminder;
  var _loadedHadSlots = false;

  /// Applies [change] and tells the listeners.
  void edit(void Function(ItemDraft draft) change) {
    final was = _parts;
    _typing = false;
    change(this);
    // What a hand changed is left alone by the words in the name, until
    // they say something new (AV6a).
    if (!_typing) {
      for (final MapEntry(key: part, :value) in _parts.entries) {
        if (was[part] != value) _hand.add(part);
      }
    }
    // None on every day is something to stop, which is another kind (AV4).
    if (kind == HabitKind.limit && target == 0 && !canBeNone) {
      target = targetStep;
    }
    notifyListeners();
  }

  // ---- Do it, limit it or stop it (AV4) ---------------------------------

  /// What it is. Chosen once: an item being edited keeps its kind.
  HabitKind kind = HabitKind.build;

  /// Whether it is a limit or something to stop.
  bool get isAvoided => kind != HabitKind.build;

  /// Whether the kind can still be chosen.
  bool get canPickKind => _loadedVersion == null;

  /// The first day of something to stop, when it is before today.
  LocalDate? startedOn;

  /// Whether the person picked the kind, so typing no longer does.
  bool _kindPicked = false;
  String _typed = '';

  /// What the name field holds: the name, and the words that set it up.
  String get typed => canPickKind ? _typed : name;

  TypedItem _read = const TypedItem(name: '');
  Preset? _usual;
  _Doing? _doing;

  /// The parts changed by hand, and whether this change is typing.
  final _hand = <SetupPart>{};
  bool _typing = false;

  /// Whether the limit's number is known; it is asked, never guessed.
  bool get limitKnown => kind != HabitKind.limit || !_limitAsked;
  bool _limitAsked = false;

  /// "Use all my words": the name is what was typed, whatever it set.
  bool literal = false;

  /// Each part as it stands, to see what a change touched.
  Map<SetupPart, String> get _parts => {
    SetupPart.often: jsonEncode(_chosenWhen?.toJson()),
    SetupPart.time: '$slots $cue',
    SetupPart.much: '$howCounted $target $unit',
    SetupPart.end: '$endOn',
    SetupPart.remind:
        '${_reminder?.on} ${_reminder?.lead} ${_reminder?.minutesBefore} '
        '${_reminder?.time} ${jsonEncode(_reminder?.repeat?.toJson())}',
    SetupPart.miss: '$_miss $grace',
  };

  /// What [read] says about each part; null where it says nothing.
  static String? _said(TypedItem read, SetupPart part) => switch (part) {
    SetupPart.often =>
      read.when == null ? null : jsonEncode(read.when!.toJson()),
    SetupPart.time =>
      read.slots == null && read.cue == null
          ? null
          : '${read.slots} ${read.cue}',
    SetupPart.much => read.amount?.toString(),
    SetupPart.end => read.endOn?.toString(),
    SetupPart.remind => read.minutesBefore?.toString(),
    SetupPart.miss => null,
  };

  /// Whether the person said [part], in words or by hand; otherwise it is
  /// what Tend filled in.
  bool isSaid(SetupPart part) =>
      _hand.contains(part) || _said(_read, part) != null;

  /// Whether words were taken out of the name.
  bool get renamed => !literal && _read.took && name.trim() != _typed.trim();

  /// The name field changed to [text]. The words Tend understands fill in
  /// the setup (AV6, AV6a) and leave the name; what was changed by hand stays,
  /// unless the words now say something else about it.
  void typeName(String text) {
    _typed = text;
    if (!canPickKind) {
      name = text;
      return;
    }
    _typing = true;
    final was = _read;
    final read = readTypedItem(text, today);
    _read = read;
    if (text.trim().isEmpty) literal = false;
    if (read.kind != was.kind || read.limit != was.limit) {
      final next = read.kind ?? HabitKind.build;
      if (!_kindPicked) _become(next);
      if (kind == next) {
        if (read.limit case final limit?) {
          _fill(limit);
          _limitAsked = false;
        }
      }
    }
    for (final part in SetupPart.values) {
      final said = _said(read, part);
      if (said != null && said != _said(was, part)) _hand.remove(part);
    }
    _usual = read.kind == null ? usualFor(read.name, today) : null;
    _refill();
    name = _shownName;
  }

  /// Fills in every part not changed by hand: what the words say, or else
  /// what something with this name usually is.
  void _refill() {
    if (!canPickKind || kind != HabitKind.build) return;
    final usual = _usual;
    final def = usual?.definition(today);
    final exact =
        usual != null && usual.name.toLowerCase() == _read.name.toLowerCase();
    preset = exact ? usual : null;
    bool free(SetupPart part) => !_hand.contains(part);
    final track = def?.tracks.firstOrNull;
    final rule = def?.schedule.rule;
    final value = track?.target?.value;
    final usually = rule == null
        ? null
        : When(rule, times: rule is PeriodQuota ? value?.round() ?? 1 : null);
    _baseQuotaTrack = rule is PeriodQuota && exact ? track : null;
    if (free(SetupPart.often)) _chosenWhen = _asOffered(_read.when) ?? usually;
    if (free(SetupPart.time)) {
      cue = _read.cue;
      slots = _read.slots ?? (cue == null ? def?.schedule.slots : null) ?? [];
    }
    if (free(SetupPart.much)) {
      howCounted = HowCounted.check;
      target = startCount;
      unit = startUnit;
      if (_read.amount case final amount?) {
        howCounted = _howOf(amount.type);
        target = amount.value;
        unit = amount.unit;
      } else if (track != null &&
          value != null &&
          rule is! PeriodQuota &&
          track.measurement.unit != null) {
        howCounted = _howOf(track.measurement.type);
        target = value;
        unit = track.measurement.unit!;
      }
    }
    if (free(SetupPart.end)) endOn = _read.endOn;
    if (free(SetupPart.remind)) {
      _reminder = switch (_read.minutesBefore) {
        null => null,
        1440 => const ReminderChoice(lead: ReminderLead.dayBefore),
        60 => const ReminderChoice(lead: ReminderLead.hourBefore),
        15 => const ReminderChoice(lead: ReminderLead.quarterBefore),
        final n => ReminderChoice(minutesBefore: n),
      };
    }
    if (free(SetupPart.miss)) {
      basePolicy = def?.policy ?? const Policy();
      grace = basePolicy.graceDays;
      _miss = basePolicy.onMiss;
      _missFor = _miss == null ? null : usually?.sentence;
    }
  }

  /// "Yearly" and "monthly" as the kinds offered for them, where the day can
  /// be changed on the spot.
  static When? _asOffered(When? read) => switch (read?.rule) {
    Every(n: 1, unit: EveryUnit.month, :final anchor) => When(
      MonthDays({anchor.day}),
    ),
    Every(n: 1, unit: EveryUnit.year, :final anchor) => When(
      YearDates([YearDate(anchor.month, anchor.day)]),
    ),
    _ => read,
  };

  static HowCounted _howOf(MeasureType type) => switch (type) {
    MeasureType.duration => HowCounted.time,
    MeasureType.quantity => HowCounted.amount,
    _ => HowCounted.count,
  };

  /// The words that set something up are not part of the name.
  String get _shownName => literal ? _typed.trim() : _read.name;

  /// Keeps every word typed as the name; what they set up stays.
  void useAllWords() {
    literal = true;
    name = _shownName;
  }

  /// Picks what it is, by hand.
  void pickKind(HabitKind next) {
    if (!canPickKind) return;
    _kindPicked = true;
    _become(next);
    if (_read.kind != null) {
      // "No smoking" is not something to stop after all: then it is a name.
      literal = next == HabitKind.build;
      name = _shownName;
    }
    _refill();
  }

  void _become(HabitKind next) {
    if (next == kind) return;
    if (kind == HabitKind.build) {
      _doing = (
        when: _chosenWhen,
        howCounted: howCounted,
        target: target,
        unit: unit,
        dayTargets: _dayTargets,
        dayNames: _dayNames,
        dayTimes: _dayTimes,
        by: _by,
      );
    }
    kind = next;
    if (next == HabitKind.build) {
      final was = _doing!;
      _chosenWhen = was.when;
      howCounted = was.howCounted;
      target = was.target;
      unit = was.unit;
      _dayTargets = was.dayTargets;
      _dayNames = was.dayNames;
      _dayTimes = was.dayTimes;
      _by = was.by;
      _limitAsked = false;
      return;
    }
    limitPer = null;
    _limitAsked = next == HabitKind.limit;
    howCounted = HowCounted.count;
    target = startLimit;
    unit = startUnit;
    _dayTargets = {};
    _dayNames = {};
    _dayTimes = {};
    _by = null;
  }

  void _fill(TypedLimit read) {
    if (read.kind != HabitKind.limit) return;
    limitPer = read.per;
    howCounted = _howOf(read.type);
    target = read.amount;
    unit = read.unit ?? startUnit;
    _dayTargets = {};
  }

  /// A limit's week or month; null for a day.
  QuotaPeriod? get limitPer => switch (when.rule) {
    PeriodQuota(:final period) => period,
    _ => null,
  };
  set limitPer(QuotaPeriod? per) => _chosenWhen = When(
    per == null ? Every(1, EveryUnit.day, today) : PeriodQuota(per),
  );

  /// Sets how much the limit is, which is then known.
  void allow(num n) {
    target = n;
    _limitAsked = false;
  }

  /// Whether the usual limit can be none: some day allows more.
  bool get canBeNone => ownTargets.values.any((n) => n > 0);

  // ---- Schedule ---------------------------------------------------------

  /// The schedule picked, or every day until one is.
  When get when => _chosenWhen ?? When(Every(1, EveryUnit.day, today));
  set when(When w) {
    final counted = when.rule is AfterCompletion;
    _chosenWhen = w;
    if (w.rule is AfterCompletion != counted) startsOn = lastDone = null;
  }

  /// Whether it is counted from the last time it was done.
  bool get fromLastDone => when.rule is AfterCompletion;

  /// Whether it comes round again, so it has a first day and can end.
  bool get repeats =>
      !isAvoided && hasSchedule && when.rule is! OneTime && !isLoggedOnly;

  /// Whether it is only logged, and never due.
  bool get isLoggedOnly => when.rule is AsNeeded;

  /// Whether the schedule is filled in: "Days of the week" needs a day.
  bool get scheduleReady =>
      hasSchedule &&
      switch (when.rule) {
        Weekdays(:final days) || MonthDays(:final days) => days.isNotEmpty,
        _ => true,
      };

  /// Which kind of rhythm is chosen; null while none is, or for one this
  /// screen does not offer.
  Rhythm? get rhythm => !hasSchedule
      ? null
      : switch (when.rule) {
          Every(n: 1, unit: EveryUnit.day) => Rhythm.daily,
          Every() || AfterCompletion() => Rhythm.few,
          Weekdays() => Rhythm.weekdays,
          PeriodQuota() => Rhythm.quota,
          MonthDays() || NthWeekday() => Rhythm.monthly,
          YearDates() => Rhythm.yearly,
          OneTime() => Rhythm.once,
          AsNeeded() => Rhythm.none,
          SpecificDates() || Usage() || Triggered() || AnyOf() => null,
        };
  set rhythm(Rhythm? next) {
    if (next == null || next == rhythm) return;
    when = switch (next) {
      Rhythm.daily => When(_everyDay ?? Every(1, EveryUnit.day, _from)),
      // No day is picked for the person: taking it off again is work.
      Rhythm.weekdays => const When(Weekdays({})),
      Rhythm.few => const When(AfterCompletion(2, EveryUnit.day)),
      Rhythm.once => const When(OneTime()),
      Rhythm.quota => const When(PeriodQuota(QuotaPeriod.week), times: 3),
      Rhythm.monthly => const When(MonthDays({})),
      Rhythm.yearly => When(YearDates([YearDate(today.month, today.day)])),
      Rhythm.none => const When(AsNeeded()),
    };
  }

  /// The day it counts from: the one picked, or today.
  LocalDate get _from => startsOn ?? today;

  /// The day it counts from, as the Starts row shows it.
  LocalDate get countsFrom => switch (when.rule) {
    Every(:final anchor) => anchor,
    _ => _from,
  };

  /// Turns weekday [day] on or off under "Days of the week".
  void flipWeekday(int day) => _setDays({
    for (final d in daysOn)
      if (d != day) d,
    if (!daysOn.contains(day)) day,
  }, daily: false);

  /// Turns [day] of the month on or off.
  void flipMonthDay(int day) {
    final days = switch (when.rule) {
      MonthDays(:final days) => days,
      _ => const <int>{},
    };
    when = When(
      MonthDays({
        for (final d in days)
          if (d != day) d,
        if (!days.contains(day)) day,
      }),
    );
  }

  /// Once a year on [day] of [month], or on its last day when it is shorter.
  /// Any other dates it has stay.
  void yearlyOn(int month, int day) {
    final last = daysInMonth(month);
    final others = switch (when.rule) {
      YearDates(:final dates) => dates.skip(1),
      _ => const <YearDate>[],
    };
    when = When(
      YearDates([YearDate(month, day > last ? last : day), ...others]),
    );
  }

  /// The most days [month] can have.
  static int daysInMonth(int month) =>
      LocalDate(2028, month, 1).addMonths(1).addDays(-1).day;

  /// The first day it comes round: [dates] are the coming ones, from
  /// [scheduleToPreview]. Something last done comes round after that (CH1a).
  LocalDate? firstDay(Iterable<LocalDate> dates) {
    final rule = when.rule;
    if (lastDone case final done? when rule is AfterCompletion) {
      final next = rule.unit.after(done, rule.n);
      return next.isBefore(today) ? today : next;
    }
    if (rule is PeriodQuota) return _from;
    return dates.firstOrNull;
  }

  /// Every [n] [unit]s, from the last time or on fixed dates. An unchanged
  /// rhythm keeps the dates it has (F17).
  void every(int n, EveryUnit unit, {required bool fromLast}) {
    if (fromLast) {
      when = When(AfterCompletion(n, unit));
      return;
    }
    final had = _loadedVersion?.schedule.rule;
    when = When(
      had is Every && had.n == n && had.unit == unit
          ? had
          : Every(n, unit, startsOn ?? today),
    );
  }

  /// Starts it on [day]; today when null.
  void startOn(LocalDate? day) {
    startsOn = day == today ? null : day;
    if (when.rule case Every(:final n, :final unit)) {
      _chosenWhen = When(Every(n, unit, day ?? today));
    }
  }

  /// Where the schedule starts: the day picked, or the one it had.
  LocalDate? get _startOn {
    if (!repeats || fromLastDone) return null;
    final picked = startsOn;
    if (picked != null) return picked.isAfter(today) ? picked : null;
    final had = _loadedVersion?.schedule;
    return had != null && had.rule == when.rule ? had.startOn : null;
  }

  /// Whether how often is known. It is never guessed for a name Tend does not
  /// know: "Call the dentist" is not a daily thing.
  bool get hasSchedule => isAvoided || _chosenWhen != null;

  /// The chosen times of day, cut to one when the schedule cannot repeat in a
  /// day (only daily and weekday schedules can).
  /// A limit is for the whole day, and something to stop has no schedule.
  List<String> get shownSlots => isAvoided ? const [] : _fitting(slots);

  List<String> _fitting(List<String> slots) =>
      allowsManySlots(when.rule) ? slots : slots.take(1).toList();

  /// Turns [slot] on or off; a schedule that cannot repeat in a day keeps one.
  void toggleSlot(String slot) {
    final current = [
      if (cue == null)
        for (final x in shownSlots)
          if (isDayPart(x) == isDayPart(slot)) x,
    ];
    cue = null;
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

  /// Comes right after [words] ("after breakfast"), or after nothing.
  void comeAfter(String? words) {
    cue = words;
    final part = words == null ? null : partOfCue(words);
    slots = [?part];
  }

  /// The schedule to save: the picked rule and times of day.
  Schedule get schedule => _build(endOn);

  /// The same without its end, to see when it would first come round.
  Schedule get scheduleToPreview => _build(null);

  Schedule _build(LocalDate? endOn) {
    if (kind == HabitKind.stop) {
      return _loadedVersion?.schedule ??
          Schedule(Every(1, EveryUnit.day, startedOn ?? today));
    }
    final names = ownNames;
    final times = ownTimes;
    return Schedule(
      when.rule,
      startOn: when.rule is OneTime
          ? _loadedVersion?.schedule.startOn
          : _startOn,
      endOn: repeats ? endOn : null,
      excludedDates: _loadedVersion?.schedule.excludedDates ?? const [],
      slots: shownSlots,
      cue: isAvoided || cue == null || cue!.trim().isEmpty ? null : cue!.trim(),
      variations: hasList
          ? _list
          : names.isEmpty && times.isEmpty
          ? null
          : Variations.byWeekday(names, times: times),
    );
  }

  /// The reminder to save, as the Reminder row shows it.
  ReminderChoice get shownReminder {
    final chosen = reminder;
    if (chosen != null) {
      // A time of its own is for something anytime.
      return chosen.time == null || isAvoided || shownSlots.isEmpty
          ? chosen
          : ReminderChoice(
              on: chosen.on,
              lead: chosen.lead,
              minutesBefore: chosen.minutesBefore,
              repeat: chosen.repeat,
            );
    }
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

  /// Fills the draft from [p], as typing its name does.
  void pickPreset(Preset p) {
    _hand.clear();
    _kindPicked = false;
    literal = false;
    typeName(p.name);
  }

  /// Fills the draft from an existing definition (an edit, or a preset).
  void _loadDefinition(Schedule schedule, List<Track> tracks) {
    final rule = schedule.rule;
    final track = tracks.isEmpty ? null : tracks.first;
    final value = track?.target?.value;
    _baseQuotaTrack = rule is PeriodQuota ? track : null;
    howCounted = HowCounted.check;
    _dayTargets = {};
    final varies = schedule.variations;
    _dayNames = {...?varies?.names};
    _dayTimes = {...?varies?.times};
    _by = _dayNames.isNotEmpty || _dayTimes.isNotEmpty
        ? VariesBy.weekday
        : null;
    _pickedNext = null;
    _carryOn = varies?.onMissed == OnMissedLine.carryOn;
    _lines = [
      for (final l in varies?.lines ?? const <VariationLine>[])
        DraftLine(
          l.id,
          name: l.name ?? '',
          amount: track?.target?.lineValues[l.id] ?? value ?? startCount,
          slots: l.slots,
        ),
    ];
    if (_lines.isNotEmpty) _by = VariesBy.list;
    if (rule is PeriodQuota && value != null && !isAvoided) {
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
        (counted == HowCounted.count &&
            track.measurement.unit == null &&
            !isAvoided)) {
      return;
    }
    howCounted = counted;
    target = value;
    _dayTargets = {...track.target!.dayOverrides};
    if (_dayTargets.isNotEmpty) _by = VariesBy.weekday;
    unit = track.measurement.unit ?? startUnit;
  }

  // ---- Counting ---------------------------------------------------------

  /// Switches how it is counted, starting the target and unit afresh.
  void countBy(HowCounted next) {
    if (next == howCounted) return;
    howCounted = next;
    target = switch ((kind, next)) {
      (HabitKind.limit, HowCounted.time) => startLimitMinutes,
      (HabitKind.limit, _) => startLimit,
      (_, HowCounted.time) => startMinutes,
      _ => startCount,
    };
    _dayTargets = {};
    for (final l in _lines) {
      l.amount = target;
    }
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
    if (kind == HabitKind.stop) {
      return _loadedVersion?.tracks ?? [stopTrack()];
    }
    final atMost = kind == HabitKind.limit;
    final w = when;
    if (w.isQuota && w.times != null) {
      final base = _baseQuotaTrack;
      if (base != null && base.target?.value == w.times) return [base];
      return [quotaTrack(w.times!)];
    }
    final byDay = ownTargets;
    final byLine = lineAmounts;
    // A phone that knows no lists shows the first one's amount.
    final usual = byLine.values.firstOrNull ?? target;
    switch (howCounted) {
      case HowCounted.count:
        return [
          countTrack(
            usual,
            unit: unitText,
            byDay: byDay,
            byLine: byLine,
            atMost: atMost,
          ),
        ];
      case HowCounted.amount:
        return [
          amountTrack(
            usual,
            unitText,
            byDay: byDay,
            byLine: byLine,
            atMost: atMost,
          ),
        ];
      case HowCounted.time:
        return [
          minutesTrack(
            usual,
            step: minuteStep,
            byDay: byDay,
            byLine: byLine,
            atMost: atMost,
          ),
        ];
      case HowCounted.check:
        return [_ticks];
    }
  }

  /// The track of something only ticked: once, or once per time where any
  /// day or line has several (VR9).
  Track get _ticks {
    int times(List<String> slots) => slots.isEmpty ? 1 : slots.length;
    final usual = times(shownSlots);
    final byDay = {
      for (final MapEntry(:key, :value) in ownTimes.entries)
        if (times(value) != usual) key: times(value),
    };
    final byLine = {
      if (hasList)
        for (final l in _readyLines) l.id: times(timesOf(l) ?? shownSlots),
    };
    if (usual == 1 &&
        [...byDay.values, ...byLine.values].every((n) => n == 1)) {
      return Track.check();
    }
    final differ = byLine.values.any((n) => n != usual);
    return perSlotTrack(
      usual,
      byDay: byDay,
      byLine: differ ? byLine : const {},
    );
  }

  // ---- From one time to the next (6.6) -----------------------------------

  /// Whether it can differ at all: it comes round again.
  bool get canVary => kind != HabitKind.stop && (canVaryByDay || canAlternate);

  /// Whether it can have a list (VR4).
  bool get canAlternate => !isAvoided && allowsList(when.rule);

  /// How it differs, as chosen, where the schedule allows that.
  VariesBy? get varies => switch (_by) {
    VariesBy.weekday when canVaryByDay => VariesBy.weekday,
    VariesBy.list when canAlternate => VariesBy.list,
    _ => null,
  };
  set varies(VariesBy? by) {
    _by = by;
    if (by != VariesBy.list) return;
    while (_lines.length < minListLines) {
      addLine();
    }
  }

  // ---- A list that alternates (VR4 to VR8) -------------------------------

  /// The list on show, lines not filled in yet included.
  List<DraftLine> get lines => List.unmodifiable(_lines);

  /// Whether each line has an amount; "3 times a week" counts times (G3c).
  bool get linesHaveAmounts => hasAmounts && !when.isQuota;

  /// The lines that say something: a name, or an amount.
  List<DraftLine> get _readyLines => [
    for (final l in _lines)
      if (linesHaveAmounts || l.name.trim().isNotEmpty) l,
  ];

  /// Whether the list can be saved: at least two lines, not all the same.
  bool get listReady {
    final ready = _readyLines;
    return ready.length >= minListLines &&
        (ready.any((l) => l.name.trim().isNotEmpty) ||
            {for (final l in ready) l.amount}.length > 1);
  }

  /// Whether it alternates, and will be saved so.
  bool get hasList => varies == VariesBy.list && listReady;

  /// The list as saved, for showing its lines.
  List<VariationLine> get savedLines => [
    for (final l in _readyLines)
      VariationLine(
        l.id,
        l.name.trim().isEmpty ? null : l.name.trim(),
        timesOf(l),
      ),
  ];

  /// Whether a line can have a time of its own: not on "3 times a week".
  bool get linesHaveTimes => !when.isQuota;

  /// The times [line] has of its own; null when they are the item's.
  List<String>? timesOf(DraftLine line) =>
      linesHaveTimes ? _own(line.slots) : null;

  /// [slots] as this schedule can have them; null when they are the usual.
  List<String>? _own(List<String>? slots) {
    if (slots == null) return null;
    final fitting = _fitting(slots);
    return listEquals(fitting, shownSlots) ? null : fitting;
  }

  /// What each line asks for (G3c); empty without a list or amounts.
  Map<String, num> get lineAmounts => {
    if (hasList && linesHaveAmounts)
      for (final l in _readyLines) l.id: l.amount,
  };

  bool get canAddLine => _lines.length < maxListLines;
  bool get canRemoveLine => _lines.length > minListLines;

  /// Adds an empty line, asking for as much as the last one.
  void addLine() {
    if (!canAddLine) return;
    _lines = [
      ..._lines,
      DraftLine(
        const Uuid().v4(),
        amount: _lines.isEmpty ? target : _lines.last.amount,
      ),
    ];
  }

  /// Takes line [id] away. If it was next up, the one after it is.
  void removeLine(String id) {
    final i = _lines.indexWhere((l) => l.id == id);
    if (i < 0 || !canRemoveLine) return;
    if (nextUp == id) _pickedNext = _lines[(i + 1) % _lines.length].id;
    _lines = [..._lines]..removeAt(i);
  }

  /// Moves the line at [from] so that it ends up at [to].
  void moveLine(int from, int to) {
    // A new list's first line is next up until one is picked; moving the
    // lines of a list in use does not change what is up.
    final all = [..._lines];
    all.insert(to, all.removeAt(from));
    _lines = all;
  }

  /// "Next up" (VR8): the one picked, or that is up, or the first.
  String? get nextUp {
    final ready = _readyLines;
    for (final id in [_pickedNext, _upWhenOpened]) {
      if (id != null && ready.any((l) => l.id == id)) return id;
    }
    return ready.firstOrNull?.id;
  }

  set nextUp(String? id) => _pickedNext = id;

  /// Whether "After a missed one" applies: a miss can happen, and there are
  /// dates for the list to follow (VR6).
  bool get canCarryOn => allowsCarryOn(when.rule) && !waits;

  /// Whether the list goes on after a missed one, where it can.
  bool get carriesOn => canCarryOn && _carryOn;
  set carriesOn(bool on) => _carryOn = on;

  Variations get _list => Variations.list(
    savedLines,
    start: _listStart,
    onMissed: carriesOn ? OnMissedLine.carryOn : OnMissedLine.again,
  );

  /// Where the list starts. Kept when nothing that moves it changed, so an
  /// edit of something else is no edit of the list; otherwise from now with
  /// the line that is up, so that does not jump (VR8).
  ListStart get _listStart {
    final next = nextUp!;
    final loaded = _loadedVersion?.schedule;
    final was = loaded?.variations;
    if (was != null &&
        was.isList &&
        next == _upWhenOpened &&
        loaded!.rule == when.rule &&
        (was.onMissed == OnMissedLine.carryOn) == carriesOn &&
        listEquals(
          [for (final l in was.lines) l.id],
          [for (final l in savedLines) l.id],
        )) {
      return was.start!;
    }
    final view = _view;
    return view == null ? ListStart(today, next) : listStartFor(view, next);
  }

  // ---- Days that differ (G3, VR1) ----------------------------------------

  /// Whether days can differ: only on a daily or picked-weekday schedule
  /// (G3b).
  bool get canVaryByDay => allowsWeekdayTargets(when.rule);

  /// Whether each day has an amount: something is counted.
  bool get hasAmounts => howCounted != HowCounted.check;

  /// Whether days may differ, as chosen; false where they cannot.
  bool get variesByDay => varies == VariesBy.weekday;
  set variesByDay(bool on) => varies = on ? VariesBy.weekday : null;

  /// Whether [day] differs from the others in anything.
  bool differs(int day) =>
      ownTargets.containsKey(day) ||
      ownNames.containsKey(day) ||
      ownTimes.containsKey(day);

  /// The times of the weekdays that have their own (VR9), in day order.
  Map<int, List<String>> get ownTimes => {
    if (variesByDay)
      for (final day in daysOn.toList()..sort()) day: ?_own(_dayTimes[day]),
  };

  /// Gives [day] times of its own; null, or the usual ones, takes them away.
  void setTimesOn(int day, List<String>? slots) {
    _by = VariesBy.weekday;
    if (slots == null || _own(slots) == null) {
      _dayTimes.remove(day);
    } else {
      _dayTimes[day] = slots;
    }
  }

  /// The names of the weekdays that have one, in day order.
  Map<int, String> get ownNames => {
    if (variesByDay)
      for (final day in daysOn.toList()..sort())
        if (_dayNames[day]?.trim() case final name? when name.isNotEmpty)
          day: name,
  };

  /// Names [day]; empty takes its name away.
  void setNameOn(int day, String name) {
    _by = VariesBy.weekday;
    _dayNames[day] = name;
  }

  /// The weekdays it is due on; empty when they are not picked by weekday.
  Set<int> get daysOn => weekdaysOf(when.rule);

  /// The weekdays whose target differs from the usual one, in day order.
  Map<int, num> get ownTargets => {
    if (variesByDay && hasAmounts)
      for (final day in daysOn.toList()..sort())
        if (_dayTargets[day] case final own? when own != target) day: own,
  };

  /// What [day] asks for.
  num targetOn(int day) => ownTargets[day] ?? target;

  /// Gives [day] a target of its own; the usual number makes it an ordinary
  /// day again, which then follows the usual one.
  void setTargetOn(int day, num value) {
    _by = VariesBy.weekday;
    if (value == target) {
      _dayTargets.remove(day);
    } else {
      _dayTargets[day] = value;
    }
  }

  /// Puts [day] back to the usual, with no name or time of its own.
  void sameAsOtherDays(int day) {
    _dayTimes.remove(day);
    _dayTargets.remove(day);
    _dayNames.remove(day);
  }

  /// Whether [day] can be taken off: not the last day left.
  bool canTakeOff(int day) => daysOn.contains(day) && daysOn.length > 1;

  /// Leaves [day] out of the schedule. It comes back as an ordinary day,
  /// unless it is to [keep] what it had: its amount is only being retyped.
  void takeDayOff(int day, {bool keep = false}) {
    if (!canTakeOff(day)) return;
    if (!keep) sameAsOtherDays(day);
    _setDays({...daysOn}..remove(day));
  }

  /// Puts a day that was off back in the schedule, as [takeDayOff] left it.
  void putDayBack(int day, {bool keep = false}) {
    if (daysOn.isEmpty || daysOn.contains(day)) return;
    if (!keep) sameAsOtherDays(day);
    _setDays({...daysOn, day});
  }

  /// Changes the days of a daily or picked-weekday schedule. It is the same
  /// rhythm, so what the person chose under "If you miss one" stays.
  void _setDays(Set<int> days, {bool daily = true}) {
    final before = when;
    if (before.rule case final Every every) _everyDay = every;
    final next = When(
      daily && days.length == 7
          ? _everyDay ?? Every(1, EveryUnit.day, today)
          : Weekdays(days),
    );
    if (_missFor == before.sentence) _missFor = next.sentence;
    _chosenWhen = next;
  }

  // ---- Misses, grace and pauses ------------------------------------------

  /// Whether "If you miss one" applies: not for a schedule that always waits
  /// (a one-off, a chore, no schedule; CH1), the domain's rule (QS79).
  bool get missApplies => !isAvoided && !alwaysWaits(when.rule);

  /// The choice shown and saved for the current schedule.
  OnMiss get miss =>
      (_missFor == null || _missFor == when.sentence ? _miss : null) ??
      _defaultMiss;

  /// Whether what a miss does was picked, and still stands.
  bool get missPicked =>
      missApplies && _hand.contains(SetupPart.miss) && miss != _defaultMiss;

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
      // Without its variations, which never decide this (and which ask it).
      schedule: Schedule(when.rule, slots: shownSlots),
      tracks: tracks,
      policy: basePolicy,
    ),
  );

  /// Whether the item waits until done, so "While paused" applies (L2b): a
  /// one-off or a chore always waits; a calendar schedule only when "If you
  /// miss one" is "It waits until you do it"; "Just log" never does.
  bool get waits =>
      !isAvoided &&
      when.rule is! AsNeeded &&
      (!missApplies || miss == OnMiss.overdue);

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
    if (isAvoided) {
      return (canPickKind ? const Policy() : basePolicy).copyWith(
        behaviour: Behaviour.avoidLimit,
      );
    }
    final p = basePolicy.copyWith(
      graceDays: () => grace,
      slotEvaluation: slotEvaluationFor(schedule, tracks.first.target),
    );
    // U6: the behaviour is saved with the version. One choice on screen sets
    // both switches: missed with a streak, or waiting with none.
    if (!missApplies) return p.withDerivedBehaviour();
    final m = miss;
    return p.copyWith(onMiss: () => m, trackStreak: () => m == OnMiss.fail);
  }
}
