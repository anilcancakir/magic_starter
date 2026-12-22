import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// Wind's own ring colour, which a class it cannot resolve falls back to.
const Color _windDefault = Color(0xFF3B82F6);

/// What `design:sync` writes: hex pairs under the fill roles, with no `ring-*`
/// key and no `primary` palette.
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

  WindThemeData themeOf(
    Brightness brightness, [
    Map<String, String> extra = const {},
  ]) {
    return WindThemeData(
      brightness: brightness,
      syncWithSystem: false,
      aliases: {..._aliases, ...extra},
    );
  }

  Widget host(WindThemeData theme, Widget child) {
    return WindTheme(
      data: theme,
      child: MaterialApp(
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  /// The outline Wind paints over the box, not a class string: a token that
  /// parses to nothing cannot pass.
  BorderSide? ring(WidgetTester tester) {
    return tester
        .widgetList<DecoratedBox>(
          find.byWidgetPredicate(
            (Widget widget) =>
                widget is DecoratedBox &&
                widget.position == DecorationPosition.foreground,
          ),
        )
        .map((box) => (box.decoration as BoxDecoration).border?.top)
        .nonNulls
        .where((side) => side.width > 0)
        .singleOrNull;
  }

  Future<void> tab(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Mounts [child] alone and moves the keyboard focus onto it.
  Future<BorderSide?> focusedRing(
    WidgetTester tester,
    Widget child, {
    Brightness brightness = Brightness.light,
    Map<String, String> aliases = const {},
  }) async {
    final FocusHighlightStrategy previous =
        FocusManager.instance.highlightStrategy;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = previous);

    await tester.pumpWidget(host(themeOf(brightness, aliases), child));
    await tester.pump();
    expect(ring(tester), isNull, reason: 'nothing is focused yet');

    await tab(tester);

    return ring(tester);
  }

  Widget button(ButtonIntent intent, {String? className}) => MSButton(
    intent: intent,
    className: className,
    onPressed: () {},
    child: const WText('Save'),
  );

  final Map<String, (Widget Function(), Map<Brightness, Color>)> controls = {
    for (final ButtonIntent intent in ButtonIntent.values)
      'a ${intent.name} button': (
        () => button(intent),
        intent == ButtonIntent.destructive ? _destructive : _primary,
      ),
    'an input': (() => const MSInput(), _primary),
    'an input in error': (
      () => const MSInput(state: InputState.error),
      _destructive,
    ),
    'a textarea': (() => const MSTextarea(), _primary),
    'a textarea in error': (
      () => const MSTextarea(state: TextareaState.error),
      _destructive,
    ),
    'a checkbox': (() => MSCheckbox(value: false, onChanged: (_) {}), _primary),
    'a switch': (() => MSSwitch(value: false, onChanged: (_) {}), _primary),
  };

  group('under a theme that only names the fills', () {
    for (final Brightness brightness in Brightness.values) {
      for (final MapEntry(key: name, value: (build, colours))
          in controls.entries) {
        testWidgets('$name rings in the fill colour in ${brightness.name}', (
          tester,
        ) async {
          final BorderSide? side = await focusedRing(
            tester,
            build(),
            brightness: brightness,
          );

          expect(side?.color, colours[brightness]);
          expect(side?.color, isNot(_windDefault));
          expect(side?.width, 2);
        });
      }
    }

    testWidgets('the handle of an expandable sheet rings in the primary fill', (
      tester,
    ) async {
      final BorderSide? before = await focusedRing(
        tester,
        Builder(
          builder: (context) => GestureDetector(
            onTap: () => MSBottomSheet.show<void>(
              context,
              expandable: true,
              body: const SizedBox(height: 100),
            ),
            child: const Text('Open'),
          ),
        ),
      );
      expect(before, isNull);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tab(tester);

      expect(ring(tester)?.color, _primary[Brightness.light]);
    });
  });

  testWidgets('the ring follows a brightness change', (tester) async {
    await focusedRing(tester, button(ButtonIntent.primary));

    await tester.pumpWidget(
      host(themeOf(Brightness.dark), button(ButtonIntent.primary)),
    );
    await tester.pumpAndSettle();

    expect(ring(tester)?.color, _primary[Brightness.dark]);
  });

  group('a host ring wins', () {
    const Color hostColour = Color(0xFF123456);

    testWidgets('as a ring-primary alias', (tester) async {
      final BorderSide? side = await focusedRing(
        tester,
        const MSInput(),
        aliases: {'ring-primary': 'ring-[#123456] dark:ring-[#654321]'},
      );

      expect(side?.color, hostColour);
    });

    testWidgets('as a ring-destructive alias, in dark', (tester) async {
      final BorderSide? side = await focusedRing(
        tester,
        button(ButtonIntent.destructive),
        brightness: Brightness.dark,
        aliases: {'ring-destructive': 'ring-[#654321] dark:ring-[#123456]'},
      );

      expect(side?.color, hostColour);
    });

    for (final ButtonIntent intent in ButtonIntent.values) {
      testWidgets('in the size classes of a ${intent.name} button', (
        tester,
      ) async {
        MagicStarter.useButtonTheme(
          const MagicStarterButtonTheme(
            mdClassName: 'px-4 py-2 text-sm focus:ring-[#123456]',
          ),
        );

        final BorderSide? side = await focusedRing(tester, button(intent));

        expect(side?.color, hostColour);
      });
    }

    testWidgets('in the ghost and the secondary border classes', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          ghostClassName: 'text-fg focus:ring-[#123456]',
          secondaryBorderClassName: 'border focus:ring-[#123456]',
        ),
      );

      expect(
        (await focusedRing(tester, button(ButtonIntent.ghost)))?.color,
        hostColour,
      );
      await tester.pumpWidget(const SizedBox());
      expect(
        (await focusedRing(tester, button(ButtonIntent.secondary)))?.color,
        hostColour,
      );
    });

    final Map<String, Widget> withClassName = {
      'a button': button(
        ButtonIntent.primary,
        className: 'focus:ring-[#123456]',
      ),
      'an input': const MSInput(className: 'focus:ring-[#123456]'),
      'a textarea': const MSTextarea(className: 'focus:ring-[#123456]'),
      'a checkbox': MSCheckbox(
        value: false,
        onChanged: (_) {},
        className: 'focus:ring-[#123456]',
      ),
      'a switch': MSSwitch(
        value: false,
        onChanged: (_) {},
        className: 'focus:ring-[#123456]',
      ),
    };
    for (final MapEntry(key: name, value: control) in withClassName.entries) {
      testWidgets('in the className of $name', (tester) async {
        expect((await focusedRing(tester, control))?.color, hostColour);
      });
    }
  });

  group('MagicStarterButtonTheme.focusRingClassName', () {
    for (final ButtonIntent intent in ButtonIntent.values) {
      testWidgets('replaces the ring of a ${intent.name} button', (
        tester,
      ) async {
        MagicStarter.useButtonTheme(
          const MagicStarterButtonTheme(
            focusRingClassName: 'focus:ring-4 focus:ring-[#123456]',
          ),
        );

        final BorderSide? side = await focusedRing(tester, button(intent));

        expect(side?.color, const Color(0xFF123456));
        expect(side?.width, 4);
        // The shipped offset is replaced too, not kept under the host's ring.
        expect(side?.strokeAlign, BorderSide.strokeAlignOutside);
      });
    }

    testWidgets('empty draws no ring', (tester) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(focusRingClassName: ''),
      );

      expect(await focusedRing(tester, button(ButtonIntent.primary)), isNull);
    });
  });

  group('MagicStarterTokens.focusRing', () {
    Future<String> resolve(
      WidgetTester tester,
      WindThemeData theme,
      String fill,
    ) async {
      late String resolved;
      await tester.pumpWidget(
        host(
          theme,
          Builder(
            builder: (context) {
              resolved = MagicStarterTokens.focusRing(context, fill: fill);

              return const SizedBox();
            },
          ),
        ),
      );

      return resolved;
    }

    testWidgets(
      'answers the host alias, then the fill, then the shipped pair',
      (tester) async {
        expect(
          await resolve(
            tester,
            themeOf(Brightness.light, {'ring-destructive': 'ring-[#123456]'}),
            'bg-destructive',
          ),
          'focus:ring-destructive',
        );
        expect(
          await resolve(tester, themeOf(Brightness.light), 'bg-destructive'),
          'focus:ring-[#a01540]',
        );
        expect(
          await resolve(tester, WindThemeData(), 'bg-destructive'),
          'focus:ring-red-500 dark:focus:ring-red-400',
        );
      },
    );

    testWidgets('answers the shipped primary pair for a fill with no colour', (
      tester,
    ) async {
      expect(
        await resolve(
          tester,
          WindThemeData(aliases: {'bg-primary': 'shadow-md'}),
          'bg-primary',
        ),
        'focus:ring-primary-500 dark:focus:ring-primary-400',
      );
    });
  });
}
