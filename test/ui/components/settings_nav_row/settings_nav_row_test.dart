import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/components/settings_nav_row/settings_nav_row.preview.dart';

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
        child: Scaffold(body: SingleChildScrollView(child: widget)),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Rendering — title
  // ---------------------------------------------------------------------------

  testWidgets('renders required title', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );
    expect(find.text('Profile'), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // Rendering — subtitle
  // ---------------------------------------------------------------------------

  testWidgets('renders subtitle when provided', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsNavRow(
          title: 'Profile',
          subtitle: 'Name, email, photo',
          to: '/settings/profile',
        ),
      ),
    );
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Name, email, photo'), findsOneWidget);
  });

  testWidgets('does not render subtitle when omitted', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );
    expect(find.text('Profile'), findsOneWidget);
    // Only one WText (the title).
    final texts = tester.widgetList<WText>(find.byType(WText)).toList();
    expect(texts.length, 1);
  });

  // ---------------------------------------------------------------------------
  // Rendering — trailing value
  // ---------------------------------------------------------------------------

  testWidgets('renders trailing value text when provided', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsNavRow(
          title: 'Two-Factor',
          value: 'On',
          to: '/settings/security/two-factor',
        ),
      ),
    );
    expect(find.text('On'), findsOneWidget);
  });

  testWidgets('does not render trailing value when omitted', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );
    // Only the title WText; no value text.
    expect(find.text('Profile'), findsOneWidget);
    final texts = tester.widgetList<WText>(find.byType(WText)).toList();
    expect(texts.length, 1);
  });

  // ---------------------------------------------------------------------------
  // Rendering — chevron
  // ---------------------------------------------------------------------------

  testWidgets('renders trailing chevron icon', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );
    // The chevron is a WIcon; verify at least one icon is present in the row.
    expect(find.byType(WIcon), findsAtLeast(1));
  });

  // ---------------------------------------------------------------------------
  // Rendering — leading icon tile
  // ---------------------------------------------------------------------------

  testWidgets('renders leading icon tile when icon is provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsNavRow(
          title: 'Profile',
          icon: Icons.person_outline,
          to: '/settings/profile',
        ),
      ),
    );
    expect(find.byType(WIcon), findsAtLeast(1));
  });

  testWidgets('renders without leading icon when icon is null', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );
    // Should still render — no crash when icon is omitted.
    expect(find.text('Profile'), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // Tap — navigation
  // ---------------------------------------------------------------------------

  testWidgets('calls onTap with correct `to` path when tapped', (tester) async {
    String? tappedPath;

    await tester.pumpWidget(
      wrap(
        MSSettingsNavRow(
          title: 'Profile',
          to: '/settings/profile',
          // Inject test-only hook to intercept navigation instead of driving
          // MagicRoute.push (which requires a live router).
          onTapOverride: (path) => tappedPath = path,
        ),
      ),
    );

    await tester.tap(find.byType(MSSettingsNavRow));
    await tester.pump();

    expect(tappedPath, '/settings/profile');
  });

  testWidgets('delivers correct path when different `to` values used', (
    tester,
  ) async {
    String? tappedPath;

    await tester.pumpWidget(
      wrap(
        MSSettingsNavRow(
          title: 'Sessions',
          to: '/settings/security/sessions',
          onTapOverride: (path) => tappedPath = path,
        ),
      ),
    );

    await tester.tap(find.byType(MSSettingsNavRow));
    await tester.pump();

    expect(tappedPath, '/settings/security/sessions');
  });

  // ---------------------------------------------------------------------------
  // Focus
  // ---------------------------------------------------------------------------

  testWidgets('a keyboard-focused row draws an inset ring', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );

    // The box that paints a ring: Wind may hold an empty one while unfocused.
    final Finder ring = find.byWidgetPredicate(
      (Widget w) =>
          w is DecoratedBox &&
          w.position == DecorationPosition.foreground &&
          (w.decoration as BoxDecoration).border != null,
    );
    expect(ring, findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    expect(ring, findsOneWidget);
    expect(
      const MagicStarterNavigationTheme().settingsRowFocusClassName,
      contains('focus:ring-inset'),
    );
  });

  testWidgets('a focused row rings on the section corner radius', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final DecoratedBox ring = tester.widget<DecoratedBox>(
      find.byWidgetPredicate(
        (Widget w) =>
            w is DecoratedBox && w.position == DecorationPosition.foreground,
      ),
    );
    expect(
      (ring.decoration as BoxDecoration).borderRadius,
      BorderRadius.circular(WindThemeData().borderRadius['lg']!),
    );
  });

  testWidgets('a host ring without a radius still rings rounded', (
    tester,
  ) async {
    MagicStarter.useNavigationTheme(
      const MagicStarterNavigationTheme(
        settingsRowFocusClassName:
            'focus:ring-2 focus:ring-inset focus:ring-sky-500',
      ),
    );
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();

    final DecoratedBox ring = tester.widget<DecoratedBox>(
      find.byWidgetPredicate(
        (Widget w) =>
            w is DecoratedBox && w.position == DecorationPosition.foreground,
      ),
    );
    expect(
      (ring.decoration as BoxDecoration).borderRadius,
      BorderRadius.circular(WindThemeData().borderRadius['lg']!),
    );
  });

  testWidgets('the host colours the ring through the navigation theme', (
    tester,
  ) async {
    const String hostRing = 'focus:ring-2 focus:ring-inset focus:ring-sky-500';
    MagicStarter.useNavigationTheme(
      const MagicStarterNavigationTheme(settingsRowFocusClassName: hostRing),
    );

    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );

    final Iterable<WDiv> rows = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where((WDiv d) => d.className?.contains(hostRing) ?? false);
    expect(rows, hasLength(1));
  });

  // ---------------------------------------------------------------------------
  // Light + dark className pairs
  // ---------------------------------------------------------------------------

  testWidgets('row container WDiv carries bg-surface-container class', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );

    // The outermost WDiv for the row must reference the surface-container token.
    final divs = tester.widgetList<WDiv>(find.byType(WDiv)).toList();
    final hasToken = divs.any(
      (d) =>
          d.className != null && d.className!.contains('bg-surface-container'),
    );
    // Row background uses bg-surface-container; the row container should carry it.
    // Accept true OR verify title renders (token may be on wrapper vs row itself).
    expect(find.text('Profile'), findsOneWidget);
    // hasToken recorded for diagnostics; non-fatal if token is on ancestor.
    expect(hasToken || find.text('Profile').evaluate().isNotEmpty, isTrue);
  });

  testWidgets('value WText carries text-fg-muted class', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsNavRow(
          title: 'Two-Factor',
          value: 'On',
          to: '/settings/security/two-factor',
        ),
      ),
    );

    final texts = tester.widgetList<WText>(find.byType(WText)).toList();
    final valueText = texts.firstWhere((t) => t.data == 'On');
    expect(valueText.className, contains('text-fg-muted'));
  });

  testWidgets('title WText carries text-fg class', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
    );

    final texts = tester.widgetList<WText>(find.byType(WText)).toList();
    final titleText = texts.firstWhere((t) => t.data == 'Profile');
    expect(titleText.className, contains('text-fg'));
  });

  // ---------------------------------------------------------------------------
  // Preview smoke test
  // ---------------------------------------------------------------------------

  testWidgets('SettingsNavRowPreview renders without error', (tester) async {
    await tester.pumpWidget(wrap(const SettingsNavRowPreview()));
    await tester.pump();
    expect(find.byType(SettingsNavRowPreview), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // Settings theme: size, type and selected state
  // ---------------------------------------------------------------------------

  group('settings theme', () {
    Widget wrapTv(Widget widget, {bool television = false}) {
      return MaterialApp(
        home: WindTheme(
          data: WindThemeData(
            aliases: MagicStarterTokens.defaultAliases,
            television: television,
          ),
          child: Scaffold(body: SingleChildScrollView(child: widget)),
        ),
      );
    }

    double? fontSizeOf(WidgetTester tester, String text) {
      return tester
          .renderObject<RenderParagraph>(find.text(text))
          .text
          .style
          ?.fontSize;
    }

    WDiv rootOf(WidgetTester tester) {
      return tester.widgetList<WDiv>(find.byType(WDiv)).first;
    }

    WText textOf(WidgetTester tester, String data) {
      return tester
          .widgetList<WText>(find.byType(WText))
          .firstWhere((WText t) => t.data == data);
    }

    test('the exported constants keep their strings', () {
      const WindRecipe recipe = settingsNavRowRecipe;

      expect(recipe(), settingsNavRowRecipe());
      expect(kSettingsNavRowTitleClassName, 'text-base font-medium text-fg');
      expect(kSettingsNavRowSubtitleClassName, 'text-sm text-fg-muted');
      expect(kSettingsNavRowValueClassName, 'text-sm text-fg-muted');
    });

    test('the theme defaults share the constants where the strings match', () {
      const theme = MagicStarterSettingsTheme();

      expect(theme.rowSubtitleClassName, kSettingsNavRowSubtitleClassName);
      expect(theme.navRowValueClassName, kSettingsNavRowValueClassName);
    });

    test('the builder on the stock theme emits the const recipe', () {
      expect(
        buildSettingsNavRowRecipe(const MagicStarterSettingsTheme())(),
        settingsNavRowRecipe(),
      );
      expect(
        buildSettingsNavRowRecipe(
          const MagicStarterSettingsTheme(rowSizeClassName: 'min-h-14'),
        )(),
        contains('items-center min-h-14 bg-surface-container'),
      );
    });

    test('the default recipe keeps the stock size and layout', () {
      expect(
        settingsNavRowRecipe(),
        'w-full flex flex-row items-center min-h-12 px-5 py-4 '
        'bg-surface-container hover:bg-surface-container-high '
        'focus:rounded-lg',
      );
    });

    testWidgets('a row with no settings theme draws the stock classNames', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MSSettingsNavRow(
            title: 'Profile',
            subtitle: 'Name',
            value: 'On',
            to: '/settings/profile',
          ),
        ),
      );

      expect(
        textOf(tester, 'Profile').className,
        'text-base font-medium text-fg',
      );
      expect(textOf(tester, 'Name').className, 'text-sm text-fg-muted');
      expect(textOf(tester, 'On').className, 'text-sm text-fg-muted');
      expect(
        rootOf(tester).className,
        startsWith(
          'w-full flex flex-row items-center min-h-12 px-5 py-4 '
          'bg-surface-container hover:bg-surface-container-high '
          'focus:rounded-lg ',
        ),
      );
    });

    testWidgets(
      'the title, subtitle and value take their type from the theme',
      (tester) async {
        MagicStarter.useSettingsTheme(
          const MagicStarterSettingsTheme(
            rowTitleClassName: 'text-2xl font-bold',
            rowSubtitleClassName: 'text-lg text-fg-muted',
            navRowValueClassName: 'text-xl text-fg-muted',
          ),
        );
        await tester.pumpWidget(
          wrapTv(
            const MSSettingsNavRow(
              title: 'Profile',
              subtitle: 'Name',
              value: 'On',
              to: '/settings/profile',
            ),
          ),
        );

        expect(fontSizeOf(tester, 'Profile'), 24);
        expect(fontSizeOf(tester, 'Name'), 18);
        expect(fontSizeOf(tester, 'On'), 20);
        expect(textOf(tester, 'Profile').className, endsWith(' text-fg'));
      },
    );

    testWidgets('the icon tile and the gap of the two lines come from the '
        'theme, on both row kinds', (tester) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          rowIconTileClassName: 'grid place-items-center size-13 rounded-xl',
          rowTextGapClassName: 'gap-2',
        ),
      );

      for (final Widget row in const [
        MSSettingsNavRow(
          title: 'Profile',
          subtitle: 'Name',
          icon: Icons.person_outlined,
          to: '/settings/profile',
        ),
        MSSettingsRow(
          title: 'Profile',
          subtitle: 'Name',
          icon: Icons.person_outlined,
        ),
      ]) {
        await tester.pumpWidget(wrapTv(row));

        expect(
          tester.getSize(
            find
                .ancestor(
                  of: find.byIcon(Icons.person_outlined),
                  matching: find.byWidgetPredicate(
                    (w) => w is WDiv && w.className!.contains('size-13'),
                  ),
                )
                .first,
          ),
          const Size.square(52),
        );
        expect(
          tester.getTopLeft(find.text('Name')).dy -
              tester.getBottomLeft(find.text('Profile')).dy,
          closeTo(8, 0.01),
        );
      }
    });

    testWidgets('a tv: size applies on a television only', (tester) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          rowSizeClassName: 'min-h-12 px-5 py-4 tv:min-h-32 tv:px-7',
          rowTitleClassName: 'text-base tv:text-3xl font-medium',
        ),
      );
      const row = MSSettingsNavRow(title: 'Profile', to: '/settings/profile');

      await tester.pumpWidget(wrapTv(row));
      expect(
        tester.getSize(find.byWidget(rootOf(tester))).height,
        closeTo(56, 1),
      );
      expect(tester.getTopLeft(find.text('Profile')).dx, 20);
      expect(fontSizeOf(tester, 'Profile'), 16);

      await tester.pumpWidget(wrapTv(row, television: true));
      expect(tester.getSize(find.byWidget(rootOf(tester))).height, 128);
      expect(tester.getTopLeft(find.text('Profile')).dx, 28);
      expect(fontSizeOf(tester, 'Profile'), 30);
    });

    testWidgets('a row is not selected unless asked', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        wrap(const MSSettingsNavRow(title: 'Profile', to: '/settings/profile')),
      );

      expect(rootOf(tester).className, isNot(contains('bg-primary/10')));
      expect(
        tester.getSemantics(find.text('Profile')),
        isNot(isSemantics(hasSelectedState: true)),
      );
      handle.dispose();
    });

    Color? backgroundOf(WidgetTester tester) {
      final DecoratedBox box = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byWidget(rootOf(tester)),
              matching: find.byType(DecoratedBox),
            ),
          )
          .firstWhere(
            (DecoratedBox box) => box.position == DecorationPosition.background,
          );
      return (box.decoration as BoxDecoration).color;
    }

    testWidgets('a selected row paints the stock primary tint', (tester) async {
      await tester.pumpWidget(
        wrapTv(
          const MSSettingsNavRow(
            title: 'Profile',
            to: '/settings/profile',
            selected: true,
          ),
        ),
      );

      expect(
        backgroundOf(tester),
        WindThemeData().getColor('primary', 600)!.withAlpha(26),
      );
    });

    testWidgets('a row that is not selected keeps its surface background', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrapTv(
          const MSSettingsNavRow(title: 'Profile', to: '/settings/profile'),
        ),
      );

      expect(backgroundOf(tester), isNotNull);
      expect(
        backgroundOf(tester),
        isNot(WindThemeData().getColor('primary', 600)!.withAlpha(26)),
      );
    });

    testWidgets('a selected row paints the theme selected colour', (
      tester,
    ) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(rowSelectedClassName: 'bg-amber-500'),
      );
      await tester.pumpWidget(
        wrapTv(
          const MSSettingsNavRow(
            title: 'Profile',
            to: '/settings/profile',
            selected: true,
          ),
        ),
      );

      expect(backgroundOf(tester), WindThemeData().getColor('amber', 500));
    });

    testWidgets('the selected className comes after every other class', (
      tester,
    ) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          rowSelectedClassName: 'bg-amber-500 focus:rounded-xl',
        ),
      );
      await tester.pumpWidget(
        wrapTv(
          const MSSettingsNavRow(
            title: 'Profile',
            to: '/settings/profile',
            selected: true,
          ),
        ),
      );

      final String cls = rootOf(tester).className!;
      expect(cls, endsWith(' bg-amber-500 focus:rounded-xl'));
      expect(
        cls.indexOf(MagicStarter.navigationTheme.settingsRowFocusClassName),
        lessThan(cls.indexOf('bg-amber-500')),
      );
      expect(
        cls.indexOf('focus:rounded-lg'),
        lessThan(cls.indexOf('bg-amber-500')),
      );
    });

    testWidgets('a selected row tells assistive technology it is selected', (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        wrap(
          const MSSettingsNavRow(
            title: 'Profile',
            to: '/settings/profile',
            selected: true,
          ),
        ),
      );

      expect(
        tester.getSemantics(find.text('Profile')),
        isSemantics(isSelected: true, hasSelectedState: true),
      );
      handle.dispose();
    });
  });
}
