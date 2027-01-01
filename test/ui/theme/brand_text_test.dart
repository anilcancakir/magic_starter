import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The brand as text follows the brand as a fill: with a host `bg-primary` pair
/// and no `text-primary` alias, links and brand glyphs take the dark value in
/// dark mode.
const MaterialColor _brand = MaterialColor(0xFF1D4ED8, {
  500: Color(0xFF1D4ED8),
  600: Color(0xFF1D4ED8),
});

const Color _light = Color(0xFF1D4ED8);
const Color _dark = Color(0xFF93B4FF);

WindThemeData _theme(Brightness brightness, {Map<String, String>? extra}) {
  return WindThemeData(
    colors: {'primary': _brand},
    aliases: {
      ...MagicStarterTokens.defaultAliases,
      'bg-primary': 'bg-[#1D4ED8] dark:bg-[#93B4FF]',
      ...?extra,
    },
    brightness: brightness,
    syncWithSystem: false,
  );
}

Future<Color?> _colour(
  WidgetTester tester,
  WindThemeData theme,
  String className, {
  Set<String>? states,
}) async {
  Color? colour;
  await tester.pumpWidget(
    WindTheme(
      data: theme,
      child: Builder(
        builder: (context) {
          colour = WindParser.parse(className, context, states: states).color;

          return const SizedBox();
        },
      ),
    ),
  );

  return colour;
}

Future<void> _pump(
  WidgetTester tester,
  WindThemeData theme,
  Widget child, {
  double width = 390,
}) async {
  // The dialog's untranslated button keys are too wide for a phone here.
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    WindTheme(
      data: theme,
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

Color? _iconColour(WidgetTester tester, IconData icon) =>
    tester.widget<Icon>(find.byIcon(icon)).color;

Color? _textColour(WidgetTester tester, String text) {
  final RichText rich = tester.widget<RichText>(
    find.descendant(of: find.text(text), matching: find.byType(RichText)),
  );

  return rich.text.style?.color;
}

/// The colour the [text] of a rich paragraph is drawn in. Wind sets that of a
/// link on the span around its text.
Color? _spanColour(WidgetTester tester, String text) {
  Color? found;

  void walk(InlineSpan span, Color? inherited) {
    if (span is! TextSpan) return;

    final Color? colour = span.style?.color ?? inherited;
    if (span.text == text) found = colour;
    for (final InlineSpan child in span.children ?? const <InlineSpan>[]) {
      walk(child, colour);
    }
  }

  for (final RichText rich in tester.widgetList<RichText>(
    find.byType(RichText),
  )) {
    walk(rich.text, null);
  }

  return found;
}

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    setUpMagicStarterForTests();
  });

  group('MagicStarterTheme.fromWind', () {
    for (final (Brightness brightness, Color expected) in [
      (Brightness.light, _light),
      (Brightness.dark, _dark),
    ]) {
      testWidgets('every brand text takes the fill in ${brightness.name}', (
        tester,
      ) async {
        final theme = _theme(brightness);
        final derived = MagicStarterTheme.fromWind(theme);

        for (final (String name, String className) in [
          ('link', derived.form.linkClassName),
          ('brand', derived.navigation.brandClassName),
          ('avatar', derived.navigation.avatarTextClassName),
          ('register link', derived.auth.registrationLinkTextClassName),
        ]) {
          expect(
            await _colour(tester, theme, className),
            expected,
            reason: '$name: $className',
          );
        }

        for (final String className in [
          derived.navigation.activeItemClassName,
          derived.navigation.bottomNavActiveClassName,
        ]) {
          expect(
            await _colour(
              tester,
              theme,
              'text-fg-muted $className',
              states: {'active'},
            ),
            expected,
            reason: className,
          );
          expect(
            await _colour(tester, theme, 'text-fg-muted $className'),
            brightness == Brightness.dark
                ? const Color(0xFF9CA3AF)
                : const Color(0xFF6B7280),
            reason: 'at rest: $className',
          );
        }
      });
    }

    test('keeps the shipped strings for the default aliases', () {
      final derived = MagicStarterTheme.fromWind(
        WindThemeData(
          colors: {'primary': _brand},
          aliases: MagicStarterTokens.defaultAliases,
        ),
      );
      const stock = MagicStarterTheme();

      expect(derived.form.linkClassName, stock.form.linkClassName);
      expect(
        derived.navigation.bottomNavActiveClassName,
        stock.navigation.bottomNavActiveClassName,
      );
      expect(
        derived.navigation.activeItemClassName,
        stock.navigation.activeItemClassName,
      );
    });

    test('keeps the shipped strings for a host text-primary alias', () {
      final derived = MagicStarterTheme.fromWind(
        _theme(
          Brightness.light,
          extra: {'text-primary': 'text-[#000000] dark:text-[#ffffff]'},
        ),
      );
      const stock = MagicStarterTheme();

      expect(derived.form.linkClassName, stock.form.linkClassName);
    });
  });

  group('components paint the brand as text from the fill', () {
    testWidgets('upgrade nudge and dialog icons', (tester) async {
      await _pump(
        tester,
        _theme(Brightness.dark),
        const MSUpgradeNudge(message: 'Locked', requiredPlan: 'Pro'),
        width: 800,
      );
      expect(_iconColour(tester, Icons.lock_outline), _dark);

      await _pump(
        tester,
        _theme(Brightness.dark),
        MSUpgradeDialog(
          message: 'Locked',
          requiredPlan: 'Pro',
          onUpgrade: () {},
          onDismiss: () {},
        ),
        width: 800,
      );
      expect(_iconColour(tester, Icons.lock_outline), _dark);
    });

    testWidgets('update banner icon', (tester) async {
      await _pump(
        tester,
        _theme(Brightness.dark),
        MSUpdateBanner(
          message: 'Update',
          actionLabel: 'Get it',
          onAction: () {},
          dismissLabel: 'Later',
          onDismiss: () {},
        ),
      );

      expect(_iconColour(tester, Icons.system_update_alt), _dark);
    });

    testWidgets('header action glyph', (tester) async {
      await _pump(
        tester,
        _theme(Brightness.dark),
        MSHeaderAction(icon: Icons.add, label: 'Add', onPressed: () {}),
      );

      expect(_iconColour(tester, Icons.add), _dark);
    });

    testWidgets('a link in a help article', (tester) async {
      await _pump(
        tester,
        _theme(Brightness.dark),
        const MagicStarterSupportArticleBody('[Plans](https://example.com)'),
      );

      expect(_spanColour(tester, 'Plans'), _dark);
    });

    testWidgets(
      'a host text-primary alias reaches what has shades of its own',
      (tester) async {
        final theme = _theme(
          Brightness.dark,
          extra: {'text-primary': 'text-[#000000] dark:text-[#ffffff]'},
        );

        await _pump(
          tester,
          theme,
          const MagicStarterSupportArticleBody('[Plans](https://example.com)'),
        );
        expect(_spanColour(tester, 'Plans'), const Color(0xFFFFFFFF));

        await _pump(tester, theme, const MSSpinner());
        expect(
          tester.widget<Icon>(find.byType(Icon)).color,
          const Color(0xFFFFFFFF),
        );
      },
    );

    testWidgets('the spinner, and a caller className still wins on it', (
      tester,
    ) async {
      await _pump(tester, _theme(Brightness.dark), const MSSpinner());
      expect(tester.widget<Icon>(find.byType(Icon)).color, _dark);

      await _pump(
        tester,
        _theme(Brightness.dark),
        const MSSpinner(className: 'text-[#00ff00]'),
      );
      expect(
        tester.widget<Icon>(find.byType(Icon)).color,
        const Color(0xFF00FF00),
      );
    });

    testWidgets('a caller className still wins on the header action', (
      tester,
    ) async {
      await _pump(
        tester,
        _theme(Brightness.dark),
        MSHeaderAction(
          icon: Icons.add,
          label: 'Add',
          onPressed: () {},
          className: 'text-[#00ff00]',
        ),
      );

      expect(_iconColour(tester, Icons.add), const Color(0xFF00FF00));
    });

    testWidgets('neutral toast action label', (tester) async {
      await _pump(
        tester,
        _theme(Brightness.dark),
        MSToast(message: 'Moved', actionLabel: 'Undo', onAction: () {}),
      );

      expect(_textColour(tester, 'Undo'), _dark);
    });
  });
}
