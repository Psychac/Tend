import 'dart:ui' show Color;

import 'package:tend_domain/tend_domain.dart' show drawnColour, itemColours;

/// The colours that are also needed outside the screens: the notification
/// and the home-screen widget (QS42). No UI code here, so the background
/// isolates that draw those never load the screens. `ui/kit/tokens.dart`
/// exports it with the other tokens.

/// The accent, for places outside a theme (the notification colour).
const brandAccent = Color(0xFFD4462A);

/// The ten item colours (domain AP1, UX spec 8). All deep enough that white
/// text passes 4.5:1. The first seven keys are older than the colours.
abstract final class ItemPalette {
  static const _values = {
    'rose': Color(0xFF97206F), // Tyrian
    'blue': Color(0xFF2A3E9E), // Lapis
    'amber': Color(0xFF94481A), // Cognac
    'violet': Color(0xFF7E55B0), // Heliotrope
    'green': Color(0xFF0B663C), // Malachite
    'teal': Color(0xFF17786F), // Verdigris
    'coral': Color(0xFF912435), // Oxblood
    'prussian': Color(0xFF175B83), // Prussian
    'absinthe': Color(0xFF69700F), // Absinthe
    'rosewood': Color(0xFFA8566A), // Rosewood
  };

  /// How [key] is drawn; an unknown key draws as teal (AP3).
  static ItemLook of(String key) => _light[drawnColour(key)]!;

  static final _light = {
    for (final MapEntry(:key, value: c) in _values.entries)
      key: ItemLook(
        fill: c,
        line: c,
        tint: _over(c, 0.10, const Color(0xFFFFFFFF)),
        part: _over(c, 0.30, const Color(0xFFFFFFFF)),
      ),
  };

  static Color _over(Color c, double alpha, Color below) =>
      Color.alphaBlend(c.withValues(alpha: alpha), below);

  /// The keys in picker order.
  static List<String> get keys => itemColours;
}

/// An item colour's shades, by what they are for.
class ItemLook {
  const ItemLook({
    required this.fill,
    required this.line,
    required this.tint,
    required this.part,
  });

  /// A done tile or day, a bar, a face: white text and ticks go on it.
  final Color fill;

  /// An icon, a ring or text in the colour, on a card or on [tint].
  final Color line;

  /// Behind the icon of a tile that is not done; opaque.
  final Color tint;

  /// A day partly done on a calendar: ink goes on it.
  final Color part;
}
