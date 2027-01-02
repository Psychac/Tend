import 'limits.dart';
import 'local_date.dart';
import 'presets.dart';
import 'schedule.dart';
import 'track.dart';
import 'typed_limit.dart';
import 'when.dart';

// A whole setup typed in the name field (AV6a): "Gym every mon, wed and fri
// at 7:10", "Antibiotics every 8 hours for 7 days", "Max 2 coffees a day".
//
// It takes out only the words it understood and leaves every other one in the
// name. When it is not sure, it reads nothing, and the add screen asks: a
// wrong guess that looks right is worse than a question.

/// How much each time, as typed: "30 min", "5 km", "20 pages".
typedef TypedAmount = ({MeasureType type, num value, String unit});

/// What [readTypedItem] found. Whatever is null was not said.
class TypedItem {
  const TypedItem({
    required this.name,
    this.took = false,
    this.kind,
    this.limit,
    this.when,
    this.slots,
    this.cue,
    this.endOn,
    this.amount,
    this.minutesBefore,
  });

  /// The item's name, without the words that set the rest.
  final String name;

  /// Whether words were taken out of the name.
  final bool took;

  /// A limit or something to stop, when the words say so.
  final HabitKind? kind;

  /// How much a limit allows; null when it was not said ("Limit sugar").
  final TypedLimit? limit;
  final When? when;
  final List<String>? slots;

  /// What it comes right after ("after breakfast", CU1).
  final String? cue;
  final LocalDate? endOn;
  final TypedAmount? amount;

  /// Remind this many minutes before.
  final int? minutesBefore;
}

const _words = {
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'twelve': 12,
};

const _dayKeys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
const _monthKeys = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

const _num =
    r'([1-9]\d*|one|two|three|four|five|six|seven|eight|nine|ten|twelve)';
const _d =
    '(?:monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thu|'
    'friday|fri|saturday|sat|sunday|sun)s?';
const _m =
    '(?:january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|'
    'august|aug|september|sept|sep|october|oct|november|nov|december|dec)';
const _fullDay = '(?:mon|tues|wednes|thurs|fri|satur|sun)day';
const _end = r'(?=$|[ ,])';
const _sep = '(?:, and | and | & |, ?| )';
final _commas = _re(', and | and | & |, ?');

/// Patterns are made once: the field is read again at every letter.
final _made = <String, RegExp>{};
RegExp _re(String source) =>
    _made[source] ??= RegExp(source, caseSensitive: false);

num _number(String s) =>
    _words[s.toLowerCase()] ?? num.parse(s.replaceAll(',', ''));

/// The ISO weekday of "Mondays", "tue".
int _weekday(String s) => _dayKeys.indexOf(s.substring(0, 3).toLowerCase()) + 1;
int _month(String s) => _monthKeys.indexOf(s.substring(0, 3).toLowerCase()) + 1;

String _first(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// A time typed any usual way, as "HH:mm": "710", "7:10", "7.10 pm", "19".
/// "5" is the afternoon; "05" and "5am" are the morning. Null for anything
/// that is not a time.
String? readClock(String text) {
  final t = text.trim().toLowerCase();
  if (t == 'noon') return '12:00';
  if (t == 'midnight') return '00:00';
  final m = _re(r'^(\d{1,2})(?:[:. ]?(\d{2}))?\s*(am|pm)?$').firstMatch(t);
  if (m == null) return null;
  var hour = int.parse(m.group(1)!);
  final minute = int.parse(m.group(2) ?? '0');
  final half = m.group(3);
  if (half != null && (hour < 1 || hour > 12)) return null;
  if (half == 'pm' && hour < 12) hour += 12;
  if (half == 'am' && hour == 12) hour = 0;
  if (half == null && RegExp(r'^[1-5]$').hasMatch(m.group(1)!)) hour += 12;
  if (hour > 23 || minute > 59) return null;
  return '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';
}

/// The part of the day a cue belongs to (CU1), so it sorts and reminds like
/// one; null for a cue that could be any time.
String? partOfCue(String cue) {
  final c = cue.toLowerCase();
  if (_re(r'breakfast|waking|wake|brushing').hasMatch(c)) return 'morning';
  if (c.contains('lunch')) return 'afternoon';
  if (_re(r'dinner|\bbed\b|supper').hasMatch(c)) return 'evening';
  return null;
}

/// Reads [text] as typed on [today].
TypedItem readTypedItem(String text, LocalDate today) =>
    _Reader(text, today).read();

class _Reader {
  _Reader(String text, this.today)
    : typed = text.trim(),
      name = text.trim().replaceAll(RegExp(r'\s+'), ' ');

  final String typed;
  final LocalDate today;
  String name;
  bool took = false;
  late RegExpMatch m;

  When? when;
  List<String>? times;
  List<String>? parts;
  String? cue;
  LocalDate? endOn;
  TypedAmount? amount;
  int? before;

  /// Takes what [pattern] matches out of the name, and keeps it in [m].
  bool take(String pattern) {
    final found = _re(pattern).firstMatch(name);
    if (found == null) return false;
    m = found;
    took = true;
    name = name
        .replaceRange(found.start, found.end, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return true;
  }

  void swap(String pattern, String Function(Match m) by) =>
      name = name.replaceFirstMapped(_re(pattern), by);

  /// Days until the next [weekday], 0 when it is today.
  int ahead(int weekday) => (weekday - today.isoWeekday + 7) % 7;

  LocalDate? dateOf(int day, int month, [int? year]) {
    if (day < 1 || day > LocalDate.longestMonth(month)) return null;
    for (var y = year ?? today.year; y < today.year + 9; y++) {
      if (day > DateTime.utc(y, month + 1, 0).day) continue;
      final date = LocalDate(y, month, day);
      if (!date.isBefore(today)) return date;
    }
    return null;
  }

  LocalDate after(num n, String unit) => switch (unit[0].toLowerCase()) {
    'd' => today.addDays(n.toInt()),
    'w' => today.addDays(7 * n.toInt()),
    'm' => today.addMonths(n.toInt()),
    _ => today.addMonths(12 * n.toInt()),
  };

  /// "Every 3 weeks" counts from the last time it was done; "every week" is
  /// on its day.
  void few(num n, EveryUnit unit) => when = n == 1
      ? When(Every(1, unit, today))
      : When(AfterCompletion(n.toInt(), unit));

  void once(LocalDate? on) => when = When(OneTime(on));
  void daily() => when = When(Every(1, EveryUnit.day, today));
  void weekdays(Iterable<int> days) => when = When(Weekdays(days.toSet()));

  TypedItem read() {
    take(
      r'^(?:please )?(?:remind me to|remember to|don[’'
      "'"
      r']t forget to|i (?:need|have|want) to|need to)\s+(?=\S)',
    );
    swap(r'\bhalf an hour\b', (_) => '30 min');
    swap(
      r'\bevery (?:second|2nd) (?=(?:day|week|month|year)\b)',
      (_) => 'every other ',
    );
    swap(
      r'\b(?:on |every )?alternate (day|week|month)s?\b',
      (m) => 'every other ${m[1]}',
    );
    swap(
      r'\b(twice|(?:\d+|three|four) ?(?:x|times)) daily\b',
      (m) => '${m[1]} a day',
    );
    swap(
      r'\bthe first (?=(?:of|in) (?:the|every|each) month)',
      (_) => 'the 1st ',
    );

    if (_avoided() case final found?) return found;
    _reminderAndEnd();
    final each = _timeOfDay();
    _howOften();
    _howMuch(each);
    if (when == null && (each || (times?.length ?? 0) > 1)) daily();

    if (took) {
      for (var i = 0; i < 3; i++) {
        name = name
            .replaceFirst(RegExp(r'[\s,;-]+$'), '')
            .replaceFirst(
              _re(r'\s+(?:on|at|by|every|each|for|from|and|of|the|once)$'),
              '',
            )
            .replaceFirst(_re(r'^(?:and|to|,)\s+'), '');
      }
    }
    if (name.isEmpty) return TypedItem(name: _first(typed));
    final slots = times ?? parts;
    final part = cue == null ? null : partOfCue(cue!);
    return TypedItem(
      name: _first(name),
      took: took,
      when: when,
      slots: cue != null ? [?part] : slots,
      cue: cue,
      endOn: endOn,
      amount: amount,
      minutesBefore: before,
    );
  }

  // ---- A limit, or something to stop (AV6) -------------------------------

  TypedItem? _avoided() {
    TypedItem limited(TypedLimit l) => TypedItem(
      name: l.name,
      took: true,
      kind: l.kind,
      limit: l.kind == HabitKind.limit ? l : null,
    );
    const per =
        '(?:(?:a|per|each|every) (day|week|month)|(daily|weekly|monthly))';
    String spoken(String? a, String? b) =>
        'a ${a ?? const {'daily': 'day', 'weekly': 'week', 'monthly': 'month'}[b!.toLowerCase()]}';
    TypedLimit? parse(String s) => parseTypedLimit(s);

    // "less than 3" is at most 2.
    final less = _re(
      '^(less than|fewer than|under|up to|only) '
      r'([\d,.]+|one|two|three|four|five|six|seven|eight|nine|ten) '
      '(.+?) $per\$',
    ).firstMatch(name);
    if (less != null) {
      var n = _number(less[2]!);
      if (_re('^(less|fewer|under)').hasMatch(less[1]!) && n > 1 && n <= 20) {
        n -= 1;
      }
      final l = parse('max $n ${less[3]} ${spoken(less[4], less[5])}');
      if (l != null) return limited(l);
    }
    // "limit screen time to 2 hours a day"
    final to = _re(
      r'^limit (.+?) to ([\d,.]+|one|two|three|four|five) ?(.*?) ?'
      '$per\$',
    ).firstMatch(name);
    if (to != null) {
      final l = parse(
        '${to[1]}, max ${_number(to[2]!)} '
        '${to[3]!.isEmpty ? '' : '${to[3]} '}${spoken(to[4], to[5])}',
      );
      if (l != null) return limited(l);
    }
    // "max 200 rupees a day on snacks", "max 5000 rupees on food a month"
    final on =
        _re(
          '^(?:max(?:imum)?|at most|no more than|up to|only) '
          r'([\d,.]+) (.+?) '
          '$per (?:on|of) (.+)\$',
        ).firstMatch(name) ??
        _re(
          '^(?:max(?:imum)?|at most|no more than|up to|only) '
          r'([\d,.]+) (\S+) on (.+?) '
          '$per\$',
        ).firstMatch(name);
    if (on != null) {
      final last = on.pattern.toString().contains(r'on (.+?)');
      final (what, a, b) = last
          ? (on[3]!, on[4], on[5])
          : (on[5]!, on[3], on[4]);
      final l = parse('$what, max ${_number(on[1]!)} ${on[2]} ${spoken(a, b)}');
      if (l != null) return limited(l);
    }
    // A comma in "5,000" is not a decimal.
    final plain = name.replaceAllMapped(
      RegExp(r'(\d),(\d{3})\b'),
      (m) => '${m[1]}${m[2]}',
    );
    final l = parse(plain);
    if (l != null && l.kind == HabitKind.limit) return limited(l);
    if (l != null && RegExp(r'\d').hasMatch(name)) {
      if (_re('^(?:max|at most|no more than|limit)').hasMatch(name)) {
        return limited(l); // at most none
      }
    }

    final less2 = _re(r'^(?:limit|less|cut down on|cut down|reduce) (.+)$')
        .firstMatch(name);
    if (less2 != null) {
      return TypedItem(
        name: _first(less2[1]!),
        took: true,
        kind: HabitKind.limit,
      );
    }
    final stop =
        _re(
          r'^(?:stop|quit|give up|no more) '
          r'(?!by\b|at\b|for\b|in\b|over\b|off\b|the\b)(.+)$',
        ).hasMatch(name) ||
        _re(r'^no ([a-z]+(?: (?:food|drinks?))?)$').hasMatch(name);
    return stop && l != null ? limited(l) : null;
  }

  // ---- Reminder and end --------------------------------------------------

  void _reminderAndEnd() {
    const ask = r',?\s*\b(?:and )?(?:remind(?: me)?|reminder)';
    if (take('$ask $_num ?(min|hour|day)[a-z]* (?:before|earlier)\\b')) {
      before =
          _number(m[1]!).toInt() *
          switch (m[2]!.toLowerCase()) {
            'min' => 1,
            'hour' => 60,
            _ => 24 * 60,
          };
    } else if (take('$ask(?: on)? (?:the|a) day before\\b')) {
      before = 24 * 60;
    }
    if (take('\\bfor (?:the next )?$_num (day|week|month)s?\\b')) {
      endOn = after(_number(m[1]!), m[2]!).addDays(-1);
    } else if (take(
      r'\b(?:until|till) (?:the )?(\d{1,2})(?:st|nd|rd|th)?(?: of)? '
      '($_m)\\b',
    )) {
      endOn = dateOf(int.parse(m[1]!), _month(m[2]!));
    }
  }

  // ---- Time of day -------------------------------------------------------

  /// Returns whether it said "every morning", which is also how often.
  bool _timeOfDay() {
    const t = r'(?:\d{1,2}(?:[:.]\d{2})? ?(?:am|pm)?|noon|midnight)';
    if (take('\\b(?:every|each) $_num ?(?:hours|hrs|hour|h)\\b')) {
      final h = _number(m[1]!).toInt();
      if (h >= 4 && 24 % h == 0) {
        daily();
        times = [
          for (var i = 0; i < 24 ~/ h; i++)
            '${'${(8 + i * h) % 24}'.padLeft(2, '0')}:00',
        ]..sort();
      } else {
        name = typed;
        took = false;
      }
    }
    if (take(
          '(?:\\bat|@) ?($t(?:$_sep(?:at )?$t)*)(?=\$|,| (?:every|each|on|by|'
          'tomorrow|today|daily|weekly|for|remind|reminder|until|till|and|'
          'with|in|$_d)\\b)',
        ) ||
        take(
          r'\b(\d{1,2}(?:[:.]\d{2})? ?(?:am|pm)(?:'
          '$_sep'
          r'\d{1,2}(?:[:.]\d{2})? ?(?:am|pm))*)'
          '$_end',
        ) ||
        take(r'(?<=\S )(\d{1,2}:\d{2})$')) {
      final read = {
        for (final x in m[1]!.split(_re(r', and | and | & |, ?| (?=\d)')))
          ?readClock(x.replaceFirst(_re('^at '), '')),
      };
      if (read.isNotEmpty) times = read.toList()..sort();
    }

    const p = '(?:morning|afternoon|evening|night)s?';
    void partsOf(String said) {
      if (times != null) return;
      final found = {
        for (final x in said.split(_re(',? and |, | & ')))
          x.toLowerCase().startsWith('night')
              ? 'evening'
              : x.toLowerCase().replaceFirst(RegExp(r's$'), ''),
      };
      parts = [
        for (final part in const ['morning', 'afternoon', 'evening'])
          if (found.contains(part)) part,
      ];
    }

    var each = false;
    const more = '(?:,? and |, | & )';
    if (take('\\b(?:every|each) ($p(?:$more$p)*)$_end') ||
        take('\\b(?:in the |at )?($p(?:$more$p)+)$_end')) {
      partsOf(m[1]!);
      each = true;
    } else if (take('\\b(?:in the|at|in) ($p)$_end') ||
        take(
          '(?<=\\b(?:(?:every|each|on|by|this|next) $_d|tomorrow)) ($p)$_end',
        ) ||
        take('(?<=\\b$_d) ($p)\$')) {
      partsOf(m[1]!);
    }

    if (times == null) {
      if (!_re(r'^no\b').hasMatch(name) &&
          take(r'\b(?:before bed|in bed|at bedtime|before sleep(?:ing)?)\b')) {
        cue = 'before bed';
      } else if (take(r'\bafter (breakfast|lunch|dinner)\b')) {
        cue = 'after ${m[1]!.toLowerCase()}';
      } else if (take(
        r'\bafter ((?:my |the )?(?:coffee|tea|work|school run|school|gym|'
        r'shower|run|walk|waking up|brushing my teeth))$',
      )) {
        cue = 'after ${m[1]!.toLowerCase()}';
      }
    }
    return each;
  }

  // ---- How often ---------------------------------------------------------

  void _dated(int day, int month, {required bool every, String? year}) {
    if (day < 1 || day > LocalDate.longestMonth(month)) return;
    if (every || _re('birthday|anniversary').hasMatch(name)) {
      when = When(YearDates([YearDate(month, day)]));
      return;
    }
    once(
      (year == null ? null : dateOf(day, month, int.parse(year))) ??
          dateOf(day, month),
    );
  }

  void _howOften() {
    // "every week on Saturday" is "every Saturday".
    swap(
      r'\b(?:every (?:week|month|year)|weekly|monthly|yearly|annually) '
      r'(?:on|by) (?:the )?(?=\S)',
      (_) => 'every ',
    );
    swap(r'\b(?:ever|evry|evey) (?=\d)', (_) => 'every ');
    if (when != null) return;

    // "Pay rent on the 1st" comes round; "Call the bank on the 1st" does not.
    final bare = name.replaceFirst(
      _re(r'\s+(?:on|by|due|every|each)\b.*$'),
      '',
    );
    final regular = usualFor(bare, today) != null;
    const o = r'\d{1,2}(?:st|nd|rd|th)';
    const monthly = ' (?:of )?(?:the |every |each )month';
    final ordered = _re('\\b(?:every|each|on|by|the) (?:the )?$o|$o$monthly')
        .hasMatch(name);
    const nths = 'first|second|2nd|third|3rd|1st|fourth|4th|last';

    if (take(
      r'\b(?:(every|each) |(?:on|by|before|due) )?(?:the )?'
      r'(\d{1,2})(?:st|nd|rd|th)?(?: of)? '
      '($_m)'
      r'(?:,? (20\d\d))?'
      '$_end',
    )) {
      _dated(int.parse(m[2]!), _month(m[3]!), every: m[1] != null, year: m[4]);
    } else if (take(
      r'\b(?:(every|each) |(?:on|by|before|due) )?'
      '($_m)'
      r' (\d{1,2})(?:st|nd|rd|th)?(?:,? (20\d\d))?'
      '$_end',
    )) {
      _dated(int.parse(m[3]!), _month(m[2]!), every: m[1] != null, year: m[4]);
    } else if (take(
      r'\b(?:on |by |every )?(?:the )?last day'
      '(?: of (?:the |every |each )?month)?$_end',
    )) {
      when = const When(MonthDays({MonthDays.lastDay}));
    } else if (take(
      '\\b(?:(?:every|each|on the|on every) ($nths) ($_d)'
      '(?: (?:of|in) (?:the|every|each) month)?|'
      '(?:the )?($nths) ($_d) (?:of|in) (?:the|every|each) month)$_end',
    )) {
      final n = switch ((m[1] ?? m[3]!).toLowerCase()) {
        'first' || '1st' => 1,
        'second' || '2nd' => 2,
        'third' || '3rd' => 3,
        'fourth' || '4th' => 4,
        _ => -1,
      };
      when = When(NthWeekday(n, _weekday(m[2] ?? m[4]!)));
    } else if (ordered &&
        take(
          '\\b(?:(every|each) |on |by )?(?:the )?'
          '($o(?:$_sep(?:the )?$o)*)($monthly| monthly)?$_end',
        )) {
      final days = {
        for (final x in RegExp(r'\d+').allMatches(m[2]!))
          if (int.parse(x[0]!) case final n when n > 0 && n < 32) n,
      };
      if (days.isEmpty) return;
      if (m[1] != null || m[3] != null || days.length > 1 || regular) {
        when = When(MonthDays(days));
      } else {
        var on = today;
        while (on.day != days.single) {
          on = on.addDays(1);
        }
        once(on);
      }
    } else if (take('\\bevery other ($_d)$_end')) {
      when = When(
        Every(2, EveryUnit.week, today.addDays(ahead(_weekday(m[1]!)))),
      );
    } else if (take(r'\b(?:once )?every other (day|week|month|year)\b')) {
      few(2, _unit(m[1]!));
    } else if (take(
      '\\b(?:once )?(?:every|each) $_num ?(day|week|month|year|d|wk)s?\\b',
    )) {
      few(_number(m[1]!), _unit(m[2]!));
    } else if (take(r'\b(?:every fortnight|fortnightly|once a fortnight)\b')) {
      few(2, EveryUnit.week);
    } else if (take(r'\b(?:every quarter|quarterly)\b')) {
      few(3, EveryUnit.month);
    } else if (take(
      '\\b(?:(once|twice)|$_num ?(?:x|times)) ?(?:a|per|each|every|/) ?'
      r'(day|week|month|year)\b',
    )) {
      final n = switch (m[1]?.toLowerCase()) {
        'once' => 1,
        'twice' => 2,
        _ => _number(m[2]!).toInt(),
      };
      switch (m[3]!.toLowerCase()) {
        case 'day':
          daily();
          if (n > 1) {
            amount = (type: MeasureType.count, value: n, unit: 'times');
          }
        case 'year' when n <= 12 && 12 % n == 0:
          n == 1 ? few(1, EveryUnit.year) : few(12 ~/ n, EveryUnit.month);
        case 'year':
          break;
        case final period:
          when = When(
            PeriodQuota(
              period == 'week' ? QuotaPeriod.week : QuotaPeriod.month,
            ),
            times: n,
          );
      }
    } else if (take(
      '\\b(?:every day |daily )?(?:except|but not)(?: on)? '
      '($_d(?:$_sep$_d)*)$_end',
    )) {
      final off = _daysIn(m[1]!);
      weekdays([
        for (var d = 1; d <= 7; d++)
          if (!off.contains(d)) d,
      ]);
    } else if (take('\\b(?:every |on |from )?($_d) ?(?:-|–|to) ?($_d)$_end')) {
      final (a, b) = (_weekday(m[1]!), _weekday(m[2]!));
      weekdays([
        for (var d = 1; d <= 7; d++)
          if (a <= b ? d >= a && d <= b : d >= a || d <= b) d,
      ]);
    } else if (take(
      '\\b(?:every |each |on )?($_d(?:$_sep(?:on |every )?$_d)+)$_end',
    )) {
      weekdays(_daysIn(m[1]!.replaceAll(_re(r'\b(?:on|every) '), '')));
    } else if (take('\\b(?:every|each) ($_d)$_end') ||
        take('\\b(?:on )?(${_fullDay}s)$_end')) {
      weekdays([_weekday(m[1]!)]);
    } else if (take('\\bnext ($_d)$_end')) {
      final days = ahead(_weekday(m[1]!));
      once(today.addDays(days <= 3 ? days + 7 : days));
    } else if (take('\\b(?:by|this|due) ($_d)$_end')) {
      once(today.addDays(ahead(_weekday(m[1]!))));
    } else if (take('\\bon ($_d)$_end') || take('(?<=\\S) ($_fullDay)\$')) {
      final day = _weekday(m[1]!);
      regular ? weekdays([day]) : once(today.addDays(ahead(day)));
    } else if (take(r'\b(?:(?:every|on) )?weekdays\b|\bevery weekday\b')) {
      weekdays(const [1, 2, 3, 4, 5]);
    } else if (take(r'\bthis weekend\b')) {
      once(today.isoWeekday == 7 ? today : today.addDays(ahead(6)));
    } else if (take(
      r'\b(?:(?:every|on|at|on the) )?weekends\b|'
      r'\b(?:every|at the|on the) weekend\b',
    )) {
      weekdays(const [6, 7]);
    } else if (take('\\b(?:in|within) $_num (day|week|month|year)s?\\b')) {
      once(after(_number(m[1]!), m[2]!));
    } else if (take(r'\b(?:the )?day after tomorrow\b')) {
      once(today.addDays(2));
    } else if (take(r"\b(?:by )?tomorrow\b(?![’'])")) {
      once(today.addDays(1));
    } else if (take(r"\btonight\b(?![’'])")) {
      once(today);
      if (times == null) parts = ['evening'];
    } else if (take(r"\b(?:by )?today\b(?![’'])")) {
      once(today);
    } else if (take(r'\bnext (week|month|year)\b')) {
      once(after(1, m[1]!));
    } else if (_re(
          r'^(daily|everyday|weekly|monthly|yearly|annual|quarterly|'
          r'fortnightly) \S',
        ).firstMatch(name)
        case final found?) {
      // "Weekly review" keeps its name.
      switch (found[1]!.toLowerCase()) {
        case 'daily' || 'everyday':
          daily();
        case 'weekly':
          few(1, EveryUnit.week);
        case 'fortnightly':
          few(2, EveryUnit.week);
        case 'monthly':
          few(1, EveryUnit.month);
        case 'quarterly':
          few(3, EveryUnit.month);
        default:
          few(1, EveryUnit.year);
      }
    } else if (take(r'\b(?:every ?day|each day|daily)\b')) {
      daily();
    } else if (take(r'\b(?:every week|each week|weekly)\b')) {
      few(1, EveryUnit.week);
    } else if (take(r'\b(?:every month|each month|monthly)\b')) {
      few(1, EveryUnit.month);
    } else if (take(r'\b(?:every year|each year|yearly|annually)\b')) {
      few(1, EveryUnit.year);
    } else if (take(r'\b(?:just once|once)$')) {
      once(null);
    }
  }

  static EveryUnit _unit(String s) => switch (s[0].toLowerCase()) {
    'd' => EveryUnit.day,
    'w' => EveryUnit.week,
    'm' => EveryUnit.month,
    _ => EveryUnit.year,
  };

  static Set<int> _daysIn(String s) => {
    for (final x in s.split(_commas))
      for (final word in x.split(' '))
        if (word.isNotEmpty) _weekday(word),
  };

  // ---- How much ----------------------------------------------------------

  void _howMuch(bool each) {
    const u =
        'minutes?|mins?|hours?|hrs?|kms?|kilometers|kilometres|miles?|'
        'metres|pages?|chapters?|glass(?:es)?|cups?|steps?|litres?|liters?|'
        'ml|reps?|sets?|push-?ups|sit-?ups|squats|pull-?ups|words';
    const pattern =
        '\\b(?:for )?(\\d[\\d,.]*|one|two|three|four|five|ten|an) ?($u)\\b'
        r'(?: (?:of(?= )|a day\b|per day\b))?';
    if (amount != null) return;
    final aDay = _re('(?:$u) (?:a|per) day').hasMatch(name);
    final rule = when?.rule;
    final counts = rule == null
        ? usualFor(name, today) != null || each || aDay
        : rule is! OneTime && rule is! PeriodQuota;
    if (!counts) return;
    final found = _re(pattern).firstMatch(name);
    if (found == null) return;
    final n = num.tryParse(
      '${_words[found[1]!.toLowerCase()] ?? found[1]!.replaceAll(',', '').replaceFirst(RegExp(r'\.$'), '')}',
    );
    if (n == null || n <= 0) return;
    take(pattern);
    name = name.replaceFirst(_re(r' a day$| per day$'), '');
    final unit = found[2]!.toLowerCase();
    final hours = unit.startsWith('h');
    amount = hours || unit.startsWith('min')
        ? (type: MeasureType.duration, value: hours ? n * 60 : n, unit: 'min')
        : _re('^(?:km|kilo|mile|metre|lit|ml)').hasMatch(unit)
        ? (
            type: MeasureType.quantity,
            value: n,
            unit: unit.startsWith('k') ? 'km' : unit,
          )
        : (type: MeasureType.count, value: n, unit: unit);
    if (when == null && aDay) daily();
    if (_re(r'^(?:do)?$').hasMatch(name.trim())) name = unit;
  }
}

/// What something called [name] usually is, when Tend knows it: a preset with
/// that name, or a name that can only be one of a few well-known things. Null
/// when it does not: the add screen then asks how often.
Preset? usualFor(String name, LocalDate today) {
  final s = name.trim().toLowerCase();
  if (s.isEmpty) return null;
  for (final p in presets) {
    // A birthday has a date of its own.
    if (p.id != 'birthday' && p.name.toLowerCase() == s) return p;
  }
  for (final (pattern, id) in _known) {
    if (_re(pattern).hasMatch(s)) return presetById(id);
  }
  return null;
}

/// Names that say how often by themselves, and the preset they are like.
const _known = [
  (r'^water (?:the |my )?(?:house ?)?plants$', 'plants'),
  (r'^(?:change |wash )?(?:the |my )?(?:bedsheets|sheets)$', 'bedsheets'),
  (
    r'^(?:take out |put out )?(?:the )?(?:trash|bins?|rubbish)(?: out)?$',
    'trash',
  ),
  (r'vitamin|tablet|\bpills?\b|medicine|antibiotic', 'vitamins'),
  (r'brush.*teeth|^meditat|^journal', 'vitamins'),
  (
    r'^(?:pay )?(?:the )?rent$|^pay .*bill|^(?!read|check|show|send).*\bbill$',
    'electricity',
  ),
  (r'^vacuum', 'vacuum'),
  (r'^clean .*fridge$|^fridge$', 'fridge'),
  (r'kettle$', 'kettle'),
  (r'^car service$', 'car-service'),
  (r'^read(?:ing)?(?: \d+ \w+)?(?: at home)?$', 'read'),
  (r'^drink .*water$|^water$', 'water'),
];
