import 'package:material_ui/material_ui.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:tend_domain/tend_domain.dart' show drawnIcon;

import '../../palette.dart';
import 'item_icon_paths.dart';

export '../../palette.dart';

/// Tend's design tokens (tech spec TX67). They mirror UX spec section 8 and
/// the design files in docs/design/screens. Nothing outside this file (and
/// theme.dart, which builds ThemeData from it) uses raw colours, sizes,
/// radii or durations.
///
/// The look ("dusk"): blush paper, white cards, plum ink, one plum accent,
/// and a colour and an icon per item. Flat, no glows. Manrope throughout.

// ───────────────────────────── Colour ─────────────────────────────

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
    required this.waiting,
    required this.success,
    required this.later,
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
    required this.onItem,
    required this.onInk,
    required this.thumb,
    required this.header,
    required this.onHeader,
    required this.headerDone,
    required this.onHeaderDone,
    required this.headerTrack,
    required this.circle,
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

  /// Something waiting on the person: overdue dots and "Since …" (QS53).
  final Color waiting;

  /// Went well: an import that worked, on-time counts (QS53).
  final Color success;

  /// Due later than this week (Everything's "Later" dot).
  final Color later;

  /// A gentle warning ("Check the number?").
  final Color warning;

  /// Behind a warning mark (an import that needs a look).
  final Color warningTint;

  /// Archive and other actions that take something away.
  final Color danger;

  /// Text and ticks on an item colour's fill: white in every look.
  final Color onItem;

  /// Text and ticks on [ink], and on the other text colours when they fill
  /// something. Not [card], which is a surface.
  final Color onInk;

  /// The knob of a switch that is off.
  final Color thumb;

  /// Today's header while the day is open.
  final Color header;
  final Color onHeader;

  /// Today's header once everything is done.
  final Color headerDone;
  final Color onHeaderDone;

  /// What is left of the header's bar.
  final Color headerTrack;

  /// An empty circle to tap when something is done.
  final Color circle;

  // Older names the current screens still use. The screens move to the
  // names above as they are rebuilt (delivery doc, rebuild step 4).
  Color get surface => field;
  Color get surfaceRaised => card;
  Color get inkTertiary => inkSecondary;
  Color get toast => ink;
  Color get onToast => onInk;
  Color get toastAction => undo;

  static const light = TendColors(
    paper: Color(0xFFF6F2F1),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF2B1A29),
    inkSecondary: Color(0xFF6B5868),
    hairline: Color(0xFFE7DEDF),
    field: Color(0xFFF6F2F1),
    accent: brandAccent,
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFF5A2A52),
    accentTint: Color(0xFFF2E0DC),
    accentTintOpen: Color(0xFFEBD0CB),
    waitingTint: Color(0xFFFFF1E2),
    waiting: Color(0xFFA35700),
    success: Color(0xFF18805A),
    later: Color(0xFF2463D1),
    undo: Color(0xFFF0C3DF),
    on: Color(0xFF5A2A52),
    scrim: Color(0x9E1C0E1A),
    shadow: Color(0x292B1A29),
    rowLine: Color(0xFFE7DEDF),
    control: Color(0xFFD3C6CF),
    track: Color(0xFFEDE4E5),
    dashed: Color(0xFFC7B8C3),
    muted: Color(0xFFB5A5B0),
    warning: Color(0xFF9A4A00),
    warningTint: Color(0xFFFFE9D6),
    danger: Color(0xFFB3261E),
    onItem: Color(0xFFFFFFFF),
    onInk: Color(0xFFFFFFFF),
    thumb: Color(0xFFFFFFFF),
    header: Color(0xFFF2E0DC),
    onHeader: Color(0xFF2B1A29),
    headerDone: Color(0xFF5A2A52),
    onHeaderDone: Color(0xFFFFFFFF),
    headerTrack: Color(0xFFD8C2C3),
    circle: Color(0xFF94818F),
  );

  /// Deep plum, not black, so cards can be lighter than the page.
  static const dark = TendColors(
    paper: Color(0xFF161015),
    card: ItemPalette.darkCard,
    ink: Color(0xFFF3EAF0),
    inkSecondary: Color(0xFFB9A6B4),
    hairline: Color(0xFF3D2F3B),
    field: Color(0xFF332631),
    accent: Color(0xFFD9A6CC),
    onAccent: Color(0xFF161015),
    accentText: Color(0xFFE3B3D7),
    accentTint: Color(0xFF45293F),
    accentTintOpen: Color(0xFF573650),
    waitingTint: Color(0xFF3A2C1C),
    waiting: Color(0xFFE9A45A),
    success: Color(0xFF5DBE93),
    later: Color(0xFF8DB0F5),
    undo: Color(0xFF5A2A52),
    on: Color(0xFFD9A6CC),
    scrim: Color(0x99000000),
    shadow: Color(0x66000000),
    rowLine: Color(0xFF3D2F3B),
    control: Color(0xFF5C4957),
    track: Color(0xFF453543),
    dashed: Color(0xFF6B5868),
    muted: Color(0xFF83707E),
    warning: Color(0xFFF0A868),
    warningTint: Color(0xFF3D2B18),
    danger: Color(0xFFFF8F85),
    onItem: Color(0xFFFFFFFF),
    onInk: Color(0xFF161015),
    thumb: Color(0xFFB9A6B4),
    header: Color(0xFF45293F),
    onHeader: Color(0xFFF6D9D0),
    headerDone: Color(0xFF6E3A65),
    onHeaderDone: Color(0xFFF3EAF0),
    headerTrack: Color(0xFF6B4C64),
    circle: Color(0xFF83707E),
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

  /// How the item colour [key] is drawn here.
  ItemLook itemLook(String key) =>
      ItemPalette.of(key, dark: Theme.of(this).brightness == Brightness.dark);
}

// ─────────────────────── Item colours and icons ───────────────────────

/// The item icons (domain AP1, UX spec 8): 24 px grid, 2 px line, round caps.
/// The paths are in item_icon_paths.dart.
abstract final class ItemIcons {
  static const paths = itemIconPaths;

  static final _parsed = <String, Path>{};

  /// The path for [key] on the 24 px grid; an unknown key draws as `dot`
  /// (AP3).
  static Path of(String key) {
    final k = drawnIcon(key);
    return _parsed[k] ??= parseSvgPathData(paths[k]!);
  }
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
  more(
    'M4 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0 M11 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0'
    ' M18 12a1 1 0 1 0 2 0a1 1 0 1 0-2 0',
  ),
  archive('M4 5h16v4H4z M6 9v10h12V9 M10 13h4'),
  share('M12 15V4 M8 8l4-4 4 4 M5 13v6h14v-6'),
  leave('M14 5H6v14h8 M11 12h9 M16 8l4 4-4 4'),
  note('M6 4h12v16H6z M9 9h6 M9 13h6'),
  undo('M9 14l-4-4 4-4 M5 10h8a5.5 5.5 0 0 1 0 11h-2'),
  close('M6 6l12 12 M18 6L6 18'),
  bars('M5 20v-7 M12 20V5 M19 20v-10'),
  bell(
    'M10 5a2 2 0 1 1 4 0a7 7 0 0 1 4 6v3a4 4 0 0 0 2 3H4a4 4 0 0 0 2-3v-3'
    'a7 7 0 0 1 4-6 M9 17v1a3 3 0 0 0 6 0v-1',
  ),
  moon('M12 3a6 6 0 0 0 9 8a9 9 0 1 1-9-8z'),
  clock('M12 4a8 8 0 1 0 0 16a8 8 0 1 0 0-16 M12 8v4l3 2'),
  save('M12 4v11 M7 11l5 5 5-5 M5 20h14'),
  bring('M12 16V5 M7 9l5-5 5 5 M5 20h14'),
  copy('M8 8h12v12H8z M16 8V4H4v12h4'),
  ticket('M4 7h16v3a2 2 0 0 0 0 4v3H4v-3a2 2 0 0 0 0-4z'),
  drag('M5 9h14 M5 15h14'),
  mail('M4 6h16v12H4z M4 7l8 6 8-6'),
  lock('M6 11h12v9H6z M8.5 11V8a3.5 3.5 0 0 1 7 0v3'),
  turns('M5 9h12 M14 5l4 4-4 4 M19 15H7 M10 11l-4 4 4 4'),
  // Two sliders: every setting of an item.
  sliders(
    'M4 8h9 M19 8h1 M4 16h1 M11 16h9 M13 8a3 3 0 1 0 6 0a3 3 0 1 0-6 0'
    ' M5 16a3 3 0 1 0 6 0a3 3 0 1 0-6 0',
  ),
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

  /// The name on a list row: 16, 700.
  TextStyle get rowName => _s(16, FontWeight.w700, _ink);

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

  /// Room at the end of a tab page.
  static const double pageEnd = 40;

  /// Smallest tappable size.
  static const double hit = 44;
}

/// Fixed sizes from the design files.
abstract final class Dim {
  /// A Today tile.
  static const double tile = 124;

  /// A list row: at least this tall, its icon square, and where its text
  /// and the line above it start.
  static const double row = 62;
  static const double rowIcon = 33;
  static const double rowText = Space.margin + rowIcon + 13;

  /// The circle that finishes something, and the whole area that takes the
  /// tap.
  static const double circle = 32;
  static const double circleHit = 72;

  /// A day on an item page's calendar.
  static const double calendarDay = 36;

  /// A round button: back, close, more.
  static const double round = 44;

  /// The bar those sit in.
  static const double pageBar = 60;

  /// The bar in Today's header.
  static const double headerBar = 8;

  /// The add button in the tab bar.
  static const double addButton = 54;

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

  /// The tab bar, without the bottom safe area.
  static const double tabBar = 70;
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

  /// Today's header turning deep when the day is done.
  static const header = Duration(milliseconds: 450);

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
