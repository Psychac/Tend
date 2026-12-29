import 'dart:ui' show Color;

import 'package:tend_domain/tend_domain.dart' show drawnColour, itemColours;

/// The colours that are also needed outside the screens: the notification
/// and the home-screen widget (QS42). No UI code here, so the background
/// isolates that draw those never load the screens. `ui/kit/tokens.dart`
/// exports it with the other tokens.

/// The accent, for places outside a theme (the notification colour).
const brandAccent = Color(0xFFD4462A);

/// The seven item colours (domain AP1, UX spec 8). Equally deep, so white
/// text passes 4.5:1 on each.
abstract final class ItemPalette {
  static const _values = {
    'rose': Color(0xFFC2366B),
    'blue': Color(0xFF2463D1),
    'amber': Color(0xFFA35700),
    'violet': Color(0xFF6B48D1),
    'green': Color(0xFF18805A),
    'teal': Color(0xFF0F7385),
    'coral': Color(0xFFC9452B),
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
