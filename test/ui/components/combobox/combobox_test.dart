import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

import '../field_theme_fixture.dart';

/// Serves a catalogue whose default placeholder differs from the English
/// fallback, so a hard-coded string cannot pass for a translated one.
class _ComboboxLangLoader implements TranslationLoader {
  @override
  Future<Map<String, dynamic>> load(Locale locale) async => {
    'common.search_options': 'Find one',
    'common.search_placeholder': 'Look up',
  };
}

void main() {
  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Translator.instance.setLoader(_ComboboxLangLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    MagicApp.reset();
    Magic.flush();
    Translator.reset();
  });

  Widget wrap(Widget widget) {
    return MaterialApp(
      home: WindTheme(
        data: WindThemeData(),
        child: Scaffold(body: widget),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Recipe slot-class assertions
  // ---------------------------------------------------------------------------

  group('combobox recipe', () {
    test('trigger slot contains bg-surface-container-high', () {
      final cls = comboboxRecipe();
      expect(cls['trigger'], contains('bg-surface-container-high'));
    });

    test('popup slot contains bg-surface', () {
      final cls = comboboxRecipe();
      expect(cls['popup'], contains('bg-surface'));
    });

    test('item slot is non-empty', () {
      final cls = comboboxRecipe();
      expect(cls['item'], isNotEmpty);
    });

    test('all three required slots are present', () {
      final cls = comboboxRecipe();
      expect(cls.keys, containsAll(['trigger', 'popup', 'item']));
    });
  });

  // ---------------------------------------------------------------------------
  // Widget interaction tests
  // ---------------------------------------------------------------------------

  group('Combobox widget', () {
    testWidgets('renders WSelect with searchable=true', (tester) async {
      await tester.pumpWidget(
        wrap(
          MSCombobox<String>(
            value: null,
            options: const [SelectOption(value: 'a', label: 'Option A')],
            onChange: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final select = tester.widget<WSelect<String>>(
        find.byType(WSelect<String>),
      );
      expect(select.searchable, isTrue);
    });

    testWidgets('shows the translated default when no placeholder is given', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MSCombobox<String>(
            value: null,
            options: const [SelectOption(value: 'a', label: 'Option A')],
            onChange: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Find one'), findsOneWidget);
      expect(find.text('Search options...'), findsNothing);
    });

    testWidgets('names the trigger by the translated default with no value', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        wrap(
          MSCombobox<String>(
            value: null,
            options: const [SelectOption(value: 'a', label: 'Option A')],
            onChange: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.byType(WSelect<String>)).label,
        equals('Find one'),
      );
      handle.dispose();
    });
  });

  group('Combobox search placeholder', () {
    Future<void> openWith(
      WidgetTester tester, {
      String? searchPlaceholder,
    }) async {
      await tester.pumpWidget(
        wrap(
          MSCombobox<String>(
            value: null,
            searchPlaceholder: searchPlaceholder,
            options: const [SelectOption(value: 'a', label: 'Option A')],
            onChange: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(WSelect<String>));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the translated default in the search field', (
      tester,
    ) async {
      await openWith(tester);

      expect(find.text('Look up'), findsOneWidget);
      expect(find.text('Search...'), findsNothing);
    });

    testWidgets('an explicit searchPlaceholder wins over the translation', (
      tester,
    ) async {
      await openWith(tester, searchPlaceholder: 'Filter countries');

      expect(find.text('Filter countries'), findsOneWidget);
      expect(find.text('Look up'), findsNothing);
    });
  });

  group('Combobox builders', () {
    const fruit = [
      SelectOption(value: 'apple', label: 'Apple'),
      SelectOption(value: 'banana', label: 'Banana'),
    ];

    Future<void> open(
      WidgetTester tester, {
      SelectItemBuilder<String>? itemBuilder,
      EmptyStateBuilder? emptyBuilder,
    }) async {
      await tester.pumpWidget(
        wrap(
          MSCombobox<String>(
            value: null,
            options: fruit,
            onChange: (_) {},
            itemBuilder: itemBuilder,
            emptyBuilder: emptyBuilder,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(WSelect<String>));
      await tester.pumpAndSettle();
    }

    testWidgets('forwards both builders to WSelect', (tester) async {
      Widget item(BuildContext c, SelectOption<String> o, bool s, bool h) =>
          const SizedBox();
      Widget empty(BuildContext c, String q) => const SizedBox();

      await open(tester, itemBuilder: item, emptyBuilder: empty);

      final select = tester.widget<WSelect<String>>(
        find.byType(WSelect<String>),
      );
      expect(select.itemBuilder, same(item));
      expect(select.emptyBuilder, same(empty));
    });

    testWidgets('a custom itemBuilder renders for each option', (tester) async {
      await open(
        tester,
        itemBuilder: (context, option, isSelected, isHovered) =>
            Text('row:${option.label}'),
      );

      expect(find.text('row:Apple'), findsOneWidget);
      expect(find.text('row:Banana'), findsOneWidget);
    });

    testWidgets('a custom emptyBuilder renders with the query', (tester) async {
      await open(
        tester,
        emptyBuilder: (context, query) => Text('Nothing for "$query"'),
      );

      await tester.enterText(find.byType(EditableText), 'zzz');
      await tester.pumpAndSettle();

      expect(find.text('Nothing for "zzz"'), findsOneWidget);
      expect(find.text('Apple'), findsNothing);
    });

    testWidgets('null builders keep the default rows', (tester) async {
      await open(tester);

      final select = tester.widget<WSelect<String>>(
        find.byType(WSelect<String>),
      );
      expect(select.itemBuilder, isNull);
      expect(select.emptyBuilder, isNull);
      expect(find.text('Apple'), findsOneWidget);
      expect(find.text('Banana'), findsOneWidget);
    });
  });

  testWidgets('MSCombobox trigger measures at least 40 logical px tall', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        MSCombobox<String>(
          value: null,
          options: const [SelectOption(value: 'a', label: 'Option A')],
          onChange: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byType(WSelect<String>)).height,
      greaterThanOrEqualTo(40),
    );
  });

  // ---------------------------------------------------------------------------
  // Keyboard focus ring
  // ---------------------------------------------------------------------------

  group('Combobox keyboard focus', () {
    /// A `bg-primary` no palette default paints, so the ring has to come from
    /// the theme and not from the recipe's fallback.
    final theme = WindThemeData(
      aliases: const {'bg-primary': 'bg-emerald-700'},
    );

    /// The ring is an outline wind paints in a foreground DecoratedBox, so the
    /// resolved colour is read off the border rather than the className string.
    Finder ringOutline() => find.descendant(
      of: find.byType(MSCombobox<String>),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.position == DecorationPosition.foreground &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).border != null,
      ),
    );

    Future<void> pumpCombobox(
      WidgetTester tester, {
      bool disabled = false,
      Map<String, String>? classNames,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: theme,
            child: Scaffold(
              body: MSCombobox<String>(
                value: null,
                options: const [SelectOption(value: 'a', label: 'Option A')],
                onChange: (_) {},
                disabled: disabled,
                classNames: classNames,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<BorderSide> tabToRing(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      expect(ringOutline(), findsOneWidget);
      final decoration =
          tester.widget<DecoratedBox>(ringOutline()).decoration
              as BoxDecoration;

      return (decoration.border! as Border).top;
    }

    test('the trigger slot carries a focus ring with its dark pair', () {
      final trigger = comboboxRecipe()['trigger'];
      expect(trigger, contains('focus:ring-2'));
      expect(trigger, contains('focus:ring-primary-500'));
      expect(trigger, contains('dark:focus:ring-primary-400'));
    });

    testWidgets('paints no ring while the combobox is at rest', (tester) async {
      await pumpCombobox(tester);

      expect(ringOutline(), findsNothing);
    });

    testWidgets('Tab onto the combobox paints the primary ring', (
      tester,
    ) async {
      await pumpCombobox(tester);

      final side = await tabToRing(tester);

      expect(side.width, 2);
      expect(side.color, theme.getColor('emerald', 700));
      // Focus alone must not open the menu.
      expect(find.text('Option A'), findsNothing);
    });

    testWidgets('a disabled combobox is skipped by Tab and paints no ring', (
      tester,
    ) async {
      await pumpCombobox(tester, disabled: true);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      expect(ringOutline(), findsNothing);
    });

    testWidgets('a ring named in the caller trigger className wins', (
      tester,
    ) async {
      await pumpCombobox(
        tester,
        classNames: const {
          'trigger': 'focus:ring-red-500 dark:focus:ring-red-400',
        },
      );

      final side = await tabToRing(tester);

      expect(side.color, theme.getColor('red', 500));
    });
  });

  // ---------------------------------------------------------------------------
  // Touch target: 44 px below lg, unchanged from lg up
  // ---------------------------------------------------------------------------

  group('Combobox touch target', () {
    const phone = Size(390, 844);
    const desktop = Size(1280, 800);

    /// Both `physicalSize` and `devicePixelRatio` are set, since setting only
    /// the first lays the tree out at the wrong logical width.
    Future<void> pumpAt(WidgetTester tester, Size size) async {
      tester.view.devicePixelRatio = 3.0;
      tester.view.physicalSize = size * 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrap(
          Center(
            child: MSCombobox<String>(
              value: null,
              options: const [SelectOption(value: 'a', label: 'Option A')],
              onChange: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('paints at least 44 px tall on a phone', (tester) async {
      await pumpAt(tester, phone);

      expect(
        tester.getSize(find.byType(WSelect<String>)).height,
        greaterThanOrEqualTo(44),
      );
    });

    testWidgets('keeps its value vertically centred in the 44 px box', (
      tester,
    ) async {
      await pumpAt(tester, phone);

      expect(
        tester.getCenter(find.text('Find one')).dy,
        closeTo(tester.getCenter(find.byType(WSelect<String>)).dy, 1),
      );
    });

    testWidgets('meets the iOS tap target on a phone', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAt(tester, phone);

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('keeps its height from lg up', (tester) async {
      await pumpAt(tester, desktop);

      expect(tester.getSize(find.byType(WSelect<String>)).height, 40);
    });
  });

  // ---------------------------------------------------------------------------
  // Field theme
  // ---------------------------------------------------------------------------

  /// An [MSCombobox] with one option, `Option A`, for a host to size.
  Widget control({
    String? value,
    String? placeholder,
    Map<String, String>? classNames,
  }) {
    return MSCombobox<String>(
      value: value,
      placeholder: placeholder,
      classNames: classNames,
      options: const [SelectOption(value: 'a', label: 'Option A')],
      onChange: (_) {},
    );
  }

  group('combobox recipe from a theme', () {
    // The trigger before its size became a theme field, copied verbatim and not
    // derived from the recipe: a refactor that moved a token cannot move this
    // with it. The ring opens the slot, so one in a theme's size wins.
    const legacyTrigger =
        'focus:ring-2 focus:ring-primary-500 dark:focus:ring-primary-400 '
        'w-full px-3 py-[9px] min-h-11 lg:min-h-0 rounded-lg '
        'bg-surface-container-high border border-color-border text-fg flex '
        'items-center justify-between gap-2';

    test('the default theme emits the previous trigger byte for byte', () {
      expect(comboboxRecipe()['trigger'], legacyTrigger);
      expect(
        comboboxRecipe(theme: const MagicStarterFieldTheme())['trigger'],
        legacyTrigger,
      );
    });

    test('the popup and the item slots do not read the theme', () {
      final themed = comboboxRecipe(theme: hostFieldTheme);
      final stock = comboboxRecipe();

      expect(themed['popup'], stock['popup']);
      expect(themed['item'], stock['item']);
    });

    test('the size replaces the padding and minimum height run only', () {
      final trigger = comboboxRecipe(theme: hostFieldTheme)['trigger']!;

      expect(
        trigger,
        startsWith(
          'focus:ring-2 focus:ring-primary-500 dark:focus:ring-primary-400 '
          'w-full px-3 py-2.5 text-[17px] leading-[22px] rounded-lg ',
        ),
      );
      for (final gone in ['py-[9px]', 'min-h-11', 'lg:min-h-0']) {
        expect(trigger.split(' '), isNot(contains(gone)));
      }
    });
  });

  group('combobox default theme', () {
    for (final entry in {
      'phone': (kPhone, 44.0),
      'desktop': (kDesktop, 40.0),
    }.entries) {
      testWidgets('paints ${entry.value.$2} px tall on a ${entry.key}', (
        tester,
      ) async {
        await pumpControlAt(tester, entry.value.$1, control());

        expect(
          tester.getSize(find.byType(WSelect<String>)).height,
          entry.value.$2,
        );
      });
    }
  });

  group('combobox host theme', () {
    for (final brightness in Brightness.values) {
      for (final entry in {'phone': kPhone, 'desktop': kDesktop}.entries) {
        final label = '${brightness.name} ${entry.key}';

        testWidgets('is 44 px tall with a 17 on 22 value, centred, $label', (
          tester,
        ) async {
          MagicStarter.useFieldTheme(hostFieldTheme);
          await pumpControlAt(
            tester,
            entry.value,
            control(value: 'a'),
            brightness: brightness,
          );

          final trigger = find.byType(WSelect<String>);

          expect(tester.getSize(trigger).height, 44);
          expect(paintedStyle(tester, 'Option A')?.fontSize, 17);
          expect(lineHeightOf(tester, 'Option A'), closeTo(22, 0.01));
          expect(
            glyphCentre(tester, 'Option A'),
            closeTo(tester.getCenter(trigger).dy, 1),
          );
        });

        testWidgets(
          'is 44 px tall with a 17 on 22 placeholder, centred, $label',
          (tester) async {
            MagicStarter.useFieldTheme(hostFieldTheme);
            await pumpControlAt(
              tester,
              entry.value,
              control(placeholder: 'Choose one'),
              brightness: brightness,
            );

            final trigger = find.byType(WSelect<String>);

            expect(tester.getSize(trigger).height, 44);
            expect(paintedStyle(tester, 'Choose one')?.fontSize, 17);
            expect(lineHeightOf(tester, 'Choose one'), closeTo(22, 0.01));
            expect(
              glyphCentre(tester, 'Choose one'),
              closeTo(tester.getCenter(trigger).dy, 1),
            );
          },
        );
      }
    }

    testWidgets('a caller trigger className still wins over the theme', (
      tester,
    ) async {
      MagicStarter.useFieldTheme(hostFieldTheme);
      await pumpControlAt(
        tester,
        kPhone,
        control(value: 'a', classNames: const {'trigger': 'py-4'}),
      );

      expect(
        tester.getSize(find.byType(WSelect<String>)).height,
        16 + 22 + 16 + 2,
      );
    });

    testWidgets('useWindTheme after useFieldTheme keeps the host standard', (
      tester,
    ) async {
      MagicStarter.useFieldTheme(hostFieldTheme);
      MagicStarter.useWindTheme(WindThemeData());
      await pumpControlAt(tester, kDesktop, control(value: 'a'));

      expect(tester.getSize(find.byType(WSelect<String>)).height, 44);
    });
  });
}
