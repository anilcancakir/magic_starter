import 'package:material_ui/material_ui.dart' hide Radio;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/components/radio/radio.preview.dart';

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('magic_starter', () => MagicStarterManager());
  });

  tearDown(() {
    MagicApp.reset();
    Magic.flush();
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
  // Recipe variant-class assertions
  // ---------------------------------------------------------------------------

  group('radio recipe', () {
    test('shell recipe emits rounded-full token', () {
      final cls = radioShellRecipe();
      expect(cls, contains('rounded-full'));
    });

    test('shell recipe emits border token', () {
      final cls = radioShellRecipe();
      expect(cls, contains('border'));
    });

    test('shell recipe includes selected: state prefix for primary color', () {
      final cls = radioShellRecipe();
      expect(cls, contains('selected:border-color-border'));
    });

    test('indicator recipe emits bg-primary token', () {
      final cls = radioIndicatorRecipe();
      expect(cls, contains('bg-primary'));
    });
  });

  // ---------------------------------------------------------------------------
  // Widget tests
  // ---------------------------------------------------------------------------

  testWidgets('Radio renders a WRadio widget', (tester) async {
    await tester.pumpWidget(
      wrap(MSRadio<String>(value: 'a', groupValue: 'a', onChanged: (_) {})),
    );
    expect(find.byType(WRadio<String>), findsOneWidget);
  });

  testWidgets('Radio reflects selected state when value == groupValue', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(MSRadio<String>(value: 'a', groupValue: 'a', onChanged: (_) {})),
    );
    final widget = tester.widget<WRadio<String>>(find.byType(WRadio<String>));
    expect(widget.value, equals(widget.groupValue));
  });

  testWidgets('Radio fires onChanged when tapped while not selected', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      wrap(
        MSRadio<String>(
          value: 'b',
          groupValue: 'a',
          onChanged: (v) => selected = v,
        ),
      ),
    );
    await tester.tap(find.byType(WRadio<String>));
    await tester.pump();
    expect(selected, equals('b'));
  });

  testWidgets('Radio preview renders without error', (tester) async {
    await tester.pumpWidget(wrap(const RadioPreview()));
    await tester.pump();
    expect(find.byType(RadioPreview), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // Keyboard focus ring
  // ---------------------------------------------------------------------------

  group('Radio keyboard focus', () {
    /// A `bg-primary` no palette default paints, so the ring has to come from
    /// the theme and not from the recipe's fallback.
    final theme = WindThemeData(
      aliases: const {'bg-primary': 'bg-emerald-700'},
    );

    /// The ring is an outline wind paints in a foreground DecoratedBox, so the
    /// resolved colour is read off the border rather than the className string.
    Finder ringOutline() => find.descendant(
      of: find.byType(MSRadio<String>),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.position == DecorationPosition.foreground &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).border != null,
      ),
    );

    Future<void> pumpRadio(
      WidgetTester tester, {
      String groupValue = 'b',
      bool disabled = false,
      String? className,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: theme,
            child: Scaffold(
              body: MSRadio<String>(
                value: 'a',
                groupValue: groupValue,
                onChanged: (_) {},
                disabled: disabled,
                className: className,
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

    test('the recipe carries a focus ring with its dark pair', () {
      final cls = radioShellRecipe();
      expect(cls, contains('focus:ring-2'));
      expect(cls, contains('focus:ring-primary-500'));
      expect(cls, contains('dark:focus:ring-primary-400'));
    });

    testWidgets('paints no ring while the radio is at rest', (tester) async {
      await pumpRadio(tester);

      expect(ringOutline(), findsNothing);
    });

    for (final entry in {'unselected': 'b', 'selected': 'a'}.entries) {
      testWidgets('Tab onto an ${entry.key} radio paints the primary ring', (
        tester,
      ) async {
        await pumpRadio(tester, groupValue: entry.value);

        final side = await tabToRing(tester);

        expect(side.width, 2);
        expect(side.color, theme.getColor('emerald', 700));
      });
    }

    testWidgets('a disabled radio is skipped by Tab and paints no ring', (
      tester,
    ) async {
      await pumpRadio(tester, disabled: true);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      expect(ringOutline(), findsNothing);
    });

    testWidgets('a ring named in the caller className wins', (tester) async {
      await pumpRadio(
        tester,
        className: 'focus:ring-red-500 dark:focus:ring-red-400',
      );

      final side = await tabToRing(tester);

      expect(side.color, theme.getColor('red', 500));
    });
  });

  // ---------------------------------------------------------------------------
  // Caller className append (WIND-1)
  // ---------------------------------------------------------------------------

  testWidgets(
    'Radio appends caller className onto shell and indicator recipes',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          MSRadio<String>(
            value: 'a',
            groupValue: 'a',
            onChanged: (_) {},
            className: 'mt-10',
            indicatorClassName: 'mb-10',
          ),
        ),
      );
      final widget = tester.widget<WRadio<String>>(find.byType(WRadio<String>));
      expect(widget.className, contains('rounded-full'));
      expect(widget.className, contains('mt-10'));
      expect(widget.indicatorClassName, contains('bg-primary'));
      expect(widget.indicatorClassName, contains('mb-10'));
    },
  );
}
