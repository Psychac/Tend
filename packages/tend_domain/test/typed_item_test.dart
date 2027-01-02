// AV6a: a whole setup typed in the name field. 207 things people might type,
// each with the name it should leave and what it should say; "?" is a name
// that must ask how often, and "!" a limit that must ask how much.
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

/// Thursday 10 December 2026.
final today = LocalDate(2026, 12, 10);

const _days = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

String _and(List<String> a) => a.length < 2
    ? a.join()
    : '${a.sublist(0, a.length - 1).join(', ')} and ${a.last}';

String _day(LocalDate d) => d == today
    ? 'today'
    : d == today.addDays(1)
    ? 'tomorrow'
    : '${_days[d.isoWeekday - 1].substring(0, 3)} ${d.day} '
          '${_months[d.month - 1].substring(0, 3)}'
          '${d.year == today.year ? '' : ' ${d.year}'}';

String _nth(int n) => n == -1
    ? 'last day'
    : '$n${switch (n) {
        1 || 21 || 31 => 'st',
        2 || 22 => 'nd',
        3 || 23 => 'rd',
        _ => 'th',
      }}';

String _num(num n) =>
    '$n'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

String _often(When w) => switch (w.rule) {
  Every(n: 1, unit: EveryUnit.day) => 'Every day',
  Every(n: 1, unit: EveryUnit.month) => 'Monthly',
  Every(n: 1, :final unit) => 'Every ${unit.name}',
  Every(n: 12, unit: EveryUnit.month) => 'Every year',
  Every(n: 2, unit: EveryUnit.week, :final anchor) =>
    'Every 2 weeks, on ${_days[anchor.isoWeekday - 1]}',
  Every(:final n, :final unit) ||
  AfterCompletion(:final n, :final unit) => 'Every $n ${unit.name}s',
  Weekdays(:final days) => () {
    final all = [for (final d in days.toList()..sort()) _days[d - 1]];
    return 'Every ${_and(all.length > 2 ? [for (final d in all) d.substring(0, 3)] : all)}'
        ' (${_and(all)})';
  }(),
  MonthDays(:final days) =>
    'Monthly, on the ${_and([for (final d in days) _nth(d)])}',
  NthWeekday(:final n, :final weekday) =>
    'Monthly, on the ${const {1: 'first', 2: 'second', 3: 'third', 4: 'fourth', -1: 'last'}[n]}'
        ' ${_days[weekday - 1]}',
  YearDates(:final dates) =>
    'Every year on ${dates.first.day} ${_months[dates.first.month - 1]}',
  PeriodQuota(:final period) =>
    '${switch (w.times) {
      1 => 'Once',
      2 => 'Twice',
      final n => '$n times',
    }} a ${period.name}',
  OneTime(:final dueOn) =>
    'Just once${dueOn == null ? '' : ', ${_day(dueOn)}'}',
  _ => '${w.rule}',
};

/// What the add screen would say, or "?" or "!" when it must ask.
String _say(TypedItem r) {
  if (r.kind == HabitKind.stop) return 'Counting from today';
  if (r.kind == HabitKind.limit) {
    final l = r.limit;
    if (l == null) return '!';
    final hours = l.type == MeasureType.duration && l.amount % 60 == 0;
    final n = hours ? l.amount ~/ 60 : l.amount;
    final unit = l.type == MeasureType.duration
        ? (hours ? (n == 1 ? 'hour' : 'hours') : 'minutes')
        : l.unit ?? l.name.toLowerCase();
    return 'At most ${_num(n)} $unit a ${l.per?.name ?? 'day'}';
  }
  final usual = usualFor(r.name, today)?.definition(today);
  final when = r.when ?? (usual == null ? null : When(usual.schedule.rule));
  if (when == null) return '?';
  final amount = r.amount;
  return [
    _often(when),
    if (r.cue case final cue?)
      cue
    else if (r.slots case final slots? when slots.isNotEmpty)
      isTimeSlot(slots.first) ? 'at ${_and(slots)}' : 'in the ${_and(slots)}',
    if (amount != null) '${_num(amount.value)} ${amount.unit}',
    if (r.endOn case final end?) 'until ${_day(end)}',
    if (r.minutesBefore case final n?)
      n == 1440
          ? 'the day before'
          : n % 1440 == 0
          ? '${n ~/ 1440} days before'
          : '$n min before',
  ].join(', ');
}

/// text | name | what it says holds each of these, split by ";".
const _phrases = r'''
Change water filter every 3 months|Change water filter|Every 3 months
Clean the fridge every other month|Clean the fridge|Every 2 months
Clean AC filter every 6 weeks|Clean AC filter|Every 6 weeks
Water plants twice a week|Water plants|Twice a week
Water the garden every evening|Water the garden|Every day;in the evening
Brush teeth morning and evening|Brush teeth|in the morning and evening
Brush teeth twice a day|Brush teeth|Every day;2 times
Take medicine at 8am and 8pm|Take medicine|at 08:00 and 20:00
Take medicine every day at 8|Take medicine|Every day;at 08:00
Take antibiotics 3 times a day|Take antibiotics|Every day;3 times
Take antibiotics every 8 hours|Take antibiotics|Every day;at 00:00, 08:00 and 16:00
Take vitamin D every Sunday|Take vitamin D|Every Sunday
Trash on Mondays and Thursdays|Trash|Every Monday and Thursday
Trash Monday and Thursday|Trash|Every Monday and Thursday
Put bins out every Tuesday night|Put bins out|Every Tuesday;in the evening
Recycling every other Friday|Recycling|Every 2 weeks, on Friday
Pay rent on the 1st|Pay rent|on the 1st
Pay rent on 1st of every month|Pay rent|on the 1st
Pay rent every month on the 5th|Pay rent|on the 5th
Pay credit card bill by the 20th|Pay credit card bill|on the 20th
Pay electricity bill monthly|Pay electricity bill|Monthly
Pay rent last day of the month|Pay rent|last day
File taxes every year on 31 July|File taxes|31 July
Renew car insurance every year|Renew car insurance|Every year
Mum's birthday 14 May|Mum's birthday|14 May
Mum's birthday on May 14|Mum's birthday|14 May
Car service every 6 months|Car service|Every 6 months
Haircut every 5 weeks|Haircut|Every 5 weeks
Haircut monthly|Haircut|Monthly
Gym 4x a week|Gym|4 times a week
Gym 4 times per week|Gym|4 times a week
Gym three times a week|Gym|3 times a week
Gym mon wed fri|Gym|Every Mon, Wed and Fri
Gym on weekdays at 6:30am|Gym|Mon, Tue, Wed, Thu and Fri;06:30
Sleep in on weekends|Sleep in|Saturday and Sunday
Read 30 minutes every day|Read|Every day;30 min
Read for 30 min daily|Read|Every day;30 min
Read 20 pages before bed|Read|20 pages
Walk 10000 steps a day|Walk|Every day;10,000 steps
Walk 10,000 steps daily|Walk|10,000 steps
Drink 8 glasses of water|Drink water|8 glasses
Drink 2 litres of water every day|Drink water|2 litres
Run 5km every morning|Run|5 km;in the morning
Run 5 km on saturdays|Run|5 km;Every Saturday
Meditate 10 mins after breakfast|Meditate|10 min;after breakfast
Meditate every morning after coffee|Meditate|Every day;after coffee
Journal at night|Journal|in the evening
Call mum every Sunday at 7pm|Call mum|Every Sunday;at 19:00
Call the dentist|Call the dentist|?
Call the dentist on Friday|Call the dentist|Just once, tomorrow
Call the dentist tomorrow at 10am|Call the dentist|tomorrow;at 10:00
Call the dentist today|Call the dentist|Just once, today
Call the dentist next week|Call the dentist|Just once, Thu 17 Dec
Submit report by Friday|Submit report|Just once
Submit report on 18 December|Submit report|Just once, Fri 18 Dec
Book flights by 20 Jan|Book flights|Just once, Wed 20 Jan
Renew passport in 3 months|Renew passport|Just once
Return library book in 10 days|Return library book|Just once, Sun 20 Dec
Buy milk|Buy milk|?
Max 2 coffees a day|Coffees|At most 2 coffees a day
No more than 2 coffees a day|Coffees|At most 2 coffees a day
Less than 3 cigarettes a day|Cigarettes|At most 2 cigarettes a day
Max 2 coffees daily|Coffees|At most 2 coffees a day
Limit sugar|Sugar|!
At most 1 hour of instagram a day|Instagram|At most 1 hour
Max 5000 rupees on food a month|Food|At most 5,000 rupees a month
Stop smoking|Smoking|Counting from today
Quit smoking|Smoking|Counting from today
No sugar|Sugar|Counting from
Stop biting nails|Biting nails|Counting from
Bathe the dog every 15 days|Bathe the dog|Every 15 days
Bathe the dog once every 2 weeks|Bathe the dog|Every 2 weeks
Dog flea tablet every 30 days remind me the day before|Dog flea tablet|Every 30 days;the day before
Vacuum weekly|Vacuum|Every week
Vacuum every week on Saturday|Vacuum|Every Saturday
Deep clean kitchen first Saturday of the month|Deep clean kitchen|first Saturday
Clean gutters twice a year|Clean gutters|Every 6 months
Team lunch every last Friday|Team lunch|last Friday
Backup laptop every 1st and 15th|Backup laptop|1st and 15th
Date night every fortnight|Date night|Every 2 weeks
Every 3 days water plants|Water plants|Every 3 days
every day read|Read|Every day
Daily standup at 9:30|Daily standup|Every day;at 09:30
Weekly review|Weekly review|Every week
Monthly budget|Monthly budget|Monthly
Watch the sunset|Watch the sunset|?
Visit the market on holiday|Visit the market on holiday|?
Look at the 5 photos|Look at the 5 photos|?
Read at home|Read at home|Every day
Say hi to Sunny|Say hi to Sunny|?
Order from Monday.com|Order from Monday.com|?
Plan march trip|Plan march trip|?
Call May|Call May|?
Pick up Wed dress|Pick up Wed dress|?
Water bill|Water bill|Monthly
Read the bill|Read the bill|?
Runway photos|Runway photos|?
Plant a tree|Plant a tree|?
Fix broken drill|Fix broken drill|?
Medicine for 7 days|Medicine|Every day;until Wed 16 Dec
Stop by the bank|Stop by the bank|?
Quiet time|Quiet time|?
No parking sign for gate|No parking sign for gate|?
Everyday skincare|Everyday skincare|Every day
Change towels ever 4 days|Change towels|Every 4 days
💊 vitamins|💊 vitamins|Every day
Lüften every day|Lüften|Every day
Feed the cat twice daily|Feed the cat|Every day;2 times
Feed the fish every 2 days|Feed the fish|Every 2 days
Change toothbrush every 3 months|Change toothbrush|Every 3 months
Clean my glasses|Clean my glasses|?
Check tyre pressure once a month|Check tyre pressure|Once a month
Empty dishwasher each morning|Empty dishwasher|Every day;in the morning
Iron shirts on Sunday evening|Iron shirts|Just once;in the evening
Laundry every Wednesday and Saturday|Laundry|Every Wednesday and Saturday
Laundry every 4-5 days|Laundry every 4-5 days|?
Mop floors every second week|Mop floors|Every 2 weeks
Water the cactus every three weeks|Water the cactus|Every 3 weeks
Yoga Tuesdays at 6pm|Yoga|Every Tuesday;at 18:00
Yoga tue & thu 18:30|Yoga|Every Tuesday and Thursday;at 18:30
Swim 1 km twice a week|Swim 1 km|Twice a week
Practice guitar 20 min a day|Practice guitar|Every day;20 min
Practice guitar for half an hour every day|Practice guitar|Every day;30 min
Learn Spanish 15 minutes daily after lunch|Learn Spanish|Every day;15 min;after lunch
Write 500 words every day|Write|Every day;500 words
50 pushups every day|Pushups|Every day;50 pushups
Do 50 push-ups daily|Push-ups|Every day;50
Plank 2 minutes every morning|Plank|Every day;2 min;in the morning
Stretch before bed|Stretch|Every day;before bed
Eye drops 3 times a day for 5 days|Eye drops|Every day;3 times;until Mon 14 Dec
Eye drops every 6 hours until 20 December|Eye drops|Every day;until Sun 20 Dec
Insulin at 7:30, 13:00 and 20:00|Insulin|at 07:30, 13:00 and 20:00
Iron tablet on alternate days|Iron tablet|Every 2 days
Pay school fees every quarter|Pay school fees|Every 3 months
Pay EMI on 7th every month|Pay EMI|on the 7th
Recharge phone every 28 days|Recharge phone|Every 28 days
Netflix renewal 23rd of each month|Netflix renewal|on the 23rd
Anniversary 2 February|Anniversary|2 February
Dad's birthday 3rd March remind me 2 days before|Dad's birthday|3 March;2 days before
Renew driving licence by 15 March 2027|Renew driving licence|Just once, Mon 15 Mar 2027
Pick up parcel today at 5|Pick up parcel|today;at 17:00
Dinner with Sam on Saturday at 8pm|Dinner with Sam|Sat 12 Dec;at 20:00
Book dentist in two weeks|Book dentist|Just once, Thu 24 Dec
Cancel free trial before 20 Dec|Cancel free trial|Just once, Sun 20 Dec
Buy gift for Mum's birthday|Buy gift for Mum's birthday|?
Max 3 beers a week|Beers|At most 3 beers a week
At most 30 minutes of TikTok per day|TikTok|At most 30 minutes a day
Only 1 dessert a week|Dessert|At most 1 dessert a week
Max 200 rupees a day on snacks|Snacks|At most 200 rupees a day
Limit screen time to 2 hours a day|Screen time|At most 2 hours a day
Stop eating after 9pm|Eating after 9pm|Counting from
Quit sugar|Sugar|Counting from
No alcohol|Alcohol|Counting from
No phone in bed|No phone in bed|?
Gym every day except Sunday|Gym|Mon, Tue, Wed, Thu, Fri and Sat
Work out Monday to Friday|Work out|Mon, Tue, Wed, Thu and Fri
Standup every weekday at 10|Standup|Mon, Tue, Wed, Thu and Fri;at 10:00
Review goals every Jan 1|Review goals|1 January
Bake bread at the weekend|Bake bread|Saturday and Sunday
Bring 2 glasses to party|Bring 2 glasses to party|?
Meet Tom at 7 Eleven|Meet Tom at 7 Eleven|?
Learn 10 words|Learn 10 words|?
Watch Friday Night Lights|Watch Friday Night Lights|?
Read Monday newspaper|Read Monday newspaper|?
Return May's book|Return May's book|?
Read 1984|Read 1984|?
Water plants every 0 days|Water plants every 0 days|?
Clean the oven every 2 months|Clean the oven|Every 2 months
Change pillow covers every Sunday|Change pillow covers|Every Sunday
Wash the car every second Saturday|Wash the car|second Saturday
Take B12 every Monday morning|Take B12|Every Monday;in the morning
Physio exercises 3x daily for two weeks|Physio exercises|Every day;3 times;until
Walk the dog morning and night|Walk the dog|Every day;in the morning and evening
Walk the dog at 7am and 6pm every day|Walk the dog|Every day;at 07:00 and 18:00
Weigh myself every Friday morning|Weigh myself|Every Friday;in the morning
Water softener salt monthly|Water softener salt|Monthly
Smoke alarm test on the first of the month|Smoke alarm test|on the 1st
Cut nails every 10 days|Cut nails|Every 10 days
Visit grandma every other Sunday|Visit grandma|Every 2 weeks, on Sunday
Study 2 hours on weekdays|Study|Mon, Tue, Wed, Thu and Fri;120 min
Cycle 15 km every Saturday|Cycle|Every Saturday;15 km
Run 7.5 km on Sundays|Run|Every Sunday;7.5 km
Library books due 18 Dec|Library books|Just once, Fri 18 Dec
Renew gym membership next month|Renew gym membership|Just once
Passport photo this weekend|Passport photo|Just once, Sat 12 Dec
Call plumber at 3|Call plumber|?
Car insurance every year on 9 Nov|Car insurance|9 November
Cheat meal once a week|Cheat meal|Once a week
Max 4 hours of gaming a week|Gaming|At most 4 hours a week
No more than one coffee a day|Coffee|At most 1 coffee a day
Quit vaping|Vaping|Counting from
Reduce salt|Salt|!
Remind me to call the bank tomorrow|Call the bank|tomorrow
Don't forget to pay rent on the 3rd|Pay rent|on the 3rd
Thank Maya for dinner|Thank Maya for dinner|?
Buy 3 notebooks|Buy 3 notebooks|?
Finish chapter 5|Finish chapter 5|?
Check on Sunny tomorrow evening|Check on Sunny|tomorrow;in the evening
Flat 402 keys|Flat 402 keys|?
Water the ferns every 5 days at 7pm|Water the ferns|Every 5 days;at 19:00
Plan sprint for March|Plan sprint for March|?
Second opinion|Second opinion|?
Skincare morning and evening|Skincare|in the morning and evening
Change contact lenses every 14 days|Change contact lenses|Every 14 days
Descale the kettle|Descale the kettle|Every 2 months
Pay cook on 1st|Pay cook|Just once
Gratitude note every night|Gratitude note|Every day;in the evening
''';

void main() {
  final rows = [
    for (final line in _phrases.trim().split('\n')) line.split('|'),
  ];
  test('AV6a there are enough of them', () {
    expect(rows.length, greaterThanOrEqualTo(207));
  });
  for (final [text, name, want] in rows) {
    test('AV6a $text', () {
      final r = readTypedItem(text, today);
      final said = _say(r);
      expect(r.name, name, reason: said);
      if (want == '?' || want == '!') {
        expect(said, want);
      } else {
        for (final part in want.split(';')) {
          expect(said, contains(part));
        }
      }
    });
  }

  test('AV6a a name with nothing in it is left alone', () {
    final r = readTypedItem('buy milk', today);
    expect(r.name, 'Buy milk');
    expect(r.took, isFalse);
  });

  test('AV6a times as people type them', () {
    for (final (typed, clock) in const [
      ('710', '07:10'),
      ('7:10', '07:10'),
      ('7.10 pm', '19:10'),
      ('19', '19:00'),
      ('9pm', '21:00'),
      ('5', '17:00'),
      ('05', '05:00'),
      ('5am', '05:00'),
      ('12am', '00:00'),
      ('noon', '12:00'),
      ('25', null),
      ('7:99', null),
      ('13pm', null),
      ('', null),
      ('soon', null),
    ]) {
      expect(readClock(typed), clock, reason: typed);
    }
  });

  test('CU1 the part of the day a cue belongs to', () {
    expect(partOfCue('after breakfast'), 'morning');
    expect(partOfCue('after lunch'), 'afternoon');
    expect(partOfCue('before bed'), 'evening');
    expect(partOfCue('after the gym'), isNull);
  });
}
