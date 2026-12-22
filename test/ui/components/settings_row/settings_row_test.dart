import 'package:material_ui/material_ui.dart' show Icons, MaterialApp, Scaffold;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/src/ui/components/settings_row/settings_row.preview.dart';
import 'package:magic_starter/magic_starter.dart';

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

  // The stock alias map by default, so `text-fg` resolves the way it does in an
  // app; a host passes its own map to define `text-destructive`.
  Widget wrapWithAliases(
    Widget widget, {
    Map<String, String> aliases = MagicStarterTokens.defaultAliases,
  }) {
    return MaterialApp(
      home: WindTheme(
        data: WindThemeData(aliases: aliases),
        child: Scaffold(body: widget),
      ),
    );
  }

  Color? paintedColour(WidgetTester tester, String text) {
    return tester
        .renderObject<RenderParagraph>(find.text(text))
        .text
        .style
        ?.color;
  }

  // ---------------------------------------------------------------------------
  // Recipe variant-class assertions
  // ---------------------------------------------------------------------------

  group('settings row recipe', () {
    test('default tone emits text-fg token for title', () {
      final cls = settingsRowRecipe(
        variants: {kSettingsRowToneAxis: SettingsRowTone.defaultTone.name},
      );
      expect(cls, contains('text-fg'));
    });

    test('destructive tone keeps the base layout and no default colour', () {
      final cls = settingsRowRecipe(
        variants: {kSettingsRowToneAxis: SettingsRowTone.destructive.name},
      );
      expect(cls, contains('min-h-12'));
      expect(cls, isNot(contains('text-fg')));
    });

    testWidgets('a keyboard-focused tappable row draws an inset ring', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(MSSettingsRow(title: 'Language', onTap: () {})),
      );

      // The box that paints a ring: Wind may hold an empty one while
      // unfocused.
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
    });

    testWidgets('a focused tappable row rings on the section corner radius', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(MSSettingsRow(title: 'Language', onTap: () {})),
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
        wrap(MSSettingsRow(title: 'Language', onTap: () {})),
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

    testWidgets('a row without onTap takes no focus classes and no focus', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Version')));

      final String focusClasses =
          MagicStarter.navigationTheme.settingsRowFocusClassName;
      final Iterable<WDiv> ringed = tester
          .widgetList<WDiv>(find.byType(WDiv))
          .where((WDiv d) => d.className?.contains(focusClasses) ?? false);
      expect(ringed, isEmpty);
      expect(
        tester
            .widgetList<WDiv>(find.byType(WDiv))
            .where((WDiv d) => d.className?.contains('focus:') ?? false),
        isEmpty,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is DecoratedBox && w.position == DecorationPosition.foreground,
        ),
        findsNothing,
      );
    });

    test('default variant emits default tone when nothing passed', () {
      final cls = settingsRowRecipe();
      expect(cls, contains('text-fg'));
    });

    test('emission order: base precedes tone-variant classes', () {
      final cls = settingsRowRecipe(
        variants: {kSettingsRowToneAxis: SettingsRowTone.defaultTone.name},
      );
      final baseIdx = cls.indexOf('min-h-12');
      final variantIdx = cls.indexOf('text-fg');
      expect(baseIdx, lessThan(variantIdx));
    });
  });

  // ---------------------------------------------------------------------------
  // Widget tests
  // ---------------------------------------------------------------------------

  testWidgets('SettingsRow renders title text', (tester) async {
    await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Notifications')));
    expect(find.text('Notifications'), findsOneWidget);
  });

  testWidgets('SettingsRow leading icon is optional — absent by default', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Profile')));
    // WIcon should not be present when no icon is given.
    expect(find.byType(WIcon), findsNothing);
  });

  testWidgets('SettingsRow renders leading icon tile when icon is provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSSettingsRow(title: 'Profile', icon: Icons.person_outline)),
    );
    expect(find.byType(WIcon), findsOneWidget);
  });

  testWidgets('SettingsRow renders subtitle when provided', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsRow(
          title: 'Profile',
          subtitle: 'Edit your name and email',
        ),
      ),
    );
    expect(find.text('Edit your name and email'), findsOneWidget);
  });

  testWidgets('SettingsRow subtitle is absent when not provided', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Profile')));
    // Only one text widget (the title).
    expect(find.byType(WText), findsOneWidget);
  });

  testWidgets('SettingsRow renders trailing slot widget', (tester) async {
    const trailingKey = Key('trailing-widget');
    await tester.pumpWidget(
      wrap(
        const MSSettingsRow(
          title: 'Dark Mode',
          trailing: SizedBox(key: trailingKey, width: 40, height: 24),
        ),
      ),
    );
    expect(find.byKey(trailingKey), findsOneWidget);
  });

  testWidgets('SettingsRow onTap fires when row is tapped', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      wrap(MSSettingsRow(title: 'Profile', onTap: () => tapped = true)),
    );
    // Tap via the title text that the WAnchor wraps.
    await tester.tap(find.text('Profile'));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('SettingsRow is not tappable when onTap is null', (tester) async {
    await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Profile')));
    // WAnchor should not be present when onTap is null.
    expect(find.byType(WAnchor), findsNothing);
  });

  testWidgets('SettingsRow default tone title uses text-fg className', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Appearance')));
    final titleTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.data == 'Appearance');
    expect(titleTexts, isNotEmpty);
    expect(titleTexts.first.className, contains('text-fg'));
  });

  testWidgets('SettingsRow default tone title paints the text-fg colour', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithAliases(const MSSettingsRow(title: 'Appearance')),
    );

    expect(
      paintedColour(tester, 'Appearance'),
      WindThemeData().getColor('gray', 900),
    );
  });

  testWidgets(
    'SettingsRow destructive title paints red under the stock aliases',
    (tester) async {
      await tester.pumpWidget(
        wrapWithAliases(
          const MSSettingsRow(
            title: 'Delete Account',
            tone: SettingsRowTone.destructive,
          ),
        ),
      );

      expect(
        paintedColour(tester, 'Delete Account'),
        WindThemeData().getColor('red', 600),
      );
    },
  );

  testWidgets('SettingsRow destructive title follows a host text-destructive', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithAliases(
        const MSSettingsRow(
          title: 'Delete Account',
          tone: SettingsRowTone.destructive,
        ),
        aliases: {
          ...MagicStarterTokens.defaultAliases,
          'text-destructive': 'text-[#DF202E] dark:text-[#FF645F]',
        },
      ),
    );

    expect(paintedColour(tester, 'Delete Account'), const Color(0xFFDF202E));
  });

  testWidgets('SettingsRow row container has min-h-12 className', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Sessions')));
    // The root WDiv should carry a 44pt+ minimum height (min-h-12 = 48px).
    final divs = tester.widgetList<WDiv>(find.byType(WDiv));
    final hasMinHeight = divs.any(
      (d) => d.className != null && d.className!.contains('min-h-12'),
    );
    expect(hasMinHeight, isTrue);
  });

  testWidgets('SettingsRow has no internal divider', (tester) async {
    // The row must not render a border-b or border-t divider — the section owns
    // dividers.
    await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Profile')));
    final divs = tester.widgetList<WDiv>(find.byType(WDiv));
    final hasDividerClass = divs.any(
      (d) => d.className != null && d.className!.contains('border-b'),
    );
    expect(hasDividerClass, isFalse);
  });

  testWidgets('SettingsRow light+dark preview renders without error', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const SettingsRowPreview()));
    await tester.pump();
    expect(find.byType(SettingsRowPreview), findsOneWidget);
  });

  testWidgets('SettingsRowPreview paints its hairlines', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WindTheme(
          data: WindThemeData(
            aliases: const {'border-color-border-subtle': 'border-[#123456]'},
          ),
          child: const Scaffold(
            body: SingleChildScrollView(child: SettingsRowPreview()),
          ),
        ),
      ),
    );

    final Iterable<Color> hairlines = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((DecoratedBox box) => box.decoration)
        .whereType<BoxDecoration>()
        .map((BoxDecoration decoration) => decoration.border?.top)
        .nonNulls
        .map((BorderSide side) => side.color);
    expect(hairlines, <Color>[
      const Color(0xFF123456),
      const Color(0xFF123456),
    ]);
  });

  testWidgets('SettingsRowPreview renders both tone variants', (tester) async {
    await tester.pumpWidget(wrap(const SettingsRowPreview()));
    await tester.pump();
    // Preview must show at least one title text per tone.
    expect(find.byType(WText), findsWidgets);
  });

  // ---------------------------------------------------------------------------
  // Settings theme: size, type and selected state
  // ---------------------------------------------------------------------------

  group('SettingsRow settings theme', () {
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

    test('the default recipe keeps the stock size and layout', () {
      expect(
        settingsRowRecipe(),
        'min-h-12 px-5 py-4 flex flex-row items-center gap-3 text-fg',
      );
    });

    test('the const recipe is still a const WindRecipe', () {
      const WindRecipe recipe = settingsRowRecipe;

      expect(recipe(), startsWith('min-h-12 px-5 py-4 flex'));
    });

    test('the builder on the stock theme emits the const recipe', () {
      const stock = MagicStarterSettingsTheme();

      expect(buildSettingsRowRecipe(stock)(), settingsRowRecipe());
      expect(
        buildSettingsRowRecipe(stock)(
          variants: {kSettingsRowToneAxis: SettingsRowTone.destructive.name},
        ),
        settingsRowRecipe(
          variants: {kSettingsRowToneAxis: SettingsRowTone.destructive.name},
        ),
      );
    });

    test('the recipe takes its size from the theme', () {
      final String cls = buildSettingsRowRecipe(
        const MagicStarterSettingsTheme(
          rowSizeClassName: 'min-h-14 px-6 tv:min-h-[68px] tv:px-7',
        ),
      )();

      expect(cls, startsWith('min-h-14 px-6 tv:min-h-[68px] tv:px-7 flex'));
      expect(cls, isNot(contains('min-h-12')));
    });

    testWidgets('a row with no settings theme draws the stock classNames', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const MSSettingsRow(title: 'Language', subtitle: 'English')),
      );

      expect(
        rootOf(tester).className,
        'min-h-12 px-5 py-4 flex flex-row items-center gap-3 text-fg',
      );
      expect(
        tester
            .widgetList<WText>(find.byType(WText))
            .firstWhere((WText t) => t.data == 'Language')
            .className,
        'text-base font-medium text-fg',
      );
      expect(
        tester
            .widgetList<WText>(find.byType(WText))
            .firstWhere((WText t) => t.data == 'English')
            .className,
        'text-sm text-fg-muted',
      );
    });

    testWidgets('the title and subtitle take their type from the theme', (
      tester,
    ) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          rowTitleClassName: 'text-2xl font-bold',
          rowSubtitleClassName: 'text-lg text-fg-muted',
        ),
      );
      await tester.pumpWidget(
        wrapTv(const MSSettingsRow(title: 'Language', subtitle: 'English')),
      );

      expect(fontSizeOf(tester, 'Language'), 24);
      expect(fontSizeOf(tester, 'English'), 18);
    });

    testWidgets('a destructive title keeps its tone beside a themed type', (
      tester,
    ) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(rowTitleClassName: 'text-2xl'),
      );
      await tester.pumpWidget(
        wrapTv(
          const MSSettingsRow(
            title: 'Delete',
            tone: SettingsRowTone.destructive,
          ),
        ),
      );

      expect(fontSizeOf(tester, 'Delete'), 24);
      expect(
        paintedColour(tester, 'Delete'),
        WindThemeData().getColor('red', 600),
      );
    });

    testWidgets('the row height comes from the theme', (tester) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(rowSizeClassName: 'min-h-24 px-5'),
      );
      await tester.pumpWidget(wrapTv(const MSSettingsRow(title: 'Language')));

      expect(tester.getSize(find.byWidget(rootOf(tester))).height, 96);
    });

    testWidgets('a tv: size applies on a television only', (tester) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          rowSizeClassName: 'min-h-12 px-5 py-4 tv:min-h-32 tv:px-7',
          rowTitleClassName: 'text-base tv:text-3xl font-medium',
        ),
      );

      await tester.pumpWidget(wrapTv(const MSSettingsRow(title: 'Language')));
      expect(
        tester.getSize(find.byWidget(rootOf(tester))).height,
        closeTo(56, 1),
      );
      expect(tester.getTopLeft(find.text('Language')).dx, 20);
      expect(fontSizeOf(tester, 'Language'), 16);

      await tester.pumpWidget(
        wrapTv(const MSSettingsRow(title: 'Language'), television: true),
      );
      expect(tester.getSize(find.byWidget(rootOf(tester))).height, 128);
      expect(tester.getTopLeft(find.text('Language')).dx, 28);
      expect(fontSizeOf(tester, 'Language'), 30);
    });

    testWidgets('a row is not selected unless asked', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(wrap(const MSSettingsRow(title: 'Language')));

      expect(rootOf(tester).className, isNot(contains('bg-primary/10')));
      expect(
        tester.getSemantics(find.text('Language')),
        isNot(isSemantics(hasSelectedState: true)),
      );
      handle.dispose();
    });

    Color? backgroundOf(WidgetTester tester) {
      return tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byWidget(rootOf(tester)),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((DecoratedBox box) => box.decoration)
          .whereType<BoxDecoration>()
          .map((BoxDecoration decoration) => decoration.color)
          .whereType<Color>()
          .firstOrNull;
    }

    testWidgets('a row that is not selected paints no background', (
      tester,
    ) async {
      await tester.pumpWidget(wrapTv(const MSSettingsRow(title: 'Language')));

      expect(backgroundOf(tester), isNull);
    });

    testWidgets('a selected row paints the stock primary tint', (tester) async {
      await tester.pumpWidget(
        wrapTv(const MSSettingsRow(title: 'Language', selected: true)),
      );

      expect(
        backgroundOf(tester),
        WindThemeData().getColor('primary', 600)!.withAlpha(26),
      );
    });

    testWidgets('a selected row paints the theme selected colour', (
      tester,
    ) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(rowSelectedClassName: 'bg-amber-500'),
      );
      await tester.pumpWidget(
        wrapTv(const MSSettingsRow(title: 'Language', selected: true)),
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
        wrapTv(MSSettingsRow(title: 'Language', selected: true, onTap: () {})),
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
        wrap(MSSettingsRow(title: 'Language', selected: true, onTap: () {})),
      );

      expect(
        tester.getSemantics(find.text('Language')),
        isSemantics(isSelected: true, hasSelectedState: true),
      );
      handle.dispose();
    });
  });
}
