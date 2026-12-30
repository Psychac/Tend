import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/ui/kit/theme.dart';
import 'package:tend/ui/kit/tokens.dart';
import 'package:tend_domain/tend_domain.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('TX67 the look in one place', () {
    test('every palette key has a colour, and white text passes 4.5:1', () {
      for (final k in itemColours) {
        final c = ItemPalette.of(k).fill;
        expect(
          _contrast(c, const Color(0xFFFFFFFF)),
          greaterThanOrEqualTo(4.5),
          reason: k,
        );
      }
    });

    test('every colour reads on its tint, and ink on a part-done day', () {
      for (final k in itemColours) {
        expect(
          _contrast(ItemPalette.of(k).line, ItemPalette.of(k).tint),
          greaterThanOrEqualTo(4),
          reason: k,
        );
        expect(
          _contrast(TendColors.light.ink, ItemPalette.of(k).part),
          greaterThanOrEqualTo(4.5),
          reason: k,
        );
      }
    });

    test('every icon key has a path on the 24 grid', () {
      expect(ItemIcons.paths.keys.toSet(), itemIcons.toSet());
      for (final k in itemIcons) {
        final b = ItemIcons.of(k).getBounds();
        expect(b.isEmpty, isFalse, reason: k);
        expect(b.left >= 0 && b.top >= 0, isTrue, reason: k);
        expect(b.right <= 24 && b.bottom <= 24, isTrue, reason: k);
      }
    });

    test('every icon key has a drawing for the home-screen widget', () {
      for (final k in [...itemIcons, 'tick']) {
        final f = File('android/app/src/main/res/drawable/widget_icon_$k.xml');
        expect(
          f.existsSync(),
          isTrue,
          reason: '$k: run tool/widget_icons.dart',
        );
        if (k != 'tick') {
          expect(f.readAsStringSync(), contains('"${ItemIcons.paths[k]}"'));
        }
      }
    });

    test('AP3 unknown keys draw as the fallbacks', () {
      expect(ItemPalette.of('ultraviolet'), ItemPalette.of(fallbackColour));
      expect(ItemIcons.of('rocket'), same(ItemIcons.of(fallbackIcon)));
    });

    test('the tint is the colour at 10% on white', () {
      final t = ItemPalette.of('blue').tint;
      expect(t.a, 1.0);
      expect(t.computeLuminance(), greaterThan(0.8));
    });

    test('text on paper and cards passes 4.5:1', () {
      const c = TendColors.light;
      for (final fg in [c.ink, c.inkSecondary, c.accentText]) {
        expect(_contrast(fg, c.paper), greaterThanOrEqualTo(4.5));
        expect(_contrast(fg, c.card), greaterThanOrEqualTo(4.5));
      }
      expect(_contrast(c.undo, c.ink), greaterThanOrEqualTo(4.5));
    });

    test('the theme uses Manrope and the paper background', () {
      final t = tendTheme();
      expect(t.textTheme.bodyLarge?.fontFamily, fontFamily);
      expect(t.scaffoldBackgroundColor, TendColors.light.paper);
      expect(t.extension<TendColors>(), isNotNull);
    });

    testWidgets('a line icon draws', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: LineIcon('pill', color: Color(0xFF000000))),
        ),
      );
      expect(find.byType(LineIcon), findsOneWidget);
      expect(tester.getSize(find.byType(LineIcon)), const Size(24, 24));
    });
  });
}
