import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

class _Zones implements ZoneResolver {
  @override
  Duration offsetAt(String zone, DateTime instant) => Duration.zero;
}

int _id = 0;

WriteContext _ctx() => WriteContext(
  userId: 'u1',
  deviceId: 'd1',
  deviceZone: 'UTC',
  clock: FixedClock(DateTime.utc(2026, 12, 5, 9)),
  zones: _Zones(),
  newId: () => 'a${++_id}',
);

Schedule _daily() =>
    Schedule(Every(1, EveryUnit.day, LocalDate.parse('2026-12-05')));

Item _item({String? colour, String? icon, String? presetId, String? name}) =>
    Item(
      id: 'item-1',
      name: name ?? 'Thing',
      timezone: 'UTC',
      createdBy: 'u1',
      createdAt: DateTime.utc(2026, 12, 5),
      presetId: presetId,
      colour: colour,
      icon: icon,
    );

void main() {
  group('palette and icons (AP1)', () {
    test('AP1 seven colours and the icon keys, dot among them', () {
      expect(itemColours, [
        'rose',
        'blue',
        'amber',
        'violet',
        'green',
        'teal',
        'coral',
      ]);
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
      final n = createFromPreset(_ctx(), water).require;
      expect(n.item.colour, water.colour);
      expect(n.item.icon, water.icon);
    });

    test('AP2 a picked colour and icon win over the preset\'s', () {
      final n = createItem(
        _ctx(),
        name: 'Water',
        schedule: _daily(),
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
          _ctx(),
          name: 'Practise guitar',
          schedule: _daily(),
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

    test('AP2 with no preset the icon comes from the closest preset name', () {
      expect(iconForName('Water the plants'), 'plant');
      expect(iconForName('Drink water'), 'drop');
      expect(iconForName('Gym session'), 'gym');
      expect(iconForName('Read a chapter'), 'book');
    });

    test('AP2 nothing close: the icon is dot', () {
      expect(iconForName('Practise guitar'), 'dot');
      expect(iconForName(''), 'dot');
      expect(iconForName('a to of'), 'dot');
    });

    test('AP2 an item saved before colours gets a steady one', () {
      final a = Item.fromRow({
        ..._item().toRow(),
        'colour': null,
        'icon': null,
      });
      final b = Item.fromRow({
        ..._item().toRow(),
        'colour': null,
        'icon': null,
      });
      expect(a.colour, b.colour);
      expect(isKnownColour(a.colour), isTrue);
      expect(a.colour, colourForOldItem('item-1'));
    });

    test('AP2 an old preset item gets the preset\'s look', () {
      final gym = presets.firstWhere((p) => p.id == 'gym');
      final it = Item.fromRow({
        ..._item(presetId: 'gym').toRow(),
        'colour': null,
        'icon': null,
      });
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
