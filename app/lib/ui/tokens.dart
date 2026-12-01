import 'package:material_ui/material_ui.dart';

/// Tend's design tokens. Nothing outside this file (and theme.dart, which
/// builds ThemeData from it) may use raw colors, sizes, radii or durations.
///
/// Art direction: calm, warm, precise, unhurried. Paper and ink, a single
/// moss-green accent, a soft serif for the moments that matter, a clean text
/// face for everything else. Soft squircle corners everywhere.

// ───────────────────────────── Color ─────────────────────────────

@immutable
class TendColors extends ThemeExtension<TendColors> {
  const TendColors({
    required this.paper,
    required this.surface,
    required this.surfaceRaised,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.hairline,
    required this.accent,
    required this.onAccent,
    required this.accentTint,
    required this.toast,
    required this.onToast,
    required this.toastAction,
  });

  /// Screen background: warm paper.
  final Color paper;

  /// Inputs and chips that sit on paper.
  final Color surface;

  /// Sheets and menus that float above paper.
  final Color surfaceRaised;

  final Color ink;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color hairline;

  /// The one accent. Marks what can be tapped and what is selected.
  final Color accent;
  final Color onAccent;
  final Color accentTint;

  final Color toast;
  final Color onToast;
  final Color toastAction;

  static const light = TendColors(
    paper: Color(0xFFF7F3EB),
    surface: Color(0xFFEFE9DD),
    surfaceRaised: Color(0xFFFCFAF5),
    ink: Color(0xFF1F2622),
    inkSecondary: Color(0x991F2622), // 60%
    inkTertiary: Color(0x4D1F2622), // 30%
    hairline: Color(0x1F1F2622), // 12%
    accent: Color(0xFF2E6B57),
    onAccent: Color(0xFFF7F3EB),
    accentTint: Color(0x1F2E6B57), // 12%
    toast: Color(0xFF1F2622),
    onToast: Color(0xFFF7F3EB),
    toastAction: Color(0xFF9FD3BE),
  );

  static const dark = TendColors(
    paper: Color(0xFF111512),
    surface: Color(0xFF1B211D),
    surfaceRaised: Color(0xFF232A25),
    ink: Color(0xFFEDE8DC),
    inkSecondary: Color(0x99EDE8DC),
    inkTertiary: Color(0x4DEDE8DC),
    hairline: Color(0x1FEDE8DC),
    accent: Color(0xFF7CC2A6),
    onAccent: Color(0xFF0E1A15),
    accentTint: Color(0x247CC2A6),
    toast: Color(0xFFEDE8DC),
    onToast: Color(0xFF111512),
    toastAction: Color(0xFF2E6B57),
  );

  @override
  TendColors copyWith() => this;

  @override
  TendColors lerp(TendColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

extension TendTheme on BuildContext {
  TendColors get colors => Theme.of(this).extension<TendColors>()!;
  TendType get type => TendType.of(this);
}

// ─────────────────────────── Typography ──────────────────────────

const _display = 'Fraunces';
const _text = 'Figtree';

/// The type scale. Display face for large titles and numbers, text face for
/// everything else. Sizes scale with the user's font setting automatically.
class TendType {
  const TendType._(this._ink, this._secondary);

  factory TendType.of(BuildContext context) {
    final c = context.colors;
    return TendType._(c.ink, c.inkSecondary);
  }

  final Color _ink;
  final Color _secondary;

  TextStyle get largeTitle => TextStyle(
    fontFamily: _display,
    fontSize: 34,
    height: 41 / 34,
    letterSpacing: -0.5,
    fontVariations: const [
      FontVariation('wght', 600),
      FontVariation('opsz', 72),
    ],
    color: _ink,
  );

  TextStyle get title1 => TextStyle(
    fontFamily: _display,
    fontSize: 28,
    height: 34 / 28,
    letterSpacing: -0.3,
    fontVariations: const [
      FontVariation('wght', 600),
      FontVariation('opsz', 48),
    ],
    color: _ink,
  );

  TextStyle get title2 => TextStyle(
    fontFamily: _display,
    fontSize: 22,
    height: 28 / 22,
    letterSpacing: -0.2,
    fontVariations: const [
      FontVariation('wght', 600),
      FontVariation('opsz', 28),
    ],
    color: _ink,
  );

  TextStyle get title3 => TextStyle(
    fontFamily: _text,
    fontSize: 20,
    height: 25 / 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: _ink,
  );

  TextStyle get headline => TextStyle(
    fontFamily: _text,
    fontSize: 17,
    height: 22 / 17,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: _ink,
  );

  TextStyle get body => TextStyle(
    fontFamily: _text,
    fontSize: 17,
    height: 22 / 17,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.2,
    color: _ink,
  );

  TextStyle get callout => TextStyle(
    fontFamily: _text,
    fontSize: 16,
    height: 21 / 16,
    fontWeight: FontWeight.w400,
    color: _ink,
  );

  TextStyle get subhead => TextStyle(
    fontFamily: _text,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w400,
    color: _secondary,
  );

  TextStyle get footnote => TextStyle(
    fontFamily: _text,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w400,
    color: _secondary,
  );

  /// Small labels. Used for section labels, with a little tracking.
  TextStyle get caption => TextStyle(
    fontFamily: _text,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    color: _secondary,
  );

  /// Big numbers: tabular so they don't jitter when they change.
  TextStyle get numeral => TextStyle(
    fontFamily: _display,
    fontSize: 28,
    height: 34 / 28,
    fontVariations: const [
      FontVariation('wght', 600),
      FontVariation('opsz', 48),
    ],
    fontFeatures: const [FontFeature.tabularFigures()],
    color: _ink,
  );
}

// ───────────────────────── Spacing & shape ───────────────────────

/// 4-pt grid.
abstract final class Space {
  static const double x2 = 2;
  static const double x4 = 4;
  static const double x8 = 8;
  static const double x12 = 12;
  static const double x16 = 16;
  static const double x20 = 20;
  static const double x24 = 24;
  static const double x32 = 32;
  static const double x40 = 40;
  static const double x48 = 48;
  static const double x64 = 64;
  static const double x80 = 80;

  /// Horizontal screen margin.
  static const double margin = 20;

  /// Smallest tappable size.
  static const double hit = 44;
}

/// Soft squircle corners, one shape language.
abstract final class Corner {
  static const double xs = 6;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 28;

  static RoundedSuperellipseBorder shape(
    double radius, {
    BorderSide side = BorderSide.none,
  }) => RoundedSuperellipseBorder(
    borderRadius: BorderRadius.circular(radius),
    side: side,
  );

  static BorderRadius radius(double r) => BorderRadius.circular(r);
}

// ───────────────────────────── Motion ────────────────────────────

/// The five springs. Everything that moves uses one of these.
abstract final class TendSpring {
  static const press = SpringDescription(mass: 1, stiffness: 987, damping: 63);
  static const snappy = SpringDescription(mass: 1, stiffness: 439, damping: 38);
  static const smooth = SpringDescription(mass: 1, stiffness: 247, damping: 27);
  static const gentle = SpringDescription(mass: 1, stiffness: 131, damping: 19);
  static const bouncy = SpringDescription(mass: 1, stiffness: 158, damping: 16);
}

/// Timed motion is only for opacity and color.
abstract final class Fade {
  static const fast = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 200);
  static const exit = Duration(milliseconds: 150);
  static const state = Duration(milliseconds: 180);
  static const draw = Duration(milliseconds: 300);
  static const curve = Cubic(0.2, 0, 0, 1);
  static const curveExit = Cubic(0.4, 0, 1, 1);
}

/// True when the OS asks for less motion.
bool reduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);
