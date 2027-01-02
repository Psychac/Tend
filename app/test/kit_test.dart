import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/ui/kit/kit.dart';
import 'package:tend/ui/kit/primitives.dart';
import 'package:tend/ui/kit/theme.dart';
import 'package:tend/ui/kit/tokens.dart';

Widget _host(Widget child) => MaterialApp(
  theme: tendTheme(),
  home: Scaffold(
    body: Center(child: SizedBox(width: 390, child: child)),
  ),
);

void main() {
  group('shared widgets (UX spec 8, design files)', () {
    testWidgets('tab labels stay on one line, all one size, at 200% text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(() async {
        final font = File('assets/fonts/Manrope.ttf').readAsBytesSync();
        await (FontLoader(
          fontFamily,
        )..addFont(Future.value(ByteData.sublistView(font)))).load();
      });
      const labels = ['Today', 'Everything', 'People', 'You'];
      await tester.pumpWidget(
        MaterialApp(
          theme: tendTheme(),
          home: Scaffold(
            bottomNavigationBar: TendTabBar(
              tabs: [for (final l in labels) TabSpec(l, UiIcon.today)],
              index: 1,
              onSelect: (_) {},
            ),
          ),
        ),
      );
      final heights = {
        for (final l in labels) tester.getRect(find.text(l)).height,
      };
      expect(heights, hasLength(1));
      expect(heights.single, lessThan(30)); // two lines would be over 40
      expect(tester.takeException(), isNull);
    });

    testWidgets('QS27 a button takes no second tap while its save runs', (
      tester,
    ) async {
      var saves = 0;
      var pending = Completer<void>();
      await tester.pumpWidget(
        _host(
          TendButton(
            label: 'Save',
            onPressed: () {
              saves++;
              return pending.future;
            },
          ),
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(saves, 1);

      pending.complete();
      await tester.pump();
      pending = Completer<void>();
      await tester.tap(find.text('Save'));
      expect(saves, 2); // free again once the save ended
      pending.complete();
    });

    testWidgets('QS71 a picked choice is read as selected on its button', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          Pressable(
            key: const ValueKey('choice'),
            selected: true,
            inMutuallyExclusiveGroup: true,
            onTap: () {},
            semanticLabel: 'Blue',
            child: const SizedBox(width: 40, height: 40),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('choice'))),
        isSemantics(
          label: 'Blue',
          isButton: true,
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );
      semantics.dispose();
    });

    test('QS71 no Semantics(selected:) wraps a Pressable from outside', () {
      final outside = RegExp(
        r'Semantics\(\s*(?:\w+: [^,()]+,\s*)*selected:[^,()]+,'
        r'\s*(?:\w+: [^,()]+,\s*)*child: Pressable\(',
      );
      final slips = <String>[
        for (final f in Directory('lib/ui').listSync(recursive: true))
          if (f is File &&
              f.path.endsWith('.dart') &&
              outside.hasMatch(f.readAsStringSync()))
            f.path,
      ];
      expect(slips, isEmpty);
    });

    test('QS85 every public kit widget is used outside the kit', () {
      String read(FileSystemEntity f) => (f as File).readAsStringSync();
      bool dart(FileSystemEntity f) => f is File && f.path.endsWith('.dart');
      final kit = Directory('lib/ui/kit').listSync().where(dart).toList();
      final rest = Directory('lib')
          .listSync(recursive: true)
          .where((f) => dart(f) && !f.path.contains('kit'))
          .map(read)
          .join('\n');
      final unused = <String>[
        for (final f in kit)
          for (final m in RegExp(
            r'^class ([A-Z]\w*) extends State(less|ful)Widget',
            multiLine: true,
          ).allMatches(read(f)))
            if (!RegExp('\\b${m[1]}\\b').hasMatch(rest) &&
                !kit.any(
                  (k) =>
                      RegExp('\\b${m[1]}\\(').allMatches(read(k)).length >
                      (k.path == f.path ? 1 : 0),
                ))
              m[1]!,
      ];
      expect(unused, isEmpty);
    });

    test('QS85 tab titles come from ScreenHeader, not a hand-rolled Text', () {
      final tabs = [
        'lib/ui/screens/everything_screen.dart',
        'lib/ui/screens/you_screen.dart',
        'lib/ui/screens/people/people_tab.dart',
      ];
      for (final path in tabs) {
        final src = File(path).readAsStringSync();
        expect(src, contains('ScreenHeader('), reason: path);
        expect(
          RegExp(r'header: true,\s*child: Text\(').hasMatch(src) &&
              src.contains('largeTitle'),
          isFalse,
          reason: path,
        );
      }
    });

    testWidgets('QS85 ScreenHeader puts a trailing widget beside the title', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const ScreenHeader(
            title: 'Today',
            eyebrow: 'Sat 26 Dec',
            subtitle: '2 things left',
            trailing: SizedBox(key: ValueKey('ring'), width: 40, height: 40),
          ),
        ),
      );
      expect(find.text('2 things left'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('ring'))).dx,
        greaterThan(tester.getTopRight(find.text('Today')).dx),
      );
    });

    testWidgets('a row opens, and only its circle finishes', (tester) async {
      var opened = 0;
      var done = 0;
      await tester.pumpWidget(
        _host(
          ItemRow(
            name: 'Change bedsheets',
            iconKey: 'bed',
            colourKey: 'teal',
            line: 'Waiting since 6 December, every two weeks or so, ' * 2,
            circle: CircleKind.open,
            circleLabel: 'Mark done: Change bedsheets',
            onOpen: () => opened++,
            onCircle: () => done++,
          ),
        ),
      );
      await tester.tap(find.text('Change bedsheets'));
      expect((opened, done), (1, 0));
      await tester.tap(find.byType(DoneCircle));
      expect((opened, done), (1, 1));
      // A long line wraps, so its end is never cut off.
      final line = tester.renderObject<RenderParagraph>(
        find.textContaining('Waiting since'),
      );
      expect(line.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a row that goes somewhere says what is chosen now', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            child: NavRow(
              icon: UiIcon.calendar,
              title: 'Week starts on',
              value: 'Monday',
              onTap: () => taps++,
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(NavRow)).height, Dim.row);
      await tester.tap(find.bySemanticsLabel('Week starts on. Monday'));
      expect(taps, 1);
    });

    testWidgets('tiles sit two to a row, 12 apart', (tester) async {
      await tester.pumpWidget(
        _host(
          TileGrid(
            children: [
              for (final n in ['A', 'B', 'C']) Text(n),
            ],
          ),
        ),
      );
      final a = tester.getTopLeft(find.text('A'));
      final b = tester.getTopLeft(find.text('B'));
      final c = tester.getTopLeft(find.text('C'));
      expect(a.dy, b.dy);
      expect(c.dy, greaterThan(a.dy));
      expect(c.dx, a.dx);
    });

    testWidgets('a row opens; only its circle finishes it', (tester) async {
      var opened = 0, finished = 0;
      await tester.pumpWidget(
        _host(
          ItemRow(
            name: 'Vitamins',
            iconKey: 'pill',
            colourKey: 'rose',
            line: 'Any time today',
            circle: CircleKind.open,
            circleLabel: 'Mark done: Vitamins',
            onOpen: () => opened++,
            onCircle: () => finished++,
          ),
        ),
      );
      expect(tester.getSize(find.byType(ItemRow)).height, Dim.row);
      await tester.tap(find.text('Vitamins'));
      expect((opened, finished), (1, 0));
      // Anywhere in the end of the row, not only on the ring.
      final row = tester.getRect(find.byType(ItemRow));
      await tester.tapAt(row.topRight + const Offset(-4, 4));
      expect((opened, finished), (1, 1));
    });

    testWidgets('the stepper steps, and a missing step is disabled', (
      tester,
    ) async {
      var n = 3;
      await tester.pumpWidget(
        _host(
          CountStepper(
            value: '$n',
            unitLine: 'of 8 glasses today',
            onMinus: null,
            onPlus: () => n++,
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('One more'));
      expect(n, 4);
      await tester.tap(find.bySemanticsLabel('One less'));
      expect(n, 4);
    });

    testWidgets('the tab bar marks the current tab and selects others', (
      tester,
    ) async {
      var picked = -1;
      await tester.pumpWidget(
        _host(
          TendTabBar(
            tabs: const [
              TabSpec('Today', UiIcon.today),
              TabSpec('Everything', UiIcon.everything),
              TabSpec('You', UiIcon.you),
            ],
            index: 0,
            onSelect: (i) => picked = i,
          ),
        ),
      );
      final today = tester.widget<Text>(find.text('Today'));
      final you = tester.widget<Text>(find.text('You'));
      expect(today.style?.color, TendColors.light.ink);
      expect(you.style?.color, TendColors.light.inkSecondary);
      await tester.tap(find.text('You'));
      expect(picked, 2);
    });

    testWidgets('the add button is 54', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _host(Center(child: AddButton(onTap: () => tapped = true))),
      );
      expect(tester.getSize(find.byType(AddButton)), const Size(54, 54));
      await tester.tap(find.byType(AddButton));
      expect(tapped, isTrue);
    });

    testWidgets('chips keep a 44 tap target', (tester) async {
      await tester.pumpWidget(
        _host(
          Wrap(
            children: [
              TendChip(label: 'Every day', onTap: () {}, selected: true),
              TendChip(label: 'Custom…', onTap: () {}, dashed: true),
            ],
          ),
        ),
      );
      for (final e in find.byType(TendChip).evaluate()) {
        expect(tester.getSize(find.byWidget(e.widget)).height, greaterThan(43));
      }
    });

    testWidgets('a sheet opens with its handle and header', (tester) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showTendSheet<void>(
                context,
                builder: (_) => const SheetHeader(
                  title: 'Drink water',
                  subtitle: '8 glasses a day',
                  iconKey: 'drop',
                  colourKey: 'blue',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(TendSheet), findsOneWidget);
      expect(find.text('Drink water'), findsOneWidget);
      expect(find.byType(IconSquare), findsOneWidget);
    });

    testWidgets('a disabled main button shows grey', (tester) async {
      await tester.pumpWidget(
        _host(const TendButton(label: 'Save', onPressed: null)),
      );
      final box =
          tester
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: find.byType(TendButton),
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration!
              as BoxDecoration;
      expect(box.color, TendColors.light.hairline);
      expect(tester.getSize(find.byType(TendButton)).height, Dim.button);
    });
  });
}
