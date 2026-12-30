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

  /// The colour to draw for [key]; an unknown key draws as teal (AP3).
  static Color of(String key) => _values[drawnColour(key)]!;

  /// The 10% tint behind a not-done tile's icon, made opaque on a card.
  static Color tintOf(String key) => Color.alphaBlend(
    of(key).withValues(alpha: 0.10),
    const Color(0xFFFFFFFF),
  );

  /// A day partly done on a calendar: between [tintOf] and [of], light
  /// enough for ink on it.
  static Color partOf(String key) => Color.alphaBlend(
    of(key).withValues(alpha: 0.30),
    const Color(0xFFFFFFFF),
  );

  /// The keys in picker order.
  static List<String> get keys => itemColours;
}
