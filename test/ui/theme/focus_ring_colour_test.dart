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
    Color? ringColor,
  }) async {
    final FocusHighlightStrategy previous =
        FocusManager.instance.highlightStrategy;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = previous);

    await tester.pumpWidget(
      host(themeOf(brightness, aliases).copyWith(ringColor: ringColor), child),
    );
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

  Widget select({Map<String, String>? classNames}) => MSSelect<String>(
    options: const [SelectOption(value: 'a', label: 'A')],
    placeholder: 'Pick one',
    onChange: (_) {},
    classNames: classNames,
  );

  Widget combobox() => MSCombobox<String>(
    options: const [SelectOption(value: 'a', label: 'A')],
    placeholder: 'Pick one',
    onChange: (_) {},
  );

  Widget segments({Map<String, String>? classNames}) =>
      MSSegmentedControl<String>(
        options: const ['Monthly'],
        selectedIndex: 0,
        onChanged: (_) {},
        classNames: classNames,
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
    'a select': (() => select(), _primary),
    'a segment': (() => segments(), _primary),
    'a combobox': (() => combobox(), _primary),
    'a radio': (
      () => MSRadio<int>(value: 1, groupValue: 2, onChanged: (_) {}),
      _primary,
    ),
    'the action of a neutral toast': (
      () => MSToast(message: 'Archived', actionLabel: 'Undo', onAction: () {}),
      _primary,
    ),
    'a tappable settings row': (
      () => MSSettingsRow(title: 'Language', onTap: () {}),
      _primary,
    ),
    'a settings nav row': (
      () => const MSSettingsNavRow(title: 'Profile', to: '/profile'),
      _primary,
    ),
    'a small control of the auth screens': (
      () => MagicStarterPasswordToggle(obscured: true, onToggle: () {}),
      _primary,
    ),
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

    for (final Brightness brightness in Brightness.values) {
      testWidgets(
        'a row of a dropdown menu rings in the primary fill in ${brightness.name}',
        (tester) async {
          final BorderSide? trigger = await focusedRing(
            tester,
            MSDropdownMenu(
              items: [MSDropdownMenuItem(label: 'Edit', onTap: () {})],
              child: const Text('Open'),
            ),
            brightness: brightness,
          );
          expect(trigger, isNull);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();

          await tab(tester);

          expect(ring(tester)?.color, _primary[brightness]);
        },
      );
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

  testWidgets('a gradient fill rings in its first stop', (tester) async {
    final BorderSide? side = await focusedRing(
      tester,
      button(ButtonIntent.primary),
      aliases: {'bg-primary': 'bg-gradient-to-r from-[#C2381B] to-[#123456]'},
    );

    expect(side?.color, _primary[Brightness.light]);
  });

  testWidgets('a gradient whose first stop has no colour rings in the next', (
    tester,
  ) async {
    final BorderSide? side = await focusedRing(
      tester,
      button(ButtonIntent.primary),
      aliases: {'bg-primary': 'bg-gradient-to-r from-nobrand-600 to-[#C2381B]'},
    );

    expect(side?.color, _primary[Brightness.light]);
  });

  testWidgets('no WindTheme answers the shipped classes', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Builder(
        builder: (BuildContext inner) {
          context = inner;

          return const SizedBox();
        },
      ),
    );

    expect(
      MagicStarterTokens.focusRing(context, fill: 'bg-destructive'),
      MagicStarterTokens.destructiveFocusRing,
    );
    expect(
      MagicStarterTokens.stateBorder(
        context,
        fill: 'bg-primary',
        state: 'checked:',
      ),
      'checked:border-primary-600 dark:checked:border-primary-500',
    );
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

    // Alpha kept: it is the ring the host drew, not a fill to borrow from.
    const Color amber = Color(0x80FFC107);
    for (final ButtonIntent intent in [
      ButtonIntent.primary,
      ButtonIntent.destructive,
    ]) {
      testWidgets('as the ringColor of the theme, on a ${intent.name} button', (
        tester,
      ) async {
        final BorderSide? side = await focusedRing(
          tester,
          button(intent),
          ringColor: amber,
        );

        expect(side?.color, amber);
      });
    }

    testWidgets('as an alias over the ringColor of the theme', (tester) async {
      final BorderSide? side = await focusedRing(
        tester,
        const MSInput(),
        aliases: {'ring-primary': 'ring-[#123456]'},
        ringColor: amber,
      );

      expect(side?.color, hostColour);
    });

    for (final ButtonIntent intent in ButtonIntent.values) {
      testWidgets('in the shape classes of a ${intent.name} button', (
        tester,
      ) async {
        MagicStarter.useButtonTheme(
          const MagicStarterButtonTheme(
            shapeClassName: 'rounded-lg focus:ring-[#123456]',
          ),
        );

        final BorderSide? side = await focusedRing(tester, button(intent));

        expect(side?.color, hostColour);
      });
    }

    testWidgets('with its width too, in the shape classes of a button', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          shapeClassName: 'rounded-full focus:ring-4 focus:ring-[#123456]',
        ),
      );

      final BorderSide? side = await focusedRing(
        tester,
        button(ButtonIntent.primary),
      );

      expect((side?.width, side?.color), (4, hostColour));
    });

    testWidgets('with its width too, in the size classes of a field', (
      tester,
    ) async {
      MagicStarter.useFieldTheme(
        const MagicStarterFieldTheme(
          inputSizeClassName: 'py-3 focus:ring-4 focus:ring-[#123456]',
          selectSizeClassName: 'py-3 focus:ring-4 focus:ring-[#123456]',
          segmentedMdClassName: 'py-3 focus:ring-4 focus:ring-[#123456]',
        ),
      );

      for (final Widget control in [const MSInput(), select(), segments()]) {
        await tester.pumpWidget(const SizedBox());
        final BorderSide? side = await focusedRing(tester, control);
        expect((side?.width, side?.color), (4, hostColour), reason: '$control');
      }
    });

    testWidgets('in the size classes of every field', (tester) async {
      MagicStarter.useFieldTheme(
        const MagicStarterFieldTheme(
          inputSizeClassName: 'py-3 focus:ring-[#123456]',
          selectSizeClassName: 'py-3 focus:ring-[#123456]',
          segmentedMdClassName: 'py-3 focus:ring-[#123456]',
        ),
      );

      for (final Widget control in [
        const MSInput(),
        const MSInput(state: InputState.error),
        select(),
        combobox(),
        segments(),
      ]) {
        await tester.pumpWidget(const SizedBox());
        expect(
          (await focusedRing(tester, control))?.color,
          hostColour,
          reason: '$control',
        );
      }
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
      'a select trigger': select(
        classNames: {'trigger': 'focus:ring-[#123456]'},
      ),
      'a segment': segments(classNames: {'item': 'focus:ring-[#123456]'}),
    };
    for (final MapEntry(key: name, value: control) in withClassName.entries) {
      testWidgets('in the className of $name', (tester) async {
        expect((await focusedRing(tester, control))?.color, hostColour);
      });
    }
  });

  group('a ring string of the host stays as written', () {
    // The shipped defaults, copied: a host that names the palette on purpose is
    // not a host that said nothing.
    const String formRing =
        'focus:ring-2 focus:ring-primary-500 dark:focus:ring-primary-400 '
        'focus:rounded-lg';
    const String rowRing =
        'focus:ring-2 focus:ring-inset '
        'focus:ring-primary-500 dark:focus:ring-primary-400';

    test('and the defaults read as before without a context', () {
      expect(const MagicStarterFormTheme().focusRingClassName, formRing);
      expect(
        const MagicStarterNavigationTheme().settingsRowFocusClassName,
        rowRing,
      );
    });

    for (final (String name, String form, String row, Color colour) in [
      (
        'its own colour',
        'focus:ring-2 focus:ring-[#123456]',
        'focus:ring-2 focus:ring-inset focus:ring-[#123456]',
        const Color(0xFF123456),
      ),
      ('the shipped string', formRing, rowRing, _windDefault),
    ]) {
      void useHostRings() {
        MagicStarter.useFormTheme(
          MagicStarterFormTheme(focusRingClassName: form),
        );
        MagicStarter.useNavigationTheme(
          MagicStarterNavigationTheme(settingsRowFocusClassName: row),
        );
      }

      Future<void> expectHostRings(WidgetTester tester) async {
        for (final Widget control in [
          MagicStarterPasswordToggle(obscured: true, onToggle: () {}),
          MSSettingsRow(title: 'Language', onTap: () {}),
          const MSSettingsNavRow(title: 'Profile', to: '/profile'),
        ]) {
          await tester.pumpWidget(const SizedBox());
          expect((await focusedRing(tester, control))?.color, colour);
        }
        expect(MagicStarter.formTheme.focusRingClassName, form);
        expect(MagicStarter.navigationTheme.settingsRowFocusClassName, row);
      }

      testWidgets('with $name', (tester) async {
        useHostRings();

        await expectHostRings(tester);
      });

      testWidgets('with $name, through copyWith and useWindTheme', (
        tester,
      ) async {
        useHostRings();
        MagicStarter.useFormTheme(
          MagicStarter.formTheme.copyWith(linkClassName: 'text-fg'),
        );
        MagicStarter.useNavigationTheme(
          MagicStarter.navigationTheme.copyWith(badgeClassName: 'text-fg'),
        );
        MagicStarter.useWindTheme(themeOf(Brightness.light));
        MagicStarter.useWindTheme(themeOf(Brightness.light));

        await expectHostRings(tester);
      });
    }

    testWidgets('and one it never set still resolves after both', (
      tester,
    ) async {
      MagicStarter.useFormTheme(
        MagicStarter.formTheme.copyWith(linkClassName: 'text-fg'),
      );
      MagicStarter.useNavigationTheme(
        MagicStarter.navigationTheme.copyWith(badgeClassName: 'text-fg'),
      );
      MagicStarter.useWindTheme(themeOf(Brightness.light));

      for (final Widget control in [
        MagicStarterPasswordToggle(obscured: true, onToggle: () {}),
        MSSettingsRow(title: 'Language', onTap: () {}),
      ]) {
        await tester.pumpWidget(const SizedBox());
        expect(
          (await focusedRing(tester, control))?.color,
          _primary[Brightness.light],
        );
      }
    });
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
