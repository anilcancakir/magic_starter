import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/components/settings_section/settings_section.preview.dart';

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

  // -------------------------------------------------------------------------
  // Recipe assertions (pure unit tests — no widget pump required)
  // -------------------------------------------------------------------------

  group('SettingsSectionRecipe', () {
    test('container recipe emits bg-surface-container token', () {
      final cls = settingsSectionContainerRecipe();
      expect(cls, contains('bg-surface-container'));
    });

    test('container recipe emits rounded-lg token', () {
      final cls = settingsSectionContainerRecipe();
      expect(cls, contains('rounded-lg'));
    });

    test('container recipe emits border-color-border-subtle token', () {
      final cls = settingsSectionContainerRecipe();
      expect(cls, contains('border-color-border-subtle'));
    });

    test('container recipe emits overflow-hidden token', () {
      final cls = settingsSectionContainerRecipe();
      expect(cls, contains('overflow-hidden'));
    });

    test('caption recipe emits text-xs token', () {
      final cls = settingsSectionCaptionRecipe();
      expect(cls, contains('text-xs'));
    });

    test('caption recipe emits uppercase token', () {
      final cls = settingsSectionCaptionRecipe();
      expect(cls, contains('uppercase'));
    });

    test('caption recipe emits text-fg-muted token', () {
      final cls = settingsSectionCaptionRecipe();
      expect(cls, contains('text-fg-muted'));
    });

    test('divider recipe emits border-color-border-subtle token', () {
      final cls = settingsSectionDividerRecipe();
      expect(cls, contains('border-color-border-subtle'));
    });

    test(
      'emission order: base precedes variant classes in container recipe',
      () {
        final cls = settingsSectionContainerRecipe();
        final baseIdx = cls.indexOf('bg-surface-container');
        final roundedIdx = cls.indexOf('rounded-lg');
        expect(baseIdx, lessThan(roundedIdx));
      },
    );
  });

  // -------------------------------------------------------------------------
  // Widget tests
  // -------------------------------------------------------------------------

  testWidgets('SettingsSection renders a single child', (tester) async {
    await tester.pumpWidget(
      wrap(const MSSettingsSection(children: [Text('Row 1')])),
    );
    expect(find.text('Row 1'), findsOneWidget);
  });

  testWidgets('SettingsSection renders header caption when provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(header: 'Account', children: [Text('Row 1')]),
      ),
    );
    // Wind applies the `uppercase` CSS token at the style layer — the Flutter
    // RichText/Text widget receives the source string unchanged; find by the
    // original value rather than the CSS-transformed display string.
    final headerTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.data == 'Account')
        .toList();
    expect(headerTexts, isNotEmpty);
  });

  testWidgets('SettingsSection does not render header when omitted', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSSettingsSection(children: [Text('Row 1')])),
    );
    // No WText carrying the caption className should be present.
    final captionTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.className?.contains('uppercase') == true)
        .toList();
    expect(captionTexts, isEmpty);
  });

  testWidgets('SettingsSection renders footer caption when provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(
          footer: 'Manage your personal information.',
          children: [Text('Row 1')],
        ),
      ),
    );
    final footerTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.data == 'Manage your personal information.')
        .toList();
    expect(footerTexts, isNotEmpty);
  });

  testWidgets('SettingsSection renders N children', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(
          children: [Text('Row 1'), Text('Row 2'), Text('Row 3')],
        ),
      ),
    );
    expect(find.text('Row 1'), findsOneWidget);
    expect(find.text('Row 2'), findsOneWidget);
    expect(find.text('Row 3'), findsOneWidget);
  });

  testWidgets('SettingsSection inserts N-1 dividers between N children', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(
          children: [Text('Row 1'), Text('Row 2'), Text('Row 3')],
        ),
      ),
    );
    // 3 children => 2 dividers. Dividers carry `border-t border-color-border-subtle`
    // as their full className (the container carries more classes including it, so
    // we filter by the `border-t` token which is unique to divider WDivs).
    final dividers = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where((w) => w.className?.contains('border-t') == true)
        .toList();
    expect(dividers.length, equals(2));
  });

  testWidgets('SettingsSection with single child has no dividers', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSSettingsSection(children: [Text('Only row')])),
    );
    final dividers = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where((w) => w.className?.contains('border-t') == true)
        .toList();
    expect(dividers.length, equals(0));
  });

  testWidgets('SettingsSection container uses bg-surface-container className', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSSettingsSection(children: [Text('Row 1')])),
    );
    // The container WDiv should carry the bg-surface-container token.
    final containers = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where((w) => w.className?.contains('bg-surface-container') == true)
        .toList();
    expect(containers, isNotEmpty);
  });

  testWidgets('SettingsSection header WText carries uppercase token', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(header: 'Security', children: [Text('Row 1')]),
      ),
    );
    final headerTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.className?.contains('uppercase') == true)
        .toList();
    expect(headerTexts, isNotEmpty);
  });

  testWidgets('SettingsSection light+dark tokens present in container', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(
          header: 'Preferences',
          footer: 'Choose your preferences.',
          children: [Text('Row 1'), Text('Row 2')],
        ),
      ),
    );
    // Semantic alias tokens (bg-surface-container, text-fg-muted,
    // border-color-border-subtle) handle dark mode automatically — confirm
    // they appear in the widget tree.
    final containerDivs = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where((w) => w.className?.contains('bg-surface-container') == true)
        .toList();
    expect(containerDivs, isNotEmpty);

    final captionTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.className?.contains('text-fg-muted') == true)
        .toList();
    expect(captionTexts, isNotEmpty);
  });

  testWidgets('SettingsSectionPreview renders without error', (tester) async {
    await tester.pumpWidget(wrap(const SettingsSectionPreview()));
    await tester.pump();
    expect(find.byType(SettingsSectionPreview), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // Caller className append (WIND-1)
  // ---------------------------------------------------------------------------

  group('SettingsSection className append', () {
    testWidgets('container appends caller className onto the recipe base', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MSSettingsSection(
            containerClassName: 'mt-10',
            children: [Text('row')],
          ),
        ),
      );
      final containerDiv = tester
          .widgetList<WDiv>(find.byType(WDiv))
          .firstWhere((w) => w.className?.contains('mt-10') == true);
      expect(containerDiv.className, contains('rounded-lg'));
    });

    testWidgets('caption appends caller className onto the recipe base', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MSSettingsSection(
            header: 'Account',
            captionClassName: 'mt-10',
            children: [Text('row')],
          ),
        ),
      );
      final captionText = tester
          .widgetList<WText>(find.byType(WText))
          .firstWhere((w) => w.className?.contains('mt-10') == true);
      expect(captionText.className, contains('uppercase'));
    });
  });

  group('SettingsSection settings theme', () {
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

    double? captionSize(WidgetTester tester) {
      return tester
          .renderObject<RenderParagraph>(find.text('ACCOUNT'))
          .text
          .style
          ?.fontSize;
    }

    double? cardRadius(WidgetTester tester) {
      final Finder card = find.byWidgetPredicate(
        (Widget w) =>
            w is WDiv && (w.className?.contains('overflow-hidden') ?? false),
      );
      final Iterable<DecoratedBox> boxes = tester.widgetList<DecoratedBox>(
        find.descendant(of: card, matching: find.byType(DecoratedBox)),
      );
      final BoxDecoration decoration = boxes
          .map((DecoratedBox b) => b.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((BoxDecoration d) => d.borderRadius != null);
      return (decoration.borderRadius! as BorderRadius).topLeft.x;
    }

    test('the default recipes keep the stock radius and caption', () {
      expect(
        settingsSectionContainerRecipe(),
        'w-full bg-surface-container rounded-lg border '
        'border-color-border-subtle overflow-hidden flex flex-col',
      );
      expect(
        settingsSectionCaptionRecipe(),
        'text-xs font-medium uppercase tracking-wide text-fg-muted px-1',
      );
    });

    test('the recipes take the radius and the caption from the theme', () {
      const theme = MagicStarterSettingsTheme(
        sectionRadiusClassName: 'rounded-xl',
        sectionCaptionClassName: 'text-sm tv:text-xl',
      );

      expect(
        buildSettingsSectionContainerRecipe(theme)(),
        contains('bg-surface-container rounded-xl border'),
      );
      expect(buildSettingsSectionCaptionRecipe(theme)(), 'text-sm tv:text-xl');
    });

    test('the builders on the stock theme emit the stock recipes', () {
      const stock = MagicStarterSettingsTheme();

      expect(
        buildSettingsSectionContainerRecipe(stock)(className: 'mt-10'),
        settingsSectionContainerRecipe(className: 'mt-10'),
      );
      expect(
        buildSettingsSectionCaptionRecipe(stock)(className: 'mt-10'),
        settingsSectionCaptionRecipe(className: 'mt-10'),
      );
    });

    testWidgets('a section with no settings theme draws the stock classNames', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MSSettingsSection(header: 'Account', children: [Text('row')]),
        ),
      );

      expect(
        tester
            .widgetList<WText>(find.byType(WText))
            .firstWhere((WText t) => t.data == 'Account')
            .className,
        'text-xs font-medium uppercase tracking-wide text-fg-muted px-1',
      );
    });

    testWidgets('a footer is a sentence: its own class, not the header\'s '
        'capitals', (tester) async {
      const section = MSSettingsSection(
        header: 'Members',
        footer: 'Members can leave at any time.',
        children: [Text('row')],
      );
      String? classNameOf(String text) => tester
          .widgetList<WText>(find.byType(WText))
          .firstWhere((WText t) => t.data == text)
          .className;

      await tester.pumpWidget(wrap(section));
      expect(
        classNameOf('Members can leave at any time.'),
        'text-xs text-fg-muted px-1',
      );
      expect(classNameOf('Members'), contains('uppercase'));

      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          sectionFooterClassName: 'text-sm text-fg',
        ),
      );
      await tester.pumpWidget(wrap(const SizedBox()));
      await tester.pumpWidget(wrap(section));
      expect(classNameOf('Members can leave at any time.'), 'text-sm text-fg');
    });

    testWidgets('a tv: radius and caption size apply on a television only', (
      tester,
    ) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(
          sectionRadiusClassName: 'rounded-lg tv:rounded-xl',
          sectionCaptionClassName:
              'text-xs tv:text-2xl font-medium uppercase text-fg-muted px-1',
        ),
      );
      const section = MSSettingsSection(
        header: 'Account',
        children: [Text('row')],
      );

      await tester.pumpWidget(wrapTv(section));
      expect(captionSize(tester), 12);
      expect(cardRadius(tester), WindThemeData().borderRadius['lg']);

      await tester.pumpWidget(wrapTv(section, television: true));
      expect(captionSize(tester), 24);
      expect(cardRadius(tester), WindThemeData().borderRadius['xl']);
    });

    testWidgets('the per-call classNames still refine the themed ones', (
      tester,
    ) async {
      MagicStarter.useSettingsTheme(
        const MagicStarterSettingsTheme(sectionRadiusClassName: 'rounded-xl'),
      );
      await tester.pumpWidget(
        wrap(
          const MSSettingsSection(
            containerClassName: 'mt-10',
            children: [Text('row')],
          ),
        ),
      );

      final WDiv containerDiv = tester
          .widgetList<WDiv>(find.byType(WDiv))
          .firstWhere((WDiv w) => w.className?.contains('mt-10') == true);
      expect(containerDiv.className, contains('rounded-xl'));
      expect(containerDiv.className, endsWith(' mt-10'));
    });
  });

  testWidgets('the footer stands twice the header\'s gap off the card', (
    tester,
  ) async {
    const Key card = Key('row');
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(
          header: 'HEAD',
          footer: 'Foot note',
          children: [SizedBox(key: card, height: 40)],
        ),
      ),
    );

    Finder caption(String text) =>
        find.byWidgetPredicate((w) => w is WText && w.data == text);
    final Rect container = tester.getRect(
      find.ancestor(of: find.byKey(card), matching: find.byType(WDiv)).first,
    );
    final double headerGap =
        container.top - tester.getRect(caption('HEAD')).bottom;
    final double footerGap =
        tester.getRect(caption('Foot note')).top - container.bottom;

    expect(footerGap, closeTo(headerGap * 2, 1));

    MagicStarter.useSettingsTheme(
      const MagicStarterSettingsTheme(
        sectionGapClassName: 'gap-2',
        sectionFooterGapClassName: 'pt-0',
      ),
    );
    await tester.pumpWidget(
      wrap(
        const MSSettingsSection(
          key: Key('themed'),
          header: 'HEAD',
          footer: 'Foot note',
          children: [SizedBox(key: card, height: 40)],
        ),
      ),
    );
    final Rect themed = tester.getRect(
      find.ancestor(of: find.byKey(card), matching: find.byType(WDiv)).first,
    );

    expect(
      themed.top - tester.getRect(caption('HEAD')).bottom - headerGap,
      closeTo(2, 0.01),
      reason: 'gap-2 (8) in place of gap-1.5 (6)',
    );
    expect(
      tester.getRect(caption('Foot note')).top - themed.bottom - footerGap,
      closeTo(-4, 0.01),
      reason: 'the gap alone (8) in place of 6 + 6',
    );
  });
}
