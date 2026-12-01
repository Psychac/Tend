import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Builds ThemeData from the tokens. Material supplies behavior (scrolling,
/// text input, accessibility); this file supplies the look.
ThemeData tendTheme(Brightness brightness, {bool reduceMotion = false}) {
  final c = brightness == Brightness.light ? TendColors.light : TendColors.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.ink,
    onError: c.paper,
    surface: c.paper,
    onSurface: c.ink,
    surfaceContainerHighest: c.surface,
    outlineVariant: c.hairline,
    outline: c.inkTertiary,
  );
  final t = _TypeBridge(c);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.paper,
    canvasColor: c.paper,
    fontFamily: 'Figtree',
    extensions: [c],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: t.textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: c.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: brightness == Brightness.light
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      titleTextStyle: t.textTheme.titleMedium,
      iconTheme: IconThemeData(color: c.ink),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.toast,
      contentTextStyle: t.textTheme.bodyMedium?.copyWith(color: c.onToast),
      actionTextColor: c.toastAction,
      shape: Corner.shape(Corner.md),
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(
        Space.x16,
        0,
        Space.x16,
        Space.x16,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: const Color(0x66000000),
      showDragHandle: true,
      dragHandleColor: c.inkTertiary,
      shape: RoundedSuperellipseBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Corner.xl),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: Corner.shape(Corner.md, side: BorderSide(color: c.hairline)),
      textStyle: t.textTheme.bodyLarge,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: Corner.shape(Corner.xl),
      titleTextStyle: t.textTheme.titleLarge,
      contentTextStyle: t.textTheme.bodyLarge,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: t.textTheme.bodyLarge?.copyWith(color: c.inkTertiary),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Space.x16,
        vertical: Space.x16,
      ),
      border: OutlineInputBorder(
        borderRadius: Corner.radius(Corner.sm),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: Corner.radius(Corner.sm),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: Corner.radius(Corner.sm),
        borderSide: BorderSide(color: c.accent, width: 1.5),
      ),
      labelStyle: t.textTheme.bodyMedium,
      floatingLabelBehavior: FloatingLabelBehavior.always,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accentTint,
      selectionHandleColor: c.accent,
    ),
    dividerTheme: DividerThemeData(
      color: c.hairline,
      thickness: 0.5,
      space: 0.5,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(c.paper),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : c.inkTertiary,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: c.surfaceRaised,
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
class _TypeBridge {
  _TypeBridge(this.c) : _t = _build(c);
  final TendColors c;
  final TextTheme _t;
  TextTheme get textTheme => _t;

  static TextTheme _build(TendColors c) {
    TextStyle s(
      double size,
      double h,
      FontWeight w,
      Color color, {
      double ls = 0,
      String? family,
    }) => TextStyle(
      fontFamily: family ?? 'Figtree',
      fontSize: size,
      height: h / size,
      fontWeight: w,
      letterSpacing: ls,
      color: color,
    );
    return TextTheme(
      headlineMedium: s(
        28,
        34,
        FontWeight.w600,
        c.ink,
        ls: -0.3,
        family: 'Fraunces',
      ),
      headlineSmall: s(
        22,
        28,
        FontWeight.w600,
        c.ink,
        ls: -0.2,
        family: 'Fraunces',
      ),
      titleLarge: s(20, 25, FontWeight.w600, c.ink, ls: -0.2),
      titleMedium: s(17, 22, FontWeight.w600, c.ink, ls: -0.2),
      bodyLarge: s(17, 22, FontWeight.w400, c.ink, ls: -0.2),
      bodyMedium: s(15, 20, FontWeight.w400, c.inkSecondary),
      bodySmall: s(13, 18, FontWeight.w400, c.inkSecondary),
      labelLarge: s(15, 20, FontWeight.w600, c.ink),
      labelMedium: s(12, 16, FontWeight.w600, c.inkSecondary, ls: 0.6),
    );
  }
}

/// Horizontal margin and bottom room (for the tab bar and add button).
const pagePadding = EdgeInsets.fromLTRB(
  Space.margin,
  Space.x8,
  Space.margin,
  120,
);
