/// The icons an item can have (AP1): the fixed set, grouped as the picker
/// shows it, with the words that find each one (AP2).
///
/// The app draws them (tech spec TX67), so nothing here is a drawing.
library;

import 'appearance.dart';

/// One icon: its [key] is stored on items, so it is never renamed.
class ItemIcon {
  const ItemIcon(this.key, this.label, [this.words = const []]);

  final String key;

  /// What it is called, for screen readers and search.
  final String label;

  /// Words and phrases in an item's name that suggest this icon. In
  /// lower case; a word or phrase belongs to one icon only.
  final List<String> words;
}

class IconGroup {
  const IconGroup(this.name, this.icons);
  final String name;
  final List<ItemIcon> icons;
}

/// Data, kept in one file so the list is easy to edit.
const iconGroups = [
  IconGroup('Health and self-care', [
    ItemIcon('pill', 'Medicine', [
      'pill',
      'tablet',
      'medicine',
      'medication',
      'vitamin',
      'supplement',
      'creatine',
      'omega',
      'meds',
    ]),
    ItemIcon('drop', 'Water', ['water', 'drink', 'hydrate']),
    ItemIcon('tooth', 'Teeth', [
      'tooth',
      'teeth',
      'floss',
      'dentist',
      'brush teeth',
      'mouthwash',
      'retainer',
    ]),
    ItemIcon('bath', 'Bath and shower', [
      'bath',
      'bathroom',
      'shower',
      'bathtub',
    ]),
    ItemIcon('skincare', 'Skincare', [
      'skincare',
      'skin',
      'sunscreen',
      'moisturise',
      'moisturize',
      'face',
      'lotion',
      'serum',
      'soap',
    ]),
    ItemIcon('razor', 'Shaving', ['shave', 'razor', 'beard', 'trim']),
    ItemIcon('sleep', 'Sleep', ['sleep', 'bedtime', 'nap', 'night', 'asleep']),
    ItemIcon('sunrise', 'Morning', [
      'morning',
      'wake',
      'sunrise',
      'wake up',
      'alarm',
    ]),
    ItemIcon('sun', 'Sunlight', [
      'sun',
      'sunlight',
      'outside',
      'outdoors',
      'daylight',
    ]),
    ItemIcon('pulse', 'Heart health', [
      'pulse',
      'cardio',
      'blood pressure',
      'heart rate',
      'bp',
    ]),
    ItemIcon('doctor', 'Doctor', [
      'doctor',
      'checkup',
      'appointment',
      'physio',
      'hospital',
      'clinic',
      'health',
    ]),
    ItemIcon('vaccine', 'Injection', [
      'vaccine',
      'injection',
      'insulin',
      'jab',
      'booster',
      'blood test',
    ]),
    ItemIcon('scales', 'Weight', ['weigh', 'weight', 'scales']),
    ItemIcon('eye', 'Eyes', [
      'eye',
      'glasses',
      'contacts',
      'lenses',
      'optician',
    ]),
    ItemIcon('lungs', 'Breathing', [
      'breathe',
      'breathing',
      'breathwork',
      'inhaler',
      'lungs',
    ]),
    ItemIcon('nosmoking', 'No smoking', [
      'smoke',
      'smoking',
      'cigarette',
      'vape',
      'vaping',
      'tobacco',
    ]),
  ]),
  IconGroup('Fitness', [
    ItemIcon('gym', 'Gym', [
      'gym',
      'workout',
      'exercise',
      'lift',
      'weights',
      'strength',
      'pushup',
      'push ups',
      'squat',
      'plank',
      'training',
      'fitness',
      'abs',
      'sport',
    ]),
    ItemIcon('run', 'Running', ['run', 'jog', 'sprint', 'marathon']),
    ItemIcon('walk', 'Walking', ['walk', 'stroll']),
    ItemIcon('steps', 'Steps', ['steps', 'shoe', 'sneakers']),
    ItemIcon('stretch', 'Stretching', [
      'stretch',
      'mobility',
      'posture',
      'warm up',
    ]),
    ItemIcon('yoga', 'Yoga', ['yoga', 'pilates']),
    ItemIcon('swim', 'Swimming', ['swim', 'pool']),
    ItemIcon('bike', 'Cycling', ['bike', 'bicycle', 'cycle', 'spin']),
    ItemIcon('hike', 'Hiking', ['hike', 'trek', 'climb']),
    ItemIcon('stairs', 'Stairs', ['stairs']),
    ItemIcon('football', 'Football', ['football', 'soccer', 'futsal']),
    ItemIcon('basketball', 'Basketball', ['basketball']),
    ItemIcon('tennis', 'Tennis', [
      'tennis',
      'badminton',
      'squash',
      'padel',
      'pickleball',
    ]),
    ItemIcon('cricket', 'Cricket', ['cricket']),
    ItemIcon('karate', 'Martial arts', [
      'karate',
      'judo',
      'boxing',
      'taekwondo',
      'martial',
      'kickboxing',
      'dance',
    ]),
  ]),
  IconGroup('Food and drink', [
    ItemIcon('meal', 'Meals', [
      'meal',
      'breakfast',
      'lunch',
      'dinner',
      'eat',
      'food',
      'protein',
      'calories',
      'diet',
      'fasting',
    ]),
    ItemIcon('cook', 'Cooking', [
      'cook',
      'bake',
      'baking',
      'recipe',
      'meal prep',
    ]),
    ItemIcon('apple', 'Fruit', ['fruit', 'apple', 'snack']),
    ItemIcon('salad', 'Vegetables', [
      'salad',
      'vegetable',
      'veg',
      'veggies',
      'greens',
      'healthy',
      'eat healthy',
    ]),
    ItemIcon('coffee', 'Coffee and tea', ['coffee', 'tea', 'caffeine']),
    ItemIcon('sweets', 'Sweets', [
      'sugar',
      'sweets',
      'candy',
      'chocolate',
      'dessert',
      'junk',
      'junk food',
    ]),
    ItemIcon('alcohol', 'Alcohol', [
      'alcohol',
      'beer',
      'wine',
      'drinking',
      'sober',
    ]),
  ]),
  IconGroup('Mind and learning', [
    ItemIcon('book', 'Reading', [
      'read',
      'book',
      'page',
      'chapter',
      'library',
      'novel',
      'kindle',
    ]),
    ItemIcon('meditate', 'Meditation', [
      'meditate',
      'meditation',
      'mindfulness',
      'calm',
      'relax',
    ]),
    ItemIcon('pray', 'Prayer', [
      'pray',
      'prayer',
      'namaz',
      'salah',
      'puja',
      'bible',
      'quran',
      'church',
      'temple',
      'mosque',
      'worship',
    ]),
    ItemIcon('journal', 'Journal', [
      'journal',
      'diary',
      'gratitude',
      'reflect',
      'notebook',
    ]),
    ItemIcon('write', 'Writing', [
      'write',
      'essay',
      'blog',
      'novel writing',
      'poem',
    ]),
    ItemIcon('study', 'Study', [
      'study',
      'class',
      'course',
      'exam',
      'homework',
      'learn',
      'revise',
      'revision',
      'school',
      'lesson',
      'assignment',
    ]),
    ItemIcon('language', 'Languages', [
      'language',
      'spanish',
      'french',
      'german',
      'hindi',
      'english',
      'japanese',
      'duolingo',
      'vocabulary',
    ]),
    ItemIcon('code', 'Coding', [
      'code',
      'coding',
      'programming',
      'github',
      'leetcode',
    ]),
    ItemIcon('focus', 'Focus', ['focus', 'deep work', 'goal', 'pomodoro']),
    ItemIcon('plan', 'Planning', [
      'plan',
      'review',
      'todo',
      'list',
      'priorities',
      'organise',
      'organize',
    ]),
    ItemIcon('brain', 'Mind', [
      'brain',
      'therapy',
      'therapist',
      'mental',
      'memory',
    ]),
    ItemIcon('mood', 'Mood', ['mood', 'smile', 'happy', 'feelings']),
    ItemIcon('nophone', 'Less phone', [
      'no phone',
      'social media',
      'screen time',
      'doomscrolling',
      'scrolling',
      'instagram',
      'tiktok',
      'screen',
    ]),
  ]),
  IconGroup('Hobbies', [
    ItemIcon('music', 'Music', [
      'music',
      'song',
      'violin',
      'drums',
      'guitar',
      'ukulele',
      'instrument',
      'band',
    ]),
    ItemIcon('piano', 'Piano', ['piano', 'keyboard']),
    ItemIcon('sing', 'Singing', [
      'sing',
      'singing',
      'choir',
      'podcast',
      'vocal',
    ]),
    ItemIcon('paint', 'Art', [
      'paint',
      'draw',
      'sketch',
      'art',
      'watercolour',
      'watercolor',
      'design',
    ]),
    ItemIcon('camera', 'Photography', [
      'camera',
      'photo',
      'photography',
      'video',
    ]),
    ItemIcon('game', 'Gaming', [
      'game',
      'gaming',
      'xbox',
      'playstation',
      'nintendo',
    ]),
    ItemIcon('chess', 'Chess', ['chess', 'board game']),
    ItemIcon('puzzle', 'Puzzles', [
      'puzzle',
      'crossword',
      'sudoku',
      'wordle',
      'jigsaw',
    ]),
    ItemIcon('film', 'Films', ['film', 'movie', 'cinema']),
    ItemIcon('tv', 'TV', ['tv', 'television', 'series', 'netflix', 'show']),
    ItemIcon('sew', 'Sewing', ['sew', 'embroidery', 'stitch']),
    ItemIcon('knit', 'Knitting', ['knit', 'crochet', 'yarn']),
    ItemIcon('craft', 'Crafts and haircuts', [
      'craft',
      'scissors',
      'haircut',
      'hair',
      'barber',
      'origami',
      'nails',
    ]),
    ItemIcon('camp', 'Camping', ['camp', 'camping', 'tent']),
    ItemIcon('travel', 'Travel', [
      'travel',
      'flight',
      'trip',
      'holiday',
      'vacation',
      'plane',
    ]),
  ]),
  IconGroup('Home', [
    ItemIcon('home', 'Home', ['home', 'house', 'flat', 'rent', 'mortgage']),
    ItemIcon('bed', 'Bed', [
      'bed',
      'bedsheets',
      'sheets',
      'bedding',
      'mattress',
      'pillow',
      'duvet',
      'linen',
    ]),
    ItemIcon('clean', 'Cleaning', [
      'clean',
      'wipe',
      'dust',
      'disinfect',
      'scrub',
      'windows',
      'counters',
    ]),
    ItemIcon('vacuum', 'Vacuuming', [
      'vacuum',
      'hoover',
      'mop',
      'sweep',
      'floor',
      'carpet',
    ]),
    ItemIcon('dishes', 'Dishes', ['dishes', 'dishwasher', 'washing up']),
    ItemIcon('laundry', 'Laundry', [
      'laundry',
      'washing',
      'washing machine',
      'towels',
      'dryer',
      'clothes',
      'curtains',
    ]),
    ItemIcon('iron', 'Ironing', ['iron', 'ironing']),
    ItemIcon('tidy', 'Tidying', ['tidy', 'declutter', 'sofa', 'living room']),
    ItemIcon('bin', 'Bins', ['trash', 'bin', 'rubbish', 'garbage', 'waste']),
    ItemIcon('recycle', 'Recycling', ['recycle', 'recycling', 'compost']),
    ItemIcon('fridge', 'Fridge', [
      'fridge',
      'freezer',
      'refrigerator',
      'defrost',
    ]),
    ItemIcon('oven', 'Oven', [
      'oven',
      'cooker',
      'stove',
      'hob',
      'microwave',
      'kitchen',
    ]),
    ItemIcon('kettle', 'Kettle', ['kettle', 'descale', 'teapot']),
    ItemIcon('toilet', 'Toilet', ['toilet', 'loo', 'toilet paper']),
    ItemIcon('filter', 'Filter', ['filter', 'purifier']),
    ItemIcon('aircon', 'Air conditioning', [
      'ac',
      'air conditioner',
      'air conditioning',
      'aircon',
      'heating',
      'boiler',
      'hvac',
      'ac filter',
    ]),
    ItemIcon('bulb', 'Light', ['bulb', 'light', 'lamp']),
    ItemIcon('repair', 'Repairs', [
      'repair',
      'fix',
      'plumber',
      'maintenance',
      'smoke alarm',
      'tool',
    ]),
    ItemIcon('diy', 'DIY', [
      'diy',
      'hammer',
      'build',
      'woodwork',
      'woodworking',
    ]),
    ItemIcon('plant', 'Plants', ['plant', 'houseplant', 'repot']),
    ItemIcon('garden', 'Garden', [
      'garden',
      'gardening',
      'weed',
      'weeding',
      'dig',
    ]),
    ItemIcon('lawn', 'Lawn', ['lawn', 'mow', 'grass']),
    ItemIcon('shopping', 'Shopping', [
      'shopping',
      'groceries',
      'grocery',
      'shop',
      'supermarket',
      'buy',
    ]),
  ]),
  IconGroup('Money and admin', [
    ItemIcon('bill', 'Bills', [
      'bill',
      'pay',
      'tax',
      'invoice',
      'subscription',
      'expenses',
    ]),
    ItemIcon('power', 'Electricity', [
      'electricity',
      'power',
      'energy',
      'electricity bill',
      'meter',
    ]),
    ItemIcon('savings', 'Savings', [
      'save',
      'savings',
      'invest',
      'sip',
      'pension',
      'save money',
    ]),
    ItemIcon('money', 'Money', [
      'money',
      'cash',
      'budget',
      'spend',
      'salary',
      'spending',
    ]),
    ItemIcon('card', 'Bank card', ['card', 'credit', 'bank', 'loan', 'emi']),
    ItemIcon('shield', 'Insurance', ['insurance', 'warranty', 'security']),
    ItemIcon('document', 'Documents', [
      'document',
      'paperwork',
      'form',
      'contract',
      'papers',
      'file',
    ]),
    ItemIcon('passport', 'ID and passport', [
      'passport',
      'licence',
      'license',
      'visa',
      'id',
    ]),
    ItemIcon('calendar', 'Calendar', [
      'calendar',
      'meeting',
      'event',
      'date',
      'renew',
    ]),
    ItemIcon('work', 'Work', ['work', 'job', 'office', 'timesheet', 'report']),
    ItemIcon('email', 'Email and post', [
      'email',
      'mail',
      'inbox',
      'post',
      'letter',
    ]),
    ItemIcon('computer', 'Computer', ['computer', 'laptop', 'pc']),
    ItemIcon('backup', 'Backup', ['backup', 'back up', 'sync', 'cloud']),
    ItemIcon('wifi', 'Internet', ['wifi', 'internet', 'broadband', 'router']),
    ItemIcon('web', 'Website', ['website', 'domain', 'web', 'hosting']),
    ItemIcon('key', 'Keys and passwords', ['key', 'password', 'lock']),
  ]),
  IconGroup('Getting around', [
    ItemIcon('car', 'Car', ['car', 'drive', 'driving', 'parking']),
    ItemIcon('service', 'Car service', [
      'car service',
      'oil',
      'engine',
      'mot',
      'tyre',
      'tire',
      'servicing',
    ]),
    ItemIcon('fuel', 'Fuel', ['fuel', 'petrol', 'diesel', 'gas']),
    ItemIcon('motorbike', 'Motorbike', ['motorbike', 'motorcycle', 'scooter']),
  ]),
  IconGroup('People and pets', [
    ItemIcon('phone', 'Call', [
      'phone',
      'call',
      'ring',
      'mum',
      'mom',
      'dad',
      'parent',
      'grandma',
      'grandpa',
    ]),
    ItemIcon('message', 'Message', ['message', 'text', 'reply', 'whatsapp']),
    ItemIcon('friends', 'Friends and family', [
      'friend',
      'family',
      'visit',
      'meet up',
      'party',
      'kids',
      'brother',
      'sister',
    ]),
    ItemIcon('baby', 'Baby', ['baby', 'nappy', 'diaper', 'stroller']),
    ItemIcon('gift', 'Gift', ['gift', 'present']),
    ItemIcon('cake', 'Birthday', ['birthday', 'cake', 'anniversary']),
    ItemIcon('heart', 'Love', [
      'heart',
      'love',
      'wife',
      'husband',
      'partner',
      'date night',
      'kindness',
      'volunteer',
      'donate',
    ]),
    ItemIcon('dog', 'Dog', ['dog', 'puppy']),
    ItemIcon('cat', 'Cat', ['cat', 'kitten', 'litter']),
    ItemIcon('paw', 'Pets', ['pet', 'vet', 'paw', 'groom']),
    ItemIcon('fish', 'Fish', ['fish', 'aquarium', 'fishing']),
  ]),
  IconGroup('Anything', [
    ItemIcon('star', 'Star', ['star', 'favourite', 'favorite']),
    ItemIcon('trophy', 'Trophy', ['trophy', 'win', 'challenge', 'competition']),
    ItemIcon('flame', 'Flame', ['flame', 'fire', 'streak']),
    ItemIcon('bell', 'Reminder', ['bell', 'remember', 'remind', 'reminder']),
    ItemIcon('dot', 'Dot'),
  ]),
];

/// The ones shown before the rest are asked for: what people track most.
const commonIcons = [
  'gym', 'drop', 'walk', 'run', 'book', 'pill', //
  'sleep', 'meditate', 'clean', 'bill', 'phone',
];

/// The icon with [key], or `dot` for an unknown one (AP3).
ItemIcon iconByKey(String key) => _byKey[key] ?? _byKey[fallbackIcon]!;

/// The icon keys, in picker order. `dot` is the fallback.
final List<String> itemIcons = [
  for (final g in iconGroups)
    for (final i in g.icons) i.key,
];

final _byKey = {
  for (final g in iconGroups)
    for (final i in g.icons) i.key: i,
};

bool isKnownIcon(String key) => _byKey.containsKey(key);

/// The key to draw: [key] if known, else the fallback (AP3). The stored key
/// is never rewritten.
String drawnIcon(String key) => isKnownIcon(key) ? key : fallbackIcon;

/// The icon for an item with no preset (AP2), from the words in [name], else
/// `dot`. The longest phrase wins ("social media"), then the last word: a
/// name ends with what it is about ("Walk the dog", "Car insurance"). What
/// follows "before", "with" and the like counts only when nothing before it
/// matches ("Read before bed").
String iconForName(String name) {
  var part = <String>[];
  for (final word in [..._split(name), null]) {
    if (word != null && !_joins.contains(word)) {
      if (!_filler.contains(word)) part.add(word);
      continue;
    }
    final icon = _iconIn(part);
    if (icon != null) return icon;
    part = [];
  }
  return fallbackIcon;
}

String? _iconIn(List<String> part) {
  String? icon;
  var longest = 0;
  for (var end = 1; end <= part.length; end++) {
    for (final (phrase, key) in _phrases) {
      final start = end - phrase.length;
      if (phrase.length < longest || start < 0) continue;
      var same = true;
      for (var i = 0; same && i < phrase.length; i++) {
        same = _sameWord(phrase[i], part[start + i]);
      }
      if (!same) continue;
      longest = phrase.length;
      icon = key;
    }
  }
  return icon;
}

/// The icon groups with only what [query] finds, by label or word; a group
/// with nothing left is dropped. All of them if empty.
List<IconGroup> filterIcons(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return iconGroups;
  bool starts(String s) => s.startsWith(q) || s.contains(' $q');
  return [
    for (final g in iconGroups)
      if ([
            for (final i in g.icons)
              if (starts(i.label.toLowerCase()) || i.words.any(starts)) i,
          ]
          case final found when found.isNotEmpty)
        IconGroup(g.name, found),
  ];
}

final List<(List<String>, String)> _phrases = [
  for (final g in iconGroups)
    for (final i in g.icons)
      for (final w in i.words) (w.split(' '), i.key),
];

const _joins = {
  'after', 'at', 'before', 'by', 'during', 'for', 'from', 'in', 'on', //
  'until', 'when', 'while', 'with', 'without',
};
const _filler = {'a', 'an', 'and', 'my', 'of', 'our', 'the', 'to'};

List<String> _split(String s) => [
  for (final w in s.toLowerCase().split(RegExp('[^a-z]+')))
    if (w.isNotEmpty) w,
];

/// Whether [said] is [word] or a form of it: plants, dishes, reading,
/// running, cycling, batteries. Not any longer word: "plan" is not "plant".
bool _sameWord(String word, String said) {
  if (said == word) return true;
  if (word.length < 3 || said.length <= word.length) return false;
  final cut = word.substring(0, word.length - 1);
  final last = word[word.length - 1];
  return {
    '${word}s',
    '${word}es',
    '${word}ing',
    '$word${last}ing',
    if (last == 'e') '${cut}ing',
    if (last == 'y') '${cut}ies',
  }.contains(said);
}
