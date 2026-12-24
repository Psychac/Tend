import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:tend_domain/tend_domain.dart'
    show drawnColour, drawnIcon, itemColours, itemIcons;

/// Tend's design tokens (tech spec TX67). They mirror UX spec section 8 and
/// the design files in docs/design/screens. Nothing outside this file (and
/// theme.dart, which builds ThemeData from it) uses raw colours, sizes,
/// radii or durations.
///
/// The look: warm paper, white cards, near-black ink, one red-orange accent,
/// and a colour and an icon per item. Flat, no glows. Manrope throughout.

// ───────────────────────────── Colour ─────────────────────────────

/// The accent, for places outside a theme (the notification colour).
const brandAccent = Color(0xFFD4462A);

@immutable
class TendColors extends ThemeExtension<TendColors> {
  const TendColors({
    required this.paper,
    required this.card,
    required this.ink,
    required this.inkSecondary,
    required this.hairline,
    required this.field,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.accentTint,
    required this.accentTintOpen,
    required this.waitingTint,
    required this.undo,
    required this.on,
    required this.scrim,
    required this.shadow,
    required this.rowLine,
    required this.control,
    required this.track,
    required this.dashed,
    required this.muted,
    required this.warning,
    required this.warningTint,
    required this.danger,
  });

  /// Screen background and tab bar.
  final Color paper;

  /// Tiles, cards and sheets.
  final Color card;

  /// Text, main buttons, the Undo message.
  final Color ink;

  /// Secondary text, inactive tabs, icons in lists.
  final Color inkSecondary;

  /// Dividers, the empty ring and bars.
  final Color hairline;

  /// Chips, steppers and fields that sit on a card.
  final Color field;

  /// The add button, the day ring, today in charts, key actions.
  final Color accent;
  final Color onAccent;

  /// Highlighted words and links on light backgrounds.
  final Color accentText;

  /// Behind highlighted words.
  final Color accentTint;

  /// Behind a highlighted word whose picker is open.
  final Color accentTintOpen;

  /// The waiting status card.
  final Color waitingTint;

  /// "Undo" on the dark message.
  final Color undo;

  /// Switches that are on.
  final Color on;

  /// Behind a bottom sheet.
  final Color scrim;

  /// The add button's soft shadow (the only shadow, with floating menus).
  final Color shadow;

  /// Dividers between rows inside a card or sheet.
  final Color rowLine;

  /// The sheet handle and the empty tick ring on a tile.
  final Color control;

  /// A progress track on a tile; the border of an unpicked option.
  final Color track;

  /// Dashed outlines ("Custom…", choose a file) and an empty radio dot.
  final Color dashed;

  /// Paused and unavailable marks.
  final Color muted;

  /// A gentle warning ("Check the number?").
  final Color warning;

  /// Behind a warning mark (an import that needs a look).
  final Color warningTint;

  /// Archive and other actions that take something away.
  final Color danger;

  // Older names the current screens still use. The screens move to the
  // names above as they are rebuilt (delivery doc, rebuild step 4).
  Color get surface => field;
  Color get surfaceRaised => card;
  Color get inkTertiary => inkSecondary;
  Color get toast => ink;
  Color get onToast => card;
  Color get toastAction => undo;

  static const light = TendColors(
    paper: Color(0xFFF4F3EF),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF17181C),
    inkSecondary: Color(0xFF5F6068),
    hairline: Color(0xFFE6E4DE),
    field: Color(0xFFF4F3EF),
    accent: brandAccent,
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFFB83C22),
    accentTint: Color(0xFFFFF1EC),
    accentTintOpen: Color(0xFFFFE3D9),
    waitingTint: Color(0xFFFFF1E2),
    undo: Color(0xFFFFB59F),
    on: Color(0xFF18805A),
    scrim: Color(0x6617181C), // ink at 40%
    shadow: Color(0x2917181C), // ink at 16%
    rowLine: Color(0xFFF1F0EC),
    control: Color(0xFFD9D7D0),
    track: Color(0xFFEDEBE5),
    dashed: Color(0xFFC9C6BD),
    muted: Color(0xFFB8B6AE),
    warning: Color(0xFF9A4A00),
    warningTint: Color(0xFFFFE9D6),
    danger: Color(0xFFB3261E),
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

// ─────────────────────── Item colours and icons ───────────────────────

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

  /// The keys in picker order.
  static List<String> get keys => itemColours;
}

/// The item icons (domain AP1, UX spec 8): 24 px grid, 2 px line, round caps.
/// The paths come from the design files; `heart`, `star` and `dot` are drawn
/// here in the same style.
abstract final class ItemIcons {
  static const paths = {
    'pill': 'M10.5 3.5a5 5 0 0 1 7 7l-7 7a5 5 0 0 1-7-7z M7 7l10 10',
    'drop': 'M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11z',
    'walk':
        'M13 3.5a1.8 1.8 0 1 0 .01 0 M9 21l3-7 3 3v4 M12 14l-1.2-5L15 11l2 3 '
        'M10.8 9L7 11',
    'gym': 'M6 7v10 M18 7v10 M3 10v4 M21 10v4 M6 12h12',
    'book': 'M4 5a2 2 0 0 1 2-2h13v16H6a2 2 0 0 0-2 2z M19 19v2H6',
    'plant':
        'M12 21v-8 M12 13c0-4 3-7 7-7 0 4-3 7-7 7z '
        'M12 15c0-3-2-5-6-5 0 3 2 5 6 5z',
    'phone':
        'M5 4h4l2 5-3 2a11 11 0 0 0 5 5l2-3 5 2v4a2 2 0 0 1-2 2'
        'A16 16 0 0 1 3 6a2 2 0 0 1 2-2',
    'bed':
        'M3 18V8 M3 13h18v5 M21 18v-3a3 3 0 0 0-3-3h-7v1 '
        'M7 11a1.5 1.5 0 1 0 .01 0',
    'bin': 'M5 7h14 M9 7V4h6v3 M6 7l1 13h10l1-13',
    'home': 'M3 11l9-7 9 7 M5 10v10h14V10 M10 20v-5h4v5',
    'filter': 'M4 6h16v12H4z M4 10h16 M4 14h16',
    'car': 'M5 16h14v-4l-2-5H7l-2 5z M7 19v-3 M17 19v-3 M5 12h14',
    'gift':
        'M4 10h16v10H4z M3 7h18v3H3z M12 7v13 M12 7c-2-4-6-3-5 0 '
        'M12 7c2-4 6-3 5 0',
    'heart':
        'M12 20s-7-4.5-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.5-7 10-7 10z',
    'star':
        'M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.9l-5.2 2.7 1-5.8'
        '-4.3-4.1 5.9-.9z',
    'run':
        'M13 3.5a1.8 1.8 0 1 0 .01 0 M9 21l3-7 3 3v4 M12 14l-1.2-5L15 11l2 3',
    'dot': 'M8 12a4 4 0 1 0 8 0a4 4 0 1 0-8 0',
  };

  static final _parsed = <String, Path>{};

  /// The path for [key] on the 24 px grid; an unknown key draws as `dot`
  /// (AP3).
  static Path of(String key) {
    final k = drawnIcon(key);
    return _parsed[k] ??= parseSvgPathData(paths[k]!);
  }

  /// The keys in picker order.
  static List<String> get keys => itemIcons;
}

/// The app's own line icons (tabs, add, tick, rows), same style as the item
/// icons. Paths from the design files.
enum UiIcon {
  today('M4 12a8 8 0 1 0 16 0a8 8 0 1 0-16 0 M8.5 12.5l2.5 2.5 4.5-5'),
  everything('M5 7h14 M5 12h14 M5 17h9'),
  you('M8 9a4 4 0 1 0 8 0a4 4 0 1 0-8 0 M5 20c1.5-3.5 4-5 7-5s5.5 1.5 7 5'),
  people(
    'M5.5 9a3.5 3.5 0 1 0 7 0a3.5 3.5 0 1 0-7 0 M3 19c1-3 3.5-4.5 6-4.5'
    's5 1.5 6 4.5 M15.5 5.5a3.5 3.5 0 0 1 0 7 M17.5 14.8c1.7.6 3 2 3.5 4.2',
  ),
  add('M12 5v14 M5 12h14'),
  tick('M5 12.5l4.5 4.5L19 7.5'),
  skip('M5 12h11 M12 7l5 5-5 5 M20 5v14'),
  calendar('M4 6h16v14H4z M4 10h16 M8 3v4 M16 3v4'),
  pause('M9 5v14 M15 5v14'),
  edit('M4 20h4L19 9l-4-4L4 16z'),
  open('M9 5l7 7-7 7'),
  back('M15 5l-7 7 7 7'),
  search('M4.5 11a6.5 6.5 0 1 0 13 0a6.5 6.5 0 1 0-13 0 M16 16l4 4'),
  down('M6 9l6 6 6-6'),
  chevron('M9 6l6 6-6 6'),
  close('M6 6l12 12 M18 6L6 18'),
  // A thumb up, from TogetherItem.dc.html.
  cheer(
    'M7 11l3-7c1.5 0 2.5 1 2.5 2.5V9h4.5a2 2 0 0 1 2 2.3l-1 6A2 2 0 0 1 16 19H7z'
    ' M3 11h4v8H3z',
  );

  const UiIcon(this.data);
  final String data;

  static final _parsed = <UiIcon, Path>{};
  Path get path => _parsed[this] ??= parseSvgPathData(data);
}

/// Draws an item icon (or any 24-grid line path) at [size] in [color].
class LineIcon extends StatelessWidget {
  const LineIcon(
    String this.iconKey, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 2,
    this.semanticLabel,
  }) : ui = null;

  /// One of the app's own icons.
  const LineIcon.ui(
    UiIcon this.ui, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 2,
    this.semanticLabel,
  }) : iconKey = null;

  final String? iconKey;
  final UiIcon? ui;
  final double size;
  final Color? color;
  final double strokeWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final icon = CustomPaint(
      size: Size.square(size),
      painter: _LinePainter(
        ui?.path ?? ItemIcons.of(iconKey!),
        color ?? IconTheme.of(context).color ?? context.colors.ink,
        strokeWidth,
      ),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: icon)
        : Semantics(label: semanticLabel, image: true, child: icon);
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.path, this.color, this.strokeWidth);
  final Path path;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.scale(scale);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.path != path || old.color != color || old.strokeWidth != strokeWidth;
}

// ─────────────────────────── Typography ──────────────────────────

/// The one face (UX spec 8).
const fontFamily = 'Manrope';

/// The type scale: Manrope at 600, 700 and 800 only. Sizes scale with the
/// person's font setting automatically.
class TendType {
  const TendType._(this._ink, this._secondary);

  factory TendType.of(BuildContext context) {
    final c = context.colors;
    return TendType._(c.ink, c.inkSecondary);
  }

  final Color _ink;
  final Color _secondary;

  static TextStyle _s(
    double size,
    FontWeight weight,
    Color color, {
    double height = 1.25,
    double tracking = 0,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontSize: size,
    height: height,
    fontWeight: weight,
    fontVariations: [FontVariation('wght', weight.value.toDouble())],
    letterSpacing: size * tracking,
    color: color,
  );

  /// Screen titles: 30, 800.
  TextStyle get largeTitle =>
      _s(30, FontWeight.w800, _ink, height: 1.15, tracking: -0.02);

  /// Sheet and step titles, large: 26, 800.
  TextStyle get title1 =>
      _s(26, FontWeight.w800, _ink, height: 1.2, tracking: -0.02);

  /// Sheet and step titles: 22, 800.
  TextStyle get title2 =>
      _s(22, FontWeight.w800, _ink, height: 1.2, tracking: -0.02);

  /// The sentence that builds an item ("Walk every day"): 24, 700.
  TextStyle get sentence =>
      _s(24, FontWeight.w700, _ink, height: 1.5, tracking: -0.01);

  /// A name typed into a big field, and day numbers in a picker: 18, 800.
  TextStyle get entry => _s(18, FontWeight.w800, _ink, tracking: -0.01);

  /// Main buttons and emphasised lines: 17, 800.
  TextStyle get title3 => _s(17, FontWeight.w800, _ink, tracking: -0.01);

  /// Main button label: 17, 800.
  TextStyle get button => title3;

  /// Item names and group headers: 15, 800.
  TextStyle get headline => _s(15, FontWeight.w800, _ink);

  /// Body: 15, 600.
  TextStyle get body => _s(15, FontWeight.w600, _ink, height: 1.45);

  /// Body, a step stronger (list rows, labels): 15, 700.
  TextStyle get callout => _s(15, FontWeight.w700, _ink);

  /// Chips and small buttons: 14, 700.
  TextStyle get chip => _s(14, FontWeight.w700, _ink);

  /// The line under a title, and secondary lines on cards: 14, 600.
  TextStyle get intro => _s(14, FontWeight.w600, _secondary, height: 1.45);

  /// Secondary lines: 13, 600.
  TextStyle get subhead => _s(13, FontWeight.w600, _secondary, height: 1.45);

  /// Secondary lines: 13, 600.
  TextStyle get footnote => subhead;

  /// Small labels: 12, 700.
  TextStyle get label => _s(12, FontWeight.w700, _secondary);

  /// Section labels and tab labels: 11, 700, a little tracking.
  TextStyle get caption => _s(11, FontWeight.w700, _secondary, tracking: 0.04);

  /// Big numbers (counts, streaks): 32, 800, tabular so they don't jitter.
  TextStyle get numeral => _s(
    32,
    FontWeight.w800,
    _ink,
    height: 1,
    tracking: -0.02,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// The number in a count stepper: 44.
  TextStyle get numeralLarge => numeral.copyWith(fontSize: 44);

  /// Numbers in a row of stats: 26.
  TextStyle get numeralSmall => numeral.copyWith(fontSize: 26);
}

/// Sets a weight on Manrope's variable axis as well as the plain weight, so
/// the change shows. Use this instead of `copyWith(fontWeight: ...)`.
extension TendWeight on TextStyle {
  TextStyle weight(FontWeight w) => copyWith(
    fontWeight: w,
    fontVariations: [FontVariation('wght', w.value.toDouble())],
  );
}

// ───────────────────────── Spacing & shape ───────────────────────

/// Spacing steps (UX spec 8): 4, 8, 12, 16, 20, 24. The larger and the 2 px
/// steps are older; the screens drop them as they are rebuilt.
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

  /// Screen side padding.
  static const double margin = 20;

  /// Between groups.
  static const double group = 24;

  /// Inside a group.
  static const double inGroup = 12;

  /// Room at the end of a tab page, so the last row clears the tab bar
  /// and the add button.
  static const double pageEnd = 120;

  /// Smallest tappable size.
  static const double hit = 44;
}

/// Fixed sizes from the design files.
abstract final class Dim {
  /// A Today tile.
  static const double tile = 124;

  /// The floating add button.
  static const double addButton = 56;

  /// The square behind an item icon on a tile.
  static const double iconSquare = 36;

  /// The square behind an item icon at the top of a sheet.
  static const double iconSquareLarge = 44;

  /// Chips: 40 tall, inside a 44 tap target.
  static const double chip = 40;

  /// Main buttons and the Undo message.
  static const double button = 56;
  static const double undo = 52;

  /// Stepper buttons.
  static const double stepper = 52;

  /// The value between two step buttons.
  static const double stepValue = 64;

  /// A folded group's row.
  static const double folded = 52;

  /// The tab bar, without the bottom safe area.
  static const double tabBar = 64;

  /// The day ring on Today.
  static const double ring = 72;
}

/// Corner radii (UX spec 8).
abstract final class Corner {
  /// Icon squares and small buttons.
  static const double sm = 12;

  /// Inputs and main buttons.
  static const double md = 16;

  /// Cards and tiles.
  static const double lg = 20;

  /// The top of bottom sheets.
  static const double xl = 28;

  /// Chips: fully round.
  static const double pill = 999;

  /// Older name; the screens drop it as they are rebuilt.
  static const double xs = 8;

  /// Thin bars and day marks.
  static const double tick = 3;

  static RoundedRectangleBorder shape(
    double radius, {
    BorderSide side = BorderSide.none,
  }) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: side,
  );

  static BorderRadius radius(double r) => BorderRadius.circular(r);
}

/// The add button's soft shadow. Floating menus use the same.
List<BoxShadow> floatShadow(TendColors c) => [
  BoxShadow(color: c.shadow, blurRadius: 12, offset: const Offset(0, 4)),
];

// ───────────────────────────── Motion ────────────────────────────

/// The springs. Everything that moves uses one of these.
abstract final class TendSpring {
  static const press = SpringDescription(mass: 1, stiffness: 987, damping: 63);
  static const snappy = SpringDescription(mass: 1, stiffness: 439, damping: 38);
  static const smooth = SpringDescription(mass: 1, stiffness: 247, damping: 27);
  static const gentle = SpringDescription(mass: 1, stiffness: 131, damping: 19);
  static const bouncy = SpringDescription(mass: 1, stiffness: 158, damping: 16);
}

/// Timed motion (UX spec 8: done fills in 250 ms; a tap scales to 96%).
abstract final class Fade {
  static const fast = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 200);
  static const exit = Duration(milliseconds: 150);
  static const state = Duration(milliseconds: 180);
  static const fill = Duration(milliseconds: 250);
  static const draw = Duration(milliseconds: 300);

  /// A group growing or shrinking as rows come and go.
  static const resize = Duration(milliseconds: 300);

  /// A digit rolling to its new value.
  static const roll = Duration(milliseconds: 320);

  /// The done tick's small pop.
  static const pop = Duration(milliseconds: 350);

  /// A progress bar moving to its new value.
  static const progress = Duration(milliseconds: 400);

  /// A list scrolling back to the top when its tab is tapped again.
  static const scrollTop = Duration(milliseconds: 450);

  /// The day ring filling to its new value.
  static const ring = Duration(milliseconds: 600);

  /// How long loading waits before showing the skeleton, so a quick load
  /// never flashes it.
  static const skeletonDelay = Duration(milliseconds: 300);

  /// One breath of the loading skeleton.
  static const pulse = Duration(milliseconds: 1200);

  static const curve = Cubic(0.2, 0, 0, 1);
  static const curveExit = Cubic(0.4, 0, 1, 1);

  /// The tick's slight overshoot when a tile is done.
  static const overshoot = Cubic(0.3, 1.3, 0.5, 1);

  /// How far a tile shrinks while pressed.
  static const pressScale = 0.96;
}

/// True when the OS asks for less motion.
bool reduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);
