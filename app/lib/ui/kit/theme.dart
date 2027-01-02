import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Builds ThemeData from the tokens. Material supplies behaviour (scrolling,
/// text input, accessibility); this file supplies the look (UX spec 8).
///
/// Two looks, light and [dark], from the same code (UX spec section 8).
ThemeData tendTheme({bool reduceMotion = false, bool dark = false}) {
  final c = dark ? TendColors.dark : TendColors.light;
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: c.ink, // main buttons are ink (UX 8)
    onPrimary: c.onInk,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.accentText,
    onError: c.onInk,
    surface: c.paper,
    onSurface: c.ink,
    onSurfaceVariant: c.inkSecondary,
    surfaceContainerLowest: c.card,
    surfaceContainerLow: c.card,
    surfaceContainer: c.card,
    surfaceContainerHigh: c.card,
    surfaceContainerHighest: c.field,
    outline: c.inkSecondary,
    outlineVariant: c.hairline,
  );
  final t = _typeBridge(c);
  final input = OutlineInputBorder(
    borderRadius: Corner.radius(Corner.md),
    borderSide: BorderSide.none,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.paper,
    canvasColor: c.paper,
    fontFamily: fontFamily,
    extensions: [c],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: t,
    iconTheme: IconThemeData(color: c.ink, size: 24),
    appBarTheme: AppBarTheme(
      backgroundColor: c.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: systemBars(dark: dark),
      titleTextStyle: t.titleMedium,
      iconTheme: IconThemeData(color: c.ink),
    ),
    // The Undo message: ink, white text, the undo colour for the action.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.ink,
      contentTextStyle: t.titleSmall?.copyWith(
        color: c.onInk,
        fontWeight: FontWeight.w700,
        fontVariations: const [FontVariation('wght', 700)],
      ),
      actionTextColor: c.undo,
      shape: Corner.shape(Corner.md),
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(
        Space.x16,
        0,
        Space.x16,
        Space.x16,
      ),
    ),
    // Paper, like a page, so that what can be tapped on it is white.
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.paper,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: c.scrim,
      elevation: 0,
      showDragHandle: true,
      dragHandleColor: c.hairline,
      dragHandleSize: const Size(40, 5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Corner.xl)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.card,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shadowColor: c.shadow,
      shape: Corner.shape(Corner.md),
      textStyle: t.bodyLarge,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      shape: Corner.shape(Corner.xl),
      titleTextStyle: t.titleLarge,
      contentTextStyle: t.bodyLarge,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.card,
      hintStyle: t.bodyLarge?.copyWith(color: c.inkSecondary),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Space.x16,
        vertical: Space.x16,
      ),
      border: input,
      enabledBorder: input,
      focusedBorder: input.copyWith(
        borderSide: BorderSide(color: c.ink, width: 1.5),
      ),
      labelStyle: t.bodyMedium,
      floatingLabelBehavior: FloatingLabelBehavior.always,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accentTint,
      selectionHandleColor: c.accent,
    ),
    dividerTheme: DividerThemeData(color: c.hairline, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onInk : c.thumb,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.on : c.hairline,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.ink,
        foregroundColor: c.onInk,
        disabledBackgroundColor: c.hairline,
        disabledForegroundColor: c.inkSecondary,
        minimumSize: const Size.fromHeight(56),
        shape: Corner.shape(Corner.md),
        textStyle: t.titleMedium,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accentText,
        minimumSize: const Size(Space.hit, Space.hit),
        shape: Corner.shape(Corner.sm),
        textStyle: t.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.field,
      selectedColor: c.ink,
      labelStyle: t.labelLarge,
      secondaryLabelStyle: t.labelLarge?.copyWith(color: c.onInk),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: c.card,
      shape: Corner.shape(Corner.xl),
    ),
    // Reduce Motion: screens crossfade instead of sliding.
    pageTransitionsTheme: reduceMotion
        ? const PageTransitionsTheme(
            builders: {
              TargetPlatform.android: _FadePageTransitions(),
              TargetPlatform.iOS: _FadePageTransitions(),
              TargetPlatform.windows: _FadePageTransitions(),
              TargetPlatform.macOS: _FadePageTransitions(),
              TargetPlatform.linux: _FadePageTransitions(),
            },
          )
        : null,
  );
}

/// The phone's own bars over the paper: dark icons on light, light on dark.
SystemUiOverlayStyle systemBars({required bool dark}) {
  final icons = dark ? Brightness.light : Brightness.dark;
  final paper = (dark ? TendColors.dark : TendColors.light).paper;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: paper,
    systemNavigationBarIconBrightness: icons,
  );
}

class _FadePageTransitions extends PageTransitionsBuilder {
  const _FadePageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Fade.curve),
    child: child,
  );
}

/// Maps the token scale onto Material's TextTheme so stock widgets (text
/// fields, menus, pickers) pick up the same type.
TextTheme _typeBridge(TendColors c) {
  TextStyle s(
    double size,
    FontWeight w,
    Color color, {
    double height = 1.25,
    double tracking = 0,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontSize: size,
    height: height,
    fontWeight: w,
    fontVariations: [FontVariation('wght', w.value.toDouble())],
    letterSpacing: size * tracking,
    color: color,
  );
  return TextTheme(
    headlineLarge: s(30, FontWeight.w800, c.ink, height: 1.15, tracking: -.02),
    headlineMedium: s(26, FontWeight.w800, c.ink, height: 1.2, tracking: -.02),
    headlineSmall: s(22, FontWeight.w800, c.ink, height: 1.2, tracking: -.02),
    titleLarge: s(22, FontWeight.w800, c.ink, height: 1.2, tracking: -.02),
    titleMedium: s(17, FontWeight.w800, c.ink, tracking: -.01),
    titleSmall: s(15, FontWeight.w800, c.ink),
    bodyLarge: s(15, FontWeight.w600, c.ink, height: 1.45),
    bodyMedium: s(15, FontWeight.w600, c.ink, height: 1.45),
    bodySmall: s(13, FontWeight.w600, c.inkSecondary, height: 1.45),
    labelLarge: s(14, FontWeight.w700, c.ink),
    labelMedium: s(12, FontWeight.w700, c.inkSecondary),
    labelSmall: s(11, FontWeight.w700, c.inkSecondary, tracking: .04),
  );
}

/// Side padding and bottom room (for the tab bar and the add button).
const pagePadding = EdgeInsets.fromLTRB(
  Space.margin,
  Space.x8,
  Space.margin,
  Space.pageEnd,
);
