import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

Item _item({String? colour, String? icon, String? presetId, String? name}) =>
    Item(
      id: 'item-1',
      name: name ?? 'Thing',
      timezone: 'UTC',
      createdBy: 'u1',
      createdAt: t0,
      presetId: presetId,
      colour: colour,
      icon: icon,
    );

/// [it] as read back from a row saved before colours and icons.
Item _oldRow(Item it) =>
    Item.fromRow({...it.toRow(), 'colour': null, 'icon': null});

void main() {
  group('palette and icons (AP1)', () {
    test('AP1 ten colours and the icon keys, dot among them', () {
      expect(itemColours, [
        'rose',
        'blue',
        'amber',
        'violet',
        'green',
        'teal',
        'coral',
        'prussian',
        'absinthe',
        'rosewood',
      ]);
      expect({for (final c in itemColours) colourName(c)}.length, 10);
      expect(itemIcons.toSet().length, itemIcons.length);
      expect(itemIcons, contains(fallbackIcon));
      expect(itemColours, contains(fallbackColour));
    });

    test('AP1 every preset uses a known colour and icon', () {
      for (final p in presets) {
        expect(isKnownColour(p.colour), isTrue, reason: p.id);
        expect(isKnownIcon(p.icon), isTrue, reason: p.id);
      }
    });

    test('AP1 colour and icon survive the row round trip', () {
      final row = _item(colour: 'violet', icon: 'star').toRow();
      expect(row['colour'], 'violet');
      expect(row['icon'], 'star');
      final back = Item.fromRow(row);
      expect(back.colour, 'violet');
      expect(back.icon, 'star');
    });
  });

  group('a new item\'s look (AP2)', () {
    test('AP2 a preset item takes the preset\'s colour and icon', () {
      final water = presets.firstWhere((p) => p.id == 'water');
      final n = createFromPreset(ctx(), water).require;
      expect(n.item.colour, water.colour);
      expect(n.item.icon, water.icon);
    });

    test('AP2 a picked colour and icon win over the preset\'s', () {
      final n = createItem(
        ctx(),
        name: 'Water',
        schedule: daily(),
        presetId: 'water',
        colour: 'coral',
        icon: 'heart',
      ).require;
      expect(n.item.colour, 'coral');
      expect(n.item.icon, 'heart');
    });

    test(
      'AP2 with no preset the colour is the least used among active items',
      () {
        final n = createItem(
          ctx(),
          name: 'Practise guitar',
          schedule: daily(),
          coloursInUse: ['rose', 'blue', 'amber', 'rose'],
        ).require;
        expect(n.item.colour, 'violet');
      },
    );

    test('AP2 least used: ties go to palette order, unknown keys ignored', () {
      expect(leastUsedColour(const []), 'rose');
      expect(leastUsedColour(['rose', 'mauve']), 'blue');
      expect(
        leastUsedColour([...itemColours, 'rose', 'blue', 'amber']),
        'violet',
      );
    });

    test('AP1 icon keys fit a drawable name; each word finds one icon', () {
      final seen = <String, String>{};
      for (final g in iconGroups) {
        for (final i in g.icons) {
          expect(i.key, matches(RegExp(r'^[a-z]+$')));
          expect(i.label, isNotEmpty);
          for (final w in i.words) {
            expect(w, matches(RegExp(r'^[a-z]+( [a-z]+)*$')));
            expect(seen[w], isNull, reason: '$w: ${i.key} and ${seen[w]}');
            seen[w] = i.key;
            expect(iconForName(w), i.key, reason: w);
          }
        }
      }
      expect(itemIcons, containsAll(commonIcons));
    });

    test('AP1 the first icon keys are all still there', () {
      expect(
        itemIcons,
        containsAll([
          'pill', 'drop', 'walk', 'gym', 'book', 'plant', 'phone', 'bed', //
          'bin', 'home', 'filter', 'car', 'gift', 'heart', 'star', 'run',
        ]),
      );
    });

    test('AP1 search finds icons by label, word or the start of one', () {
      List<String> found(String q) => [
        for (final g in filterIcons(q))
          for (final i in g.icons) i.key,
      ];
      expect(found(''), itemIcons);
      expect(found('Guitar'), ['music']);
      expect(found('denti'), ['tooth']);
      expect(found('media'), contains('nophone'));
      expect(found('zzzz'), isEmpty);
    });

    test('AP2 with no preset the icon comes from the words in the name', () {
      expect(iconForName('Water the plants'), 'plant');
      expect(iconForName('Drink water'), 'drop');
      expect(iconForName('Gym session'), 'gym');
      expect(iconForName('Read a chapter'), 'book');
    });

    test('AP2 what people track most gets a fitting icon', () {
      const names = {
        'Go to the gym': 'gym',
        'Exercise 30 minutes': 'gym',
        '10,000 steps': 'steps',
        'GitHub activity': 'code',
        'Drink 8 glasses of water': 'drop',
        'Morning water': 'drop',
        'Morning stretch': 'stretch',
        'Do pushups': 'gym',
        'Running': 'run',
        'Sleep 8 hours': 'sleep',
        'Take vitamins': 'pill',
        'Read 10 pages': 'book',
        'Brush teeth': 'tooth',
        'Practice coding': 'code',
        'No alcohol': 'alcohol',
        'No junk food': 'sweets',
        'In bed by 10pm': 'bed',
        'Deep work session': 'focus',
        'Plan tomorrow': 'plan',
        'No social media': 'nophone',
        'Practice language': 'language',
        'Skincare routine': 'skincare',
        'Eat fruit': 'apple',
        'Take the stairs': 'stairs',
        'Make bed': 'bed',
        'Quit smoking': 'nosmoking',
        'Practise guitar': 'music',
        'Wash the dishes': 'dishes',
        'Do the laundry': 'laundry',
        'Clean the oven': 'oven',
        'Pay rent': 'home',
        'Electricity bill': 'power',
        'Credit card bill': 'bill',
        'Buy groceries': 'shopping',
        'Call mum': 'phone',
      };
      for (final MapEntry(key: name, value: icon) in names.entries) {
        expect(iconForName(name), icon, reason: name);
      }
    });

    test('AP2 the last thing named wins, before any "after" or "with"', () {
      expect(iconForName('Walk the dog'), 'dog');
      expect(iconForName('Car insurance'), 'shield');
      expect(iconForName('Read before bed'), 'book');
      expect(iconForName('Walk after dinner'), 'walk');
      expect(iconForName('Take pills with water'), 'pill');
    });

    test('AP2 a longer word is not a match', () {
      expect(iconForName('Plant a seed'), 'plant');
      expect(iconForName('Carnival'), 'dot');
    });

    test('AP2 nothing close: the icon is dot', () {
      expect(iconForName('Ponder zebras'), 'dot');
      expect(iconForName(''), 'dot');
      expect(iconForName('a to of'), 'dot');
    });

    test('AP2 an item saved before colours gets a steady one', () {
      final a = _oldRow(_item());
      final b = _oldRow(_item());
      expect(a.colour, b.colour);
      expect(isKnownColour(a.colour), isTrue);
      expect(a.colour, colourForOldItem('item-1'));
      // The colours these had when there were seven.
      expect(
        [for (var i = 1; i <= 8; i++) colourForOldItem('item-$i')],
        ['rose', 'blue', 'amber', 'violet', 'green', 'teal', 'coral', 'rose'],
      );
    });

    test('AP2 an old preset item gets the preset\'s look', () {
      final gym = presets.firstWhere((p) => p.id == 'gym');
      final it = _oldRow(_item(presetId: 'gym'));
      expect(it.colour, gym.colour);
      expect(it.icon, gym.icon);
    });
  });

  group('unknown keys (AP3)', () {
    test('AP3 an unknown key is kept and drawn with the fallback', () {
      final it = Item.fromRow({
        ..._item().toRow(),
        'colour': 'ultraviolet',
        'icon': 'rocket',
      });
      expect(it.colour, 'ultraviolet');
      expect(it.icon, 'rocket');
      expect(it.toRow()['colour'], 'ultraviolet');
      expect(drawnColour(it.colour), fallbackColour);
      expect(drawnIcon(it.icon), fallbackIcon);
      expect(drawnColour('rose'), 'rose');
      expect(drawnIcon('pill'), 'pill');
    });
  });

  group('copyWith', () {
    test('PR1 changes only what it is given', () {
      final it = _item(colour: 'blue', icon: 'book', name: 'Read');
      final c = it.copyWith(colour: 'green');
      expect(c.colour, 'green');
      expect(c.icon, 'book');
      expect(c.name, 'Read');
      expect(c.id, it.id);
      expect(c.createdAt, it.createdAt);
    });
  });
}
