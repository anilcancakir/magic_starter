import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// What `design:sync` writes: hex pairs under the fill roles, with no
/// `border-primary` or `border-destructive` key and no `primary` palette.
const Map<String, String> _aliases = {
  'bg-primary': 'bg-[#C2381B] dark:bg-[#FF8A65]',
  'bg-destructive': 'bg-[#A01540] dark:bg-[#F06292]',
  'border-color-border': 'border-[#D7CCC8] dark:border-[#4E342E]',
};

const Map<Brightness, Color> _primary = {
  Brightness.light: Color(0xFFC2381B),
  Brightness.dark: Color(0xFFFF8A65),
};

const Map<Brightness, Color> _destructive = {
  Brightness.light: Color(0xFFA01540),
  Brightness.dark: Color(0xFFF06292),
};

const Map<Brightness, Color> _resting = {
  Brightness.light: Color(0xFFD7CCC8),
  Brightness.dark: Color(0xFF4E342E),
};

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('log', () => LogManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
  });

  tearDown(() {
    MagicApp.reset();
    Magic.flush();
  });

  Widget host(WindThemeData theme, Widget child) {
    return WindTheme(
      data: theme,
      child: MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  /// The colour of the border [child] paints, read from the painted box and
  /// not from a class string: a token that parses to nothing cannot pass.
  Future<Color?> borderOf(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
    Map<String, String> aliases = const {},
    Map<String, String> base = _aliases,
    bool hover = false,
  }) async {
    await tester.pumpWidget(
      host(
        WindThemeData(
          brightness: brightness,
          syncWithSystem: false,
          aliases: {...base, ...aliases},
        ),
        child,
      ),
    );

    if (hover) {
      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byWidget(child)));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    return tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byWidget(child),
            matching: find.byWidgetPredicate(
              (Widget widget) =>
                  widget is DecoratedBox &&
                  widget.position == DecorationPosition.background,
            ),
          ),
        )
        .map((box) => (box.decoration as BoxDecoration).border?.top)
        .nonNulls
        .where((side) => side.width > 0)
        .single
        .color;
  }

  Widget input({InputState state = InputState.error, String? className}) =>
      MSInput(state: state, className: className);

  Widget textarea({
    TextareaState state = TextareaState.error,
    String? className,
  }) => MSTextarea(state: state, className: className);

  Widget checkbox({bool value = true, String? className}) =>
      MSCheckbox(value: value, onChanged: (_) {}, className: className);

  Widget radio({String? className}) => MSRadio<String>(
    value: 'a',
    groupValue: 'b',
    onChanged: (_) {},
    className: className,
  );

  final Map<
    String,
    ({
      Widget Function({String? className}) build,
      Map<Brightness, Color> colours,
      String role,
      bool hover,
    })
  >
  controls = {
    'an input in error': (
      build: input,
      colours: _destructive,
      role: 'border-destructive',
      hover: false,
    ),
    'a textarea in error': (
      build: textarea,
      colours: _destructive,
      role: 'border-destructive',
      hover: false,
    ),
    'a checked checkbox': (
      build: checkbox,
      colours: _primary,
      role: 'border-primary',
      hover: false,
    ),
    'a hovered radio': (
      build: radio,
      colours: _primary,
      role: 'border-primary',
      hover: true,
    ),
  };

  for (final MapEntry(key: name, value: control) in controls.entries) {
    group(name, () {
      for (final Brightness brightness in Brightness.values) {
        testWidgets('is bordered in the fill colour in ${brightness.name}', (
          tester,
        ) async {
          expect(
            await borderOf(
              tester,
              control.build(),
              brightness: brightness,
              hover: control.hover,
            ),
            control.colours[brightness],
          );
        });
      }

      testWidgets('takes the ${control.role} alias of the host', (
        tester,
      ) async {
        expect(
          await borderOf(
            tester,
            control.build(),
            brightness: Brightness.dark,
            aliases: {control.role: 'border-[#654321] dark:border-[#123456]'},
            hover: control.hover,
          ),
          const Color(0xFF123456),
        );
      });

      testWidgets('lets a border in the className win', (tester) async {
        final String prefix = control.hover ? 'hover:' : '';

        expect(
          await borderOf(
            tester,
            control.build(className: '${prefix}border-[#123456]'),
            hover: control.hover,
          ),
          const Color(0xFF123456),
        );
      });
    });
  }

  group('a control at rest keeps the border role', () {
    final Map<String, Widget> resting = {
      'an input': input(state: InputState.normal),
      'a textarea': textarea(state: TextareaState.normal),
      'an unchecked checkbox': checkbox(value: false),
      'a radio': radio(),
    };

    for (final MapEntry(key: name, value: control) in resting.entries) {
      testWidgets(name, (tester) async {
        expect(await borderOf(tester, control), _resting[Brightness.light]);
      });
    }
  });
}
