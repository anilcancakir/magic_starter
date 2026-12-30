import 'dart:ui' as ui show TextDirection;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/src/facades/magic_starter.dart';
import 'package:magic_starter/src/configuration/magic_starter_theme.dart';
import 'package:magic_starter/src/magic_starter_manager.dart';
import 'package:magic_starter/src/ui/components/master_detail/master_detail.dart';
import 'package:magic_starter/src/ui/components/page_container/page_container.dart';
import 'package:magic_starter/src/ui/components/page_header/page_header.dart';
import 'package:magic_starter/src/ui/components/page_scaffold/page_scaffold.dart';
import 'package:magic_starter/src/ui/components/page_scaffold/page_scaffold.recipe.dart';
import 'package:magic_starter/src/ui/components/page_scaffold/page_scaffold.preview.dart';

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

  group('PageScaffoldRecipe', () {
    test('surface recipe emits w-full token', () {
      final cls = pageScaffoldSurfaceRecipe();
      expect(cls, contains('w-full'));
    });

    for (final (String name, String? canvas, Color ground) in [
      (
        'without bg-canvas the page paints bg-surface',
        null,
        const Color(0xFF112233),
      ),
      (
        'a transparent bg-canvas leaves the host backdrop bare',
        'bg-transparent',
        const Color(0x00000000),
      ),
      (
        'a bg-canvas fill replaces bg-surface',
        'bg-[#445566]',
        const Color(0xFF445566),
      ),
    ]) {
      testWidgets(name, (tester) async {
        late Color? painted;

        await tester.pumpWidget(
          WindTheme(
            data: WindThemeData(
              aliases: {'bg-surface': 'bg-[#112233]', 'bg-canvas': ?canvas},
            ),
            child: Builder(
              builder: (context) {
                painted = WindParser.parse(
                  pageScaffoldSurfaceRecipe(),
                  context,
                ).decoration?.color;

                return const SizedBox();
              },
            ),
          ),
        );

        expect(painted, ground);
      });
    }

    // The geometry itself now belongs to MSPageContainer and arrives from the
    // host; what stays asserted here is that the fallback the starter ships is
    // a COMPLETE page geometry. A consumer that configures nothing still has to
    // get a capped, edge-padded, vertically-rhythmic page.
    test('the default host geometry caps the page width', () {
      const cls = MagicStarterManager.defaultPageContainerClassName;
      expect(cls, contains('max-w-'));
    });

    test('the default host geometry emits horizontal edge margins', () {
      const cls = MagicStarterManager.defaultPageContainerClassName;
      expect(cls, contains('px-4'));
      expect(cls, contains('lg:px-8'));
    });

    // A page owns its own top offset: the app layout's content region is a bare
    // scroll view with no padding, so a geometry with no `pt-*` glued every
    // page header to the top edge of the viewport.
    test('the default host geometry emits the page top padding', () {
      const cls = MagicStarterManager.defaultPageContainerClassName;
      expect(cls, contains('pt-6'));
      expect(cls, contains('sm:pt-8'));
    });

    test('the default host geometry emits a bottom padding', () {
      const cls = MagicStarterManager.defaultPageContainerClassName;
      expect(cls, contains('pb-16'));
    });

    test('children area recipe emits mt-6 token', () {
      final cls = pageScaffoldChildrenAreaRecipe();
      expect(cls, contains('mt-6'));
    });

    test('children area recipe emits flex-col token', () {
      final cls = pageScaffoldChildrenAreaRecipe();
      expect(cls, contains('flex-col'));
    });

    test('children area recipe emits gap-6 token', () {
      final cls = pageScaffoldChildrenAreaRecipe();
      expect(cls, contains('gap-6'));
    });
  });

  // -------------------------------------------------------------------------
  // Widget tests
  // -------------------------------------------------------------------------

  testWidgets('PageScaffold renders title via PageHeader', (tester) async {
    await tester.pumpWidget(
      wrap(const MSPageScaffold(title: 'Profile', children: [])),
    );
    // PageHeader renders the title as a WText.
    final titleTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.data == 'Profile')
        .toList();
    expect(titleTexts, isNotEmpty);
  });

  testWidgets('PageScaffold renders icon-only back via PageHeader', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSPageScaffold(
          title: 'Profile',
          backLabel: 'Settings',
          backFallback: '/settings',
          children: [],
        ),
      ),
    );
    // Icon-only back: chevron renders, parent label text is NOT shown.
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('PageScaffold renders no back when backLabel is null', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSPageScaffold(title: 'Settings', children: [])),
    );
    expect(find.byIcon(Icons.chevron_left), findsNothing);
  });

  testWidgets('PageScaffold renders child widgets', (tester) async {
    await tester.pumpWidget(
      wrap(
        const MSPageScaffold(
          title: 'Profile',
          children: [Text('Section 1'), Text('Section 2')],
        ),
      ),
    );
    expect(find.text('Section 1'), findsOneWidget);
    expect(find.text('Section 2'), findsOneWidget);
  });

  testWidgets('PageScaffold children area uses gap-6 column className', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSPageScaffold(title: 'Profile', children: [Text('Child')])),
    );
    // The children-area WDiv must carry `gap-6` and `flex-col`.
    final childArea = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where(
          (w) =>
              w.className?.contains('gap-6') == true &&
              w.className?.contains('flex-col') == true,
        )
        .toList();
    expect(childArea, isNotEmpty);
  });

  testWidgets('PageScaffold outer container has the default cap and mx-auto', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSPageScaffold(title: 'Profile', children: [])),
    );
    // The centered constrained column WDiv must carry both tokens.
    final constrainedDivs = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where(
          (w) =>
              w.className?.contains(
                    MagicStarterManager.defaultPageContainerClassName,
                  ) ==
                  true &&
              w.className?.contains('mx-auto') == true,
        )
        .toList();
    expect(constrainedDivs, isNotEmpty);
  });

  // A host app caps its own pages at its own width. When the scaffold ignored
  // that and always capped at its default, every settings header started tens
  // of pixels further out than every other page in the same app on a wide
  // window: same sidebar, same chrome, two different content columns.
  testWidgets('PageScaffold caps at the width the host configured', (
    tester,
  ) async {
    MagicStarter.manager.pageContainerClassName = 'max-w-6xl';

    await tester.pumpWidget(
      wrap(const MSPageScaffold(title: 'Profile', children: [])),
    );

    final constrainedDivs = tester
        .widgetList<WDiv>(find.byType(WDiv))
        .where((w) => w.className?.contains('max-w-6xl') == true)
        .toList();
    expect(constrainedDivs, isNotEmpty);
  });

  // A pushed screen puts its own bar above the scaffold, so the host's top
  // padding stacks on the bar's height and the title sits far under it. The
  // scaffold therefore takes a className for its container, appended after the
  // host's geometry like MSPageContainer's own.
  testWidgets('PageScaffold containerClassName replaces the host top padding', (
    tester,
  ) async {
    MagicStarter.manager.pageContainerClassName = 'max-w-6xl pt-8';

    double titleTop() => tester.getTopLeft(find.text('Profile')).dy;

    await tester.pumpWidget(
      wrap(const MSPageScaffold(title: 'Profile', children: [])),
    );
    final double hostTop = titleTop();

    await tester.pumpWidget(
      wrap(
        const MSPageScaffold(
          title: 'Profile',
          containerClassName: 'pt-4',
          children: [],
        ),
      ),
    );
    final double overriddenTop = titleTop();

    expect(
      hostTop - overriddenTop,
      16,
      reason: 'pt-4 (16) replaces the host pt-8 (32) at every width',
    );
  });

  // A header whose last line is a small title or a row of facts wants its first
  // section closer than the page's standing 24 px, so the scaffold takes a
  // className for the sections column, appended after its own.
  group('childrenClassName', () {
    const Key section = Key('section');

    Future<double> gapUnderHeader(WidgetTester tester, Widget scaffold) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: WindThemeData(),
            child: Scaffold(body: scaffold),
          ),
        ),
      );

      return tester.getTopLeft(find.byKey(section)).dy -
          tester.getBottomLeft(find.byType(MSPageHeader)).dy;
    }

    for (final (bool scrollable, bool largeTitle) in [
      (true, false),
      (true, true),
      (false, false),
      (false, true),
    ]) {
      testWidgets('replaces the gap under the header '
          '(scrollable: $scrollable, largeTitle: $largeTitle)', (tester) async {
        MSPageScaffold page({String? childrenClassName}) => MSPageScaffold(
          title: 'Profile',
          scrollable: scrollable,
          largeTitle: largeTitle,
          childrenClassName: childrenClassName,
          children: const [SizedBox(key: section, height: 40)],
        );

        expect(await gapUnderHeader(tester, page()), 24);
        expect(
          await gapUnderHeader(tester, page(childrenClassName: 'mt-1')),
          4,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('replaces the gap between the sections', (tester) async {
      const Key second = Key('second');

      await gapUnderHeader(
        tester,
        const MSPageScaffold(
          title: 'Profile',
          childrenClassName: 'gap-2',
          children: [
            SizedBox(key: section, height: 40),
            SizedBox(key: second, height: 40),
          ],
        ),
      );

      expect(
        tester.getTopLeft(find.byKey(second)).dy -
            tester.getBottomLeft(find.byKey(section)).dy,
        8,
      );
    });
  });

  // The header's own top padding stacks on a bar the host puts above the
  // scaffold, so the scaffold hands a className on to the headers it builds.
  group('headerClassName', () {
    const desktop = Size(1440, 900);

    Future<void> pumpDesktop(WidgetTester tester, Widget scaffold) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = desktop;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(scaffold));
      await tester.pump();
    }

    double titleTop(WidgetTester tester) =>
        tester.getTopLeft(find.text('Profile')).dy;

    testWidgets('is forwarded to the regular header', (tester) async {
      await pumpDesktop(
        tester,
        const MSPageScaffold(
          title: 'Profile',
          headerClassName: 'lg:pt-0',
          children: [],
        ),
      );

      final MSPageHeader header = tester.widget<MSPageHeader>(
        find.byType(MSPageHeader),
      );
      expect(header.className, 'lg:pt-0');
      expect(header.size, MSPageHeaderSize.regular);
    });

    testWidgets('is null on the header when the scaffold has none', (
      tester,
    ) async {
      await pumpDesktop(
        tester,
        const MSPageScaffold(title: 'Profile', children: []),
      );

      expect(
        tester.widget<MSPageHeader>(find.byType(MSPageHeader)).className,
        isNull,
      );
    });

    testWidgets('lg:pt-0 takes the header top padding off from lg', (
      tester,
    ) async {
      await pumpDesktop(
        tester,
        const MSPageScaffold(title: 'Profile', children: []),
      );
      final double padded = titleTop(tester);

      await pumpDesktop(
        tester,
        const MSPageScaffold(
          title: 'Profile',
          headerClassName: 'lg:pt-0',
          children: [],
        ),
      );

      expect(padded - titleTop(tester), 16, reason: 'lg:p-4 loses its top');
    });

    testWidgets('is forwarded to the large header', (tester) async {
      await pumpDesktop(
        tester,
        const MSPageScaffold(
          title: 'Profile',
          largeTitle: true,
          headerClassName: 'lg:pt-0',
          children: [],
        ),
      );

      final MSPageHeader header = tester.widget<MSPageHeader>(
        find.byType(MSPageHeader),
      );
      expect(header.size, MSPageHeaderSize.large);
      expect(header.className, 'lg:pt-0');
    });

    testWidgets('is not handed to the compact bar, which keeps its geometry', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = desktop;
      addTearDown(tester.view.reset);

      // A bounded page, as the app shell gives one: the scaffold owns the
      // scroll, so the wrapper that other tests here use is left out.
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: WindThemeData(),
            child: const Scaffold(
              body: MSPageScaffold(
                title: 'Profile',
                largeTitle: true,
                headerClassName: 'lg:pt-0',
                children: [SizedBox(height: 2000)],
              ),
            ),
          ),
        ),
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();

      final Finder bar = find.byWidgetPredicate(
        (w) => w is MSPageHeader && w.size == MSPageHeaderSize.compact,
      );
      expect(bar, findsOneWidget);
      expect(tester.widget<MSPageHeader>(bar).className, isNull);
    });
  });

  testWidgets('PageScaffold uses SingleChildScrollView with primary: false', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const MSPageScaffold(title: 'Profile', children: [])),
    );
    // There must be exactly one non-primary SingleChildScrollView
    // (primary: false is required to avoid PrimaryScrollController contention).
    final scrollViews = tester
        .widgetList<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .where((sv) => sv.primary == false)
        .toList();
    expect(scrollViews, isNotEmpty);
  });

  testWidgets('PageScaffold renders subtitle via PageHeader when provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSPageScaffold(
          title: 'Profile',
          subtitle: 'Manage your account',
          children: [],
        ),
      ),
    );
    final subtitleTexts = tester
        .widgetList<WText>(find.byType(WText))
        .where((w) => w.data == 'Manage your account')
        .toList();
    expect(subtitleTexts, isNotEmpty);
  });

  // A page-level action belongs in the shared header next to the title. Before
  // the scaffold forwarded them, a page that needed one (Notifications and its
  // "mark all read") had to build its own header, and building its own header
  // is how it ended up building its own container too.
  testWidgets('PageScaffold renders header actions when provided', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const MSPageScaffold(
          title: 'Notifications',
          actions: [Text('Mark all read')],
          children: [],
        ),
      ),
    );

    expect(find.text('Mark all read'), findsOneWidget);
  });

  // -------------------------------------------------------------------------
  // Docked footer slot
  // -------------------------------------------------------------------------

  group('PageScaffold footer', () {
    const footerKey = Key('composer');
    const phone = Size(390, 844);

    // A bounded page, as the app shell hands one over. The Scaffold must not
    // resize for the keyboard itself, otherwise it would absorb the inset
    // before the scaffold under test ever sees it.
    Widget docked(Widget widget) {
      return MaterialApp(
        home: WindTheme(
          data: WindThemeData(),
          child: Scaffold(resizeToAvoidBottomInset: false, body: widget),
        ),
      );
    }

    List<Widget> messages() => List<Widget>.generate(
      40,
      (int i) => SizedBox(height: 60, child: Text('Message $i')),
    );

    void setViewport(WidgetTester tester, {double keyboard = 0}) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = phone;
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      addTearDown(tester.view.reset);
    }

    testWidgets('footer stays at the viewport bottom with long content', (
      tester,
    ) async {
      setViewport(tester);

      await tester.pumpWidget(
        docked(
          MSPageScaffold(
            title: 'Thread',
            footer: const SizedBox(key: footerKey, height: 56),
            children: messages(),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tester.getBottomLeft(find.byKey(footerKey)).dy, phone.height);
    });

    testWidgets('footer sits inside the same width container as the page', (
      tester,
    ) async {
      setViewport(tester);

      await tester.pumpWidget(
        docked(
          MSPageScaffold(
            title: 'Thread',
            footer: const SizedBox(key: footerKey, height: 56),
            children: messages(),
          ),
        ),
      );

      final containers = find.ancestor(
        of: find.byKey(footerKey),
        matching: find.byType(MSPageContainer),
      );
      expect(containers, findsOneWidget);
    });

    testWidgets('footer rises above the keyboard inset', (tester) async {
      setViewport(tester, keyboard: 300);

      await tester.pumpWidget(
        docked(
          MSPageScaffold(
            title: 'Thread',
            footer: const SizedBox(key: footerKey, height: 56),
            children: messages(),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomLeft(find.byKey(footerKey)).dy,
        lessThanOrEqualTo(phone.height - 300),
      );
    });

    testWidgets('footer is outside the scroll view', (tester) async {
      setViewport(tester);

      await tester.pumpWidget(
        docked(
          MSPageScaffold(
            title: 'Thread',
            footer: const SizedBox(key: footerKey, height: 56),
            children: messages(),
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.byKey(footerKey),
        ),
        findsNothing,
      );
    });

    testWidgets('scrollController drives the scrolling area', (tester) async {
      setViewport(tester);
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        docked(
          MSPageScaffold(
            title: 'Thread',
            scrollController: controller,
            footer: const SizedBox(key: footerKey, height: 56),
            children: messages(),
          ),
        ),
      );

      expect(controller.hasClients, isTrue);
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pump();
      expect(controller.offset, greaterThan(0));
    });

    testWidgets('footerClassName paints edge to edge and leaves the footer in '
        'the page margins', (tester) async {
      setViewport(tester);
      tester.view.padding = const FakeViewPadding(bottom: 34);

      Future<Rect> footerRect({String? footerClassName}) async {
        await tester.pumpWidget(
          docked(
            MSPageScaffold(
              title: 'Thread',
              footer: const SizedBox(
                key: footerKey,
                width: double.infinity,
                height: 56,
              ),
              footerClassName: footerClassName,
              children: messages(),
            ),
          ),
        );

        return tester.getRect(find.byKey(footerKey));
      }

      final Rect plain = await footerRect();
      expect(plain.left, greaterThan(0));

      final Rect styled = await footerRect(footerClassName: 'bg-red-500');

      // The surface reaches both edges and the bottom, home indicator included.
      expect(
        tester.getRect(
          find.byWidgetPredicate(
            (Widget w) =>
                w is WDiv && (w.className ?? '').contains('bg-red-500'),
          ),
        ),
        Rect.fromLTRB(0, plain.top, phone.width, phone.height),
      );
      expect(styled, plain);
    });

    testWidgets('footerClassName ends at the keyboard', (tester) async {
      setViewport(tester, keyboard: 300);

      await tester.pumpWidget(
        docked(
          MSPageScaffold(
            title: 'Thread',
            footer: const SizedBox(key: footerKey, height: 56),
            footerClassName: 'bg-red-500',
            children: messages(),
          ),
        ),
      );

      expect(
        tester
            .getRect(
              find.byWidgetPredicate(
                (Widget w) =>
                    w is WDiv && (w.className ?? '').contains('bg-red-500'),
              ),
            )
            .bottom,
        phone.height - 300,
      );
    });

    testWidgets('the footer keeps its state when footerClassName comes and '
        'goes', (tester) async {
      setViewport(tester);

      Future<State> footerState(String? footerClassName) async {
        await tester.pumpWidget(
          docked(
            MSPageScaffold(
              title: 'Thread',
              footer: StatefulBuilder(
                key: footerKey,
                builder: (_, _) => const SizedBox(height: 56),
              ),
              footerClassName: footerClassName,
              children: messages(),
            ),
          ),
        );

        return tester.state(find.byKey(footerKey));
      }

      final State first = await footerState(null);
      expect(await footerState('bg-red-500'), same(first));
      expect(await footerState(null), same(first));
    });

    testWidgets('no footer leaves no docked layout in the tree', (
      tester,
    ) async {
      setViewport(tester);

      await tester.pumpWidget(
        wrap(const MSPageScaffold(title: 'Thread', children: [Text('Body')])),
      );

      expect(find.byKey(footerKey), findsNothing);
      expect(
        find.descendant(
          of: find.byType(MSPageScaffold),
          matching: find.byType(Expanded),
        ),
        findsNothing,
      );
    });
  });

  group('PageScaffold inlineActions', () {
    Future<Set<bool>> headerModes(
      WidgetTester tester, {
      bool? inlineActions,
    }) async {
      await tester.pumpWidget(
        wrap(
          MSPageScaffold(
            title: 'Notifications',
            actions: const [Text('Mark all')],
            inlineActions: inlineActions,
            children: const [Text('Body')],
          ),
        ),
      );

      return tester
          .widgetList<MSPageHeader>(find.byType(MSPageHeader))
          .map((MSPageHeader header) => header.isInline)
          .toSet();
    }

    testWidgets('reaches the header', (tester) async {
      expect(await headerModes(tester, inlineActions: true), {true});
    });

    testWidgets('opts one page out of an inline theme', (tester) async {
      MagicStarter.usePageHeaderTheme(
        const MagicStarterPageHeaderTheme(inlineActions: true),
      );

      expect(await headerModes(tester, inlineActions: false), {false});
    });

    testWidgets('left out, the theme decides', (tester) async {
      expect(await headerModes(tester), {false});

      MagicStarter.usePageHeaderTheme(
        const MagicStarterPageHeaderTheme(inlineActions: true),
      );
      expect(await headerModes(tester), {true});
    });
  });

  testWidgets('PageScaffoldPreview renders without error', (tester) async {
    await tester.pumpWidget(wrap(const PageScaffoldPreview()));
    await tester.pump();
    expect(find.byType(PageScaffoldPreview), findsOneWidget);
  });

  // -------------------------------------------------------------------------
  // scrollable: false
  // -------------------------------------------------------------------------

  group('scrollable: false', () {
    const Key masterKey = Key('master');
    const Key detailKey = Key('detail');

    // A bounded page, as the app shell gives one.
    Widget page(Widget scaffold) {
      return MaterialApp(
        home: WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: scaffold),
        ),
      );
    }

    void setViewport(WidgetTester tester, Size size) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
    }

    Widget rows(Key key, String label) {
      return Column(
        key: key,
        children: <Widget>[
          for (int i = 0; i < 30; i++)
            SizedBox(height: 80, child: Text('$label $i')),
        ],
      );
    }

    ScrollPosition positionOf(WidgetTester tester, Key key) {
      return Scrollable.of(tester.element(find.byKey(key))).position;
    }

    testWidgets('builds no page scroll and bounds the last section', (
      tester,
    ) async {
      setViewport(tester, const Size(390, 844));
      BoxConstraints? last;

      await tester.pumpWidget(
        page(
          MSPageScaffold(
            title: 'Stock',
            scrollable: false,
            children: <Widget>[
              const Text('Lead'),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  last = constraints;

                  return const SizedBox.expand(key: Key('last'));
                },
              ),
            ],
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollable), findsNothing);
      expect(last!.hasBoundedHeight, isTrue);
      expect(
        tester.getBottomLeft(find.byKey(const Key('last'))).dy,
        lessThanOrEqualTo(844),
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('last'))).dy,
        greaterThan(tester.getBottomLeft(find.text('Lead')).dy),
      );
    });

    testWidgets('a split master-detail scrolls its panes, not the page', (
      tester,
    ) async {
      setViewport(tester, const Size(1440, 900));

      await tester.pumpWidget(
        page(
          MSPageScaffold(
            title: 'Stock',
            scrollable: false,
            children: <Widget>[
              MSMasterDetail(
                scrollPanes: true,
                master: rows(masterKey, 'row'),
                detail: rows(detailKey, 'field'),
              ),
            ],
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollable), findsNWidgets(2));
      final double headerTop = tester.getTopLeft(find.text('Stock')).dy;

      await tester.drag(find.text('row 2'), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(positionOf(tester, masterKey).pixels, greaterThan(0));
      expect(positionOf(tester, detailKey).pixels, 0);
      expect(tester.getTopLeft(find.text('Stock')).dy, headerTop);

      await tester.drag(find.text('field 2'), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(positionOf(tester, detailKey).pixels, greaterThan(0));
      expect(tester.getTopLeft(find.text('Stock')).dy, headerTop);
    });

    testWidgets('a large title stays large while a pane scrolls', (
      tester,
    ) async {
      setViewport(tester, const Size(1440, 900));

      await tester.pumpWidget(
        page(
          MSPageScaffold(
            title: 'Stock',
            scrollable: false,
            largeTitle: true,
            children: <Widget>[
              MSMasterDetail(
                scrollPanes: true,
                master: rows(masterKey, 'row'),
                detail: rows(detailKey, 'field'),
              ),
            ],
          ),
        ),
      );

      await tester.drag(find.text('row 2'), const Offset(0, -1200));
      await tester.pumpAndSettle();

      final MSPageHeader header = tester.widget<MSPageHeader>(
        find.byType(MSPageHeader),
      );
      expect(header.size, MSPageHeaderSize.large);
    });

    testWidgets('the default keeps one page scroll around a master-detail', (
      tester,
    ) async {
      setViewport(tester, const Size(390, 844));

      await tester.pumpWidget(
        page(
          MSPageScaffold(
            title: 'Stock',
            children: <Widget>[
              MSMasterDetail(
                master: rows(masterKey, 'row'),
                detail: rows(detailKey, 'field'),
              ),
            ],
          ),
        ),
      );

      expect(find.byType(Scrollable), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byType(MSMasterDetail),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
    });
  });

  // -------------------------------------------------------------------------
  // Large title
  // -------------------------------------------------------------------------

  group('large title', () {
    // A bounded page, as the app shell gives one: the scaffold owns the scroll.
    Widget page(Widget scaffold, {MediaQueryData? media}) {
      final Widget app = MaterialApp(
        home: WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: scaffold),
        ),
      );

      return media == null ? app : MediaQuery(data: media, child: app);
    }

    const List<Widget> tallBody = [SizedBox(height: 2000)];

    Finder bar() => find.byWidgetPredicate(
      (w) => w is MSPageHeader && w.size == MSPageHeaderSize.compact,
    );

    testWidgets('renders a large header and no bar at the top', (tester) async {
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Stock',
            largeTitle: true,
            children: tallBody,
          ),
        ),
      );

      final MSPageHeader header = tester.widget<MSPageHeader>(
        find.byType(MSPageHeader),
      );
      expect(header.size, MSPageHeaderSize.large);
      expect(bar(), findsNothing);
      expect(find.text('Stock'), findsOneWidget);
    });

    testWidgets('the bar fades in once the header has scrolled away', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Stock',
            largeTitle: true,
            children: tallBody,
          ),
        ),
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();

      expect(bar(), findsOneWidget);
      expect(tester.getTopLeft(bar()).dy, 0);
      final FadeTransition fade = tester.widget<FadeTransition>(
        find.ancestor(of: bar(), matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, 1.0);
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .ancestor(of: bar(), matching: find.byType(IgnorePointer))
                  .first,
            )
            .ignoring,
        isFalse,
      );
    });

    testWidgets('the bar stays away while the header is still in view', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Stock',
            largeTitle: true,
            children: tallBody,
          ),
        ),
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -10),
      );
      await tester.pumpAndSettle();

      expect(bar(), findsNothing);
    });

    testWidgets(
      'a header that rests where the bar will be waits for the scroll '
      'that carries half of it away',
      (tester) async {
        MagicStarter.usePageHeaderTheme(
          MagicStarter.pageHeaderTheme.copyWith(
            largeTitleClassName: 'text-[34px] leading-[41px] font-bold',
          ),
        );
        await tester.pumpWidget(
          page(
            const MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              containerClassName: 'pt-0 sm:pt-0',
              headerClassName: 'p-0 sm:p-0 lg:p-0',
              children: tallBody,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final double bottom = tester
            .getBottomLeft(find.byType(MSPageHeader))
            .dy;
        expect(bottom, lessThanOrEqualTo(MSPageHeader.compactBarHeight));
        expect(bar(), findsNothing);
        expect(find.text('Stock'), findsOneWidget);

        final ScrollPosition position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(bottom / 2 - 1);
        await tester.pumpAndSettle();
        expect(bar(), findsNothing);

        position.jumpTo(bottom / 2 + 1);
        await tester.pumpAndSettle();
        expect(bar(), findsOneWidget);

        position.jumpTo(0);
        await tester.pumpAndSettle();
        expect(bar(), findsNothing);
      },
    );

    testWidgets(
      'a header that rests exactly on the edge of the bar brings it in once',
      (tester) async {
        // 1. A status bar of 59 and a header of 44: its bottom is the bar's.
        MagicStarter.usePageHeaderTheme(
          MagicStarter.pageHeaderTheme.copyWith(
            largeTitleClassName: 'text-[34px] leading-[43px] font-bold',
          ),
        );
        await tester.pumpWidget(
          page(
            const MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              containerClassName: 'pt-[59px] sm:pt-[59px]',
              headerClassName: 'p-0 sm:p-0 lg:p-0',
              children: tallBody,
            ),
            media: const MediaQueryData(
              size: Size(800, 600),
              padding: EdgeInsets.only(top: 59),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(find.byType(MSPageHeader)).dy, 103);

        // 2. Every offset of the first half is a sum that rounds its own way.
        final ScrollPosition position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        final List<double> early = [];
        for (int step = 1; step < 1370; step++) {
          position.jumpTo(step * 0.016);
          await tester.pump();
          if (bar().evaluate().isNotEmpty) early.add(position.pixels);
        }
        expect(early, isEmpty);

        // 3. Past the half it comes.
        position.jumpTo(22.5);
        await tester.pumpAndSettle();
        expect(bar(), findsOneWidget);
      },
    );

    testWidgets('scrolling back to the top fades the bar out and unmounts it', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Stock',
            largeTitle: true,
            children: tallBody,
          ),
        ),
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, 400),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Mid-fade: still mounted, no longer tappable.
      expect(bar(), findsOneWidget);
      expect(
        tester
            .widget<IgnorePointer>(
              find
                  .ancestor(of: bar(), matching: find.byType(IgnorePointer))
                  .first,
            )
            .ignoring,
        isTrue,
      );

      await tester.pumpAndSettle();
      expect(bar(), findsNothing);
      expect(find.text('Stock'), findsOneWidget);
    });

    testWidgets('iOS Reduce Motion, switched on while the page is open, swaps '
        'the bar in without a fade', (tester) async {
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Stock',
            largeTitle: true,
            children: tallBody,
          ),
        ),
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pump();
      await tester.pump();

      final FadeTransition fade = tester.widget<FadeTransition>(
        find.ancestor(of: bar(), matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, 1.0);
    });

    testWidgets('Reduce Motion swaps the bar in without a fade', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Stock',
            largeTitle: true,
            children: tallBody,
          ),
          media: const MediaQueryData(
            size: Size(800, 600),
            disableAnimations: true,
          ),
        ),
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pump();
      await tester.pump();

      final FadeTransition fade = tester.widget<FadeTransition>(
        find.ancestor(of: bar(), matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, 1.0);
    });

    testWidgets('a horizontal list inside the page does not collapse it', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          MSPageScaffold(
            title: 'Stock',
            largeTitle: true,
            children: [
              SizedBox(
                height: 80,
                child: ListView(
                  key: const Key('carousel'),
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (int i = 0; i < 20; i++)
                      SizedBox(width: 120, child: Text('Card $i')),
                  ],
                ),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      );

      await tester.drag(
        find.byKey(const Key('carousel')),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();

      expect(bar(), findsNothing);
    });

    testWidgets('the bar carries the back control and the actions', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          MSPageScaffold(
            title: 'Milk',
            largeTitle: true,
            backLabel: 'Stock',
            backFallback: '/stock',
            actions: [TextButton(onPressed: () {}, child: const Text('Edit'))],
            children: tallBody,
          ),
        ),
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: bar(), matching: find.byIcon(Icons.chevron_left)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bar(), matching: find.text('Edit')),
        findsOneWidget,
      );
    });

    testWidgets('the theme makes every scaffold a large title', (tester) async {
      MagicStarter.usePageHeaderTheme(
        const MagicStarterPageHeaderTheme(largeTitle: true),
      );

      await tester.pumpWidget(
        page(const MSPageScaffold(title: 'Settings', children: tallBody)),
      );

      expect(
        tester.widget<MSPageHeader>(find.byType(MSPageHeader)).size,
        MSPageHeaderSize.large,
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(bar(), findsOneWidget);
    });

    testWidgets('an explicit false beats a large theme', (tester) async {
      MagicStarter.usePageHeaderTheme(
        const MagicStarterPageHeaderTheme(largeTitle: true),
      );

      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Settings',
            largeTitle: false,
            children: tallBody,
          ),
        ),
      );

      expect(
        tester.widget<MSPageHeader>(find.byType(MSPageHeader)).size,
        MSPageHeaderSize.regular,
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(bar(), findsNothing);
    });

    testWidgets('the default stays the regular header with no bar', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(const MSPageScaffold(title: 'Plain', children: tallBody)),
      );

      expect(
        tester.widget<MSPageHeader>(find.byType(MSPageHeader)).size,
        MSPageHeaderSize.regular,
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(bar(), findsNothing);
    });

    // A layout that changes the metrics sends no ScrollNotification, so the
    // bar has to follow content that changes under it.
    group('a layout change alone', () {
      /// A large-title page whose body is as tall as [height] says.
      Widget resizable(
        ValueNotifier<double> height, {
        bool? inlineActions,
        List<Widget>? actions,
      }) {
        return page(
          ValueListenableBuilder<double>(
            valueListenable: height,
            builder: (_, double value, _) => MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              inlineActions: inlineActions,
              actions: actions,
              children: [SizedBox(height: value)],
            ),
          ),
        );
      }

      ValueNotifier<double> tall(WidgetTester tester) {
        final ValueNotifier<double> height = ValueNotifier<double>(2000);
        addTearDown(height.dispose);

        return height;
      }

      Future<void> scrollDown(WidgetTester tester) async {
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('the bar goes when the content gets shorter', (tester) async {
        final ValueNotifier<double> height = tall(tester);
        await tester.pumpWidget(resizable(height));
        await scrollDown(tester);
        expect(find.text('Stock'), findsNWidgets(2));

        height.value = 100;
        await tester.pumpAndSettle();

        expect(bar(), findsNothing);
        expect(find.text('Stock'), findsOneWidget);
      });

      testWidgets('the inline action is not left twice when it gets shorter', (
        tester,
      ) async {
        final ValueNotifier<double> height = tall(tester);
        await tester.pumpWidget(
          resizable(height, inlineActions: true, actions: const [Text('Add')]),
        );
        await scrollDown(tester);
        expect(find.text('Add'), findsNWidgets(2));

        height.value = 100;
        await tester.pumpAndSettle();

        expect(find.text('Add'), findsOneWidget);
        expect(find.text('Stock'), findsOneWidget);
      });

      testWidgets('the bar comes back once the content grows and scrolls', (
        tester,
      ) async {
        final ValueNotifier<double> height = tall(tester);
        await tester.pumpWidget(resizable(height));
        await scrollDown(tester);

        height.value = 100;
        await tester.pumpAndSettle();
        height.value = 2000;
        await tester.pumpAndSettle();
        expect(bar(), findsNothing);

        await scrollDown(tester);
        expect(bar(), findsOneWidget);
      });

      testWidgets('the bar comes when the header gets shorter at a standing '
          'offset', (tester) async {
        final ValueNotifier<String?> subtitle = ValueNotifier<String?>(
          'Everything you own',
        );
        addTearDown(subtitle.dispose);
        final ScrollController controller = ScrollController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          page(
            ValueListenableBuilder<String?>(
              valueListenable: subtitle,
              builder: (_, String? value, _) => MSPageScaffold(
                title: 'Stock',
                subtitle: value,
                largeTitle: true,
                scrollController: controller,
                children: tallBody,
              ),
            ),
          ),
        );

        // Park the header's bottom edge 4 px short of passing under the bar.
        final double headerBottom = tester
            .getBottomLeft(find.byType(MSPageHeader))
            .dy;
        controller.jumpTo(headerBottom - (MSPageHeader.compactBarHeight + 4));
        await tester.pumpAndSettle();
        expect(bar(), findsNothing);

        subtitle.value = null;
        await tester.pumpAndSettle();

        expect(bar(), findsOneWidget);
      });

      // A route under another stays in the tree without being laid out.
      testWidgets('a covered page whose content gets shorter shows no bar once '
          'it is back', (tester) async {
        final ValueNotifier<double> height = tall(tester);
        await tester.pumpWidget(resizable(height));
        await scrollDown(tester);

        final NavigatorState navigator = tester.state<NavigatorState>(
          find.byType(Navigator),
        );
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const SizedBox.expand()),
        );
        await tester.pumpAndSettle();

        height.value = 100;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        navigator.pop();
        await tester.pumpAndSettle();

        expect(bar(), findsNothing);
        expect(find.text('Stock'), findsOneWidget);
      });

      testWidgets('a nested list that changes its content leaves the bar as it '
          'is', (tester) async {
        final ValueNotifier<int> rows = ValueNotifier<int>(20);
        addTearDown(rows.dispose);

        await tester.pumpWidget(
          page(
            MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              children: [
                SizedBox(
                  height: 200,
                  child: ValueListenableBuilder<int>(
                    valueListenable: rows,
                    builder: (_, int count, _) => ListView(
                      children: [
                        for (int i = 0; i < count; i++)
                          SizedBox(height: 50, child: Text('Row $i')),
                      ],
                    ),
                  ),
                ),
                ...tallBody,
              ],
            ),
          ),
        );

        rows.value = 1;
        await tester.pumpAndSettle();
        expect(bar(), findsNothing);

        await tester.drag(find.text('Stock'), const Offset(0, -400));
        await tester.pumpAndSettle();
        rows.value = 20;
        await tester.pumpAndSettle();
        expect(bar(), findsOneWidget);
      });
    });

    // Heading navigation reads the semantics tree, so the invariant is one
    // heading per title the reader can see: the large title while it is on
    // screen, the bar's once the bar has taken over, never both.
    group('heading semantics', () {
      Finder largeHeader() => find.byWidgetPredicate(
        (w) => w is MSPageHeader && w.size == MSPageHeaderSize.large,
      );

      List<String> headings(WidgetTester tester) =>
          _headerNodes(tester)
              .map((SemanticsNode n) => n.getSemanticsData().label)
              .toList();

      testWidgets('the large title is the page heading', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();

        await tester.pumpWidget(
          page(
            const MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              children: tallBody,
            ),
          ),
        );

        expect(headings(tester), ['Stock']);
        handle.dispose();
      });

      testWidgets('the regular title is the page heading', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();

        await tester.pumpWidget(
          page(const MSPageScaffold(title: 'Plain', children: tallBody)),
        );

        expect(headings(tester), ['Plain']);
        handle.dispose();
      });

      testWidgets('the bar is the only heading once it has taken over', (
        tester,
      ) async {
        final SemanticsHandle handle = tester.ensureSemantics();

        await tester.pumpWidget(
          page(
            const MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              children: tallBody,
            ),
          ),
        );
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();

        expect(bar(), findsOneWidget);
        expect(headings(tester), ['Stock']);
        handle.dispose();
      });

      testWidgets('a large title still partly on screen behind the bar is not '
          'a second heading', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        final ScrollController controller = ScrollController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          page(
            MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              scrollController: controller,
              children: tallBody,
            ),
          ),
        );

        // Park the header's bottom edge 4 px under the bar's: collapsed, while
        // the header's own box still reaches into the viewport.
        final double headerBottom = tester.getBottomLeft(largeHeader()).dy;
        controller.jumpTo(headerBottom - (MSPageHeader.compactBarHeight - 4));
        await tester.pumpAndSettle();

        expect(bar(), findsOneWidget);
        expect(tester.getBottomLeft(largeHeader()).dy, greaterThan(0));
        expect(headings(tester), ['Stock']);
        handle.dispose();
      });

      testWidgets('a bar fading out is not a second heading', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();

        await tester.pumpWidget(
          page(
            const MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              children: tallBody,
            ),
          ),
        );
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, 400),
        );
        await tester.pump(const Duration(milliseconds: 100));

        // Mid-fade: the bar is still mounted and the large title is back.
        expect(bar(), findsOneWidget);
        expect(largeHeader(), findsOneWidget);
        expect(headings(tester), ['Stock']);
        handle.dispose();
      });

      testWidgets('Reduce Motion keeps one heading at both ends', (
        tester,
      ) async {
        final SemanticsHandle handle = tester.ensureSemantics();

        await tester.pumpWidget(
          page(
            const MSPageScaffold(
              title: 'Stock',
              largeTitle: true,
              children: tallBody,
            ),
            media: const MediaQueryData(
              size: Size(800, 600),
              disableAnimations: true,
            ),
          ),
        );
        expect(headings(tester), ['Stock']);

        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -400),
        );
        await tester.pump();
        await tester.pump();

        expect(bar(), findsOneWidget);
        expect(headings(tester), ['Stock']);
        handle.dispose();
      });

      // The bar has no subtitle, so the subtitle is the one thing only the
      // large header says; it must not leave the tree with the heading role.
      testWidgets(
        'the subtitle stays in the tree once the bar has taken over',
        (tester) async {
          final SemanticsHandle handle = tester.ensureSemantics();
          final ScrollController controller = ScrollController();
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            page(
              MSPageScaffold(
                title: 'Stock',
                subtitle: 'Everything you own',
                largeTitle: true,
                scrollController: controller,
                children: tallBody,
              ),
            ),
          );
          expect(_visibleLabels(tester), contains('Everything you own'));

          final double headerBottom = tester.getBottomLeft(largeHeader()).dy;
          controller.jumpTo(headerBottom - (MSPageHeader.compactBarHeight - 4));
          await tester.pumpAndSettle();

          expect(bar(), findsOneWidget);
          expect(_visibleLabels(tester), contains('Everything you own'));
          expect(headings(tester), ['Stock']);
          handle.dispose();
        },
      );
    });

    testWidgets('a docked footer stays below the collapsing page', (
      tester,
    ) async {
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Thread',
            largeTitle: true,
            footer: Text('composer'),
            children: tallBody,
          ),
        ),
      );

      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();

      expect(bar(), findsOneWidget);
      expect(find.text('composer'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('composer')).dy,
        greaterThan(tester.getBottomLeft(bar()).dy),
      );
    });
  });

  // -------------------------------------------------------------------------
  // Large title at large text sizes
  // -------------------------------------------------------------------------

  // The test font draws every glyph as a square of the font size, and
  // Material's body style adds 0.25 of letter spacing, which text scaling
  // leaves alone. At 375 px the title has 327: the page's px-4 and the header's
  // p-2 take 24 on each side.
  group('large title at large text sizes', () {
    const double room = 327;
    const double edge = 24;

    /// Linux rounds glyph positions to a fraction of a pixel, macOS does not.
    const double rounding = 0.1;

    /// The width of [word] in the 36 px large title grown by [factor].
    double widthOf(String word, double factor) =>
        word.length * (36 * factor + 0.25);

    Widget page(
      Widget scaffold, {
      ui.TextDirection textDirection = ui.TextDirection.ltr,
      WindThemeData? theme,
    }) {
      return MaterialApp(
        home: WindTheme(
          data: theme ?? WindThemeData(),
          child: Directionality(
            textDirection: textDirection,
            child: Scaffold(body: scaffold),
          ),
        ),
      );
    }

    Widget scaffold(String title, {String? subtitle}) {
      return MSPageScaffold(
        title: title,
        subtitle: subtitle,
        largeTitle: true,
        children: const [SizedBox(height: 2000)],
      );
    }

    void setPhone(WidgetTester tester, {double textScale = 1}) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(375, 667);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    RenderParagraph paragraph(WidgetTester tester, String title) {
      return tester.renderObject<RenderParagraph>(find.text(title));
    }

    /// The line of [title] that each of its [words] sits on, counted from 0.
    /// A word split over two lines reports both.
    List<Set<int>> linesOfWords(
      WidgetTester tester,
      String title,
      List<String> words,
    ) {
      final RenderParagraph render = paragraph(tester, title);
      List<double> tops(int start, int end) => render
          .getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: end),
          )
          .map((TextBox box) => box.top)
          .toList();
      final List<double> lines = tops(0, title.length).toSet().toList()..sort();

      return <Set<int>>[
        for (final String word in words)
          tops(
            title.indexOf(word),
            title.indexOf(word) + word.length,
          ).map(lines.indexOf).toSet(),
      ];
    }

    /// How much the title is drawn smaller than it was laid out.
    double shrinkOf(WidgetTester tester, String title) {
      return tester.getRect(find.text(title)).height /
          paragraph(tester, title).size.height;
    }

    for (final double textScale in const <double>[2, 3]) {
      testWidgets('one long word stays whole at text scale $textScale', (
        tester,
      ) async {
        setPhone(tester, textScale: textScale);

        await tester.pumpWidget(page(scaffold('Workspace')));

        expect(tester.takeException(), isNull);
        expect(linesOfWords(tester, 'Workspace', ['Workspace']), [
          {0},
        ]);
        final Rect title = tester.getRect(find.text('Workspace'));
        expect(title.left, closeTo(edge, 0.01));
        expect(title.width, closeTo(room, 1));
        expect(title.right, lessThanOrEqualTo(edge + room + 0.01));
      });
    }

    testWidgets('words that fit wrap between words at full size', (
      tester,
    ) async {
      setPhone(tester, textScale: 2);

      await tester.pumpWidget(page(scaffold('Team plan')));

      expect(linesOfWords(tester, 'Team plan', ['Team', 'plan']), [
        {0},
        {1},
      ]);
      expect(shrinkOf(tester, 'Team plan'), closeTo(1, 0.001));
      expect(paragraph(tester, 'Team plan').textScaler.scale(36), 54);
    });

    testWidgets('the longest of two words decides how far the title shrinks', (
      tester,
    ) async {
      setPhone(tester, textScale: 2);

      await tester.pumpWidget(page(scaffold('Workspace plan')));

      expect(linesOfWords(tester, 'Workspace plan', ['Workspace', 'plan']), [
        {0},
        {1},
      ]);
      expect(
        shrinkOf(tester, 'Workspace plan'),
        closeTo(room / widthOf('Workspace', 1.5), 0.01),
      );
    });

    for (final String oneLine in const <String>[
      'truncate',
      'line-clamp-1',
      'text-ellipsis',
    ]) {
      testWidgets('a one-line title ($oneLine) is cut, not shrunk', (
        tester,
      ) async {
        const String title = 'Team plan and stock';
        setPhone(tester, textScale: 2);
        MagicStarter.usePageHeaderTheme(
          MagicStarterPageHeaderTheme(
            largeTitleClassName: 'text-4xl font-bold $oneLine',
          ),
        );

        await tester.pumpWidget(page(scaffold(title)));

        expect(tester.takeException(), isNull);
        expect(shrinkOf(tester, title), closeTo(1, 0.001));
        expect(paragraph(tester, title).textScaler.scale(36), 54);
        expect(paragraph(tester, title).didExceedMaxLines, isTrue);
      });
    }

    testWidgets('a one-line class the clamped text scale turns off leaves the '
        'title whole', (tester) async {
      setPhone(tester, textScale: 3);
      MagicStarter.usePageHeaderTheme(
        const MagicStarterPageHeaderTheme(
          largeTitleClassName: 'text-4xl font-bold large-text:line-clamp-1',
        ),
      );

      await tester.pumpWidget(
        page(scaffold('Workspace'), theme: WindThemeData(largeTextScale: 2)),
      );

      expect(linesOfWords(tester, 'Workspace', ['Workspace']), [
        {0},
      ]);
    });

    testWidgets('a title that fits keeps its size at the plain text scale', (
      tester,
    ) async {
      setPhone(tester);

      await tester.pumpWidget(page(scaffold('Stock')));
      final Size drawn = tester.getRect(find.text('Stock')).size;

      await tester.pumpWidget(
        page(
          Align(
            alignment: Alignment.topLeft,
            child: WText(
              'Stock',
              className:
                  const MagicStarterPageHeaderTheme().largeTitleClassName,
            ),
          ),
        ),
      );

      expect(drawn, tester.getRect(find.text('Stock')).size);
      expect(drawn.width, widthOf('Stock', 1));
    });

    testWidgets('a long word shrinks below the plain size only as far as it '
        'has to', (tester) async {
      setPhone(tester);

      await tester.pumpWidget(page(scaffold('Workspaces')));

      expect(linesOfWords(tester, 'Workspaces', ['Workspaces']), [
        {0},
      ]);
      expect(
        shrinkOf(tester, 'Workspaces'),
        closeTo(room / widthOf('Workspaces', 1), 0.01),
      );
    });

    testWidgets('the large title grows to the maximum factor and no further', (
      tester,
    ) async {
      setPhone(tester, textScale: 1.2);
      await tester.pumpWidget(page(scaffold('Tea')));
      expect(
        tester.getRect(find.text('Tea')).width,
        closeTo(widthOf('Tea', 1.2), rounding),
      );

      tester.platformDispatcher.textScaleFactorTestValue = 3;
      await tester.pump();
      expect(
        tester.getRect(find.text('Tea')).width,
        closeTo(widthOf('Tea', 1.5), rounding),
      );
    });

    testWidgets('the theme sets the maximum factor', (tester) async {
      MagicStarter.usePageHeaderTheme(
        const MagicStarterPageHeaderTheme(largeTitleMaxScale: 2),
      );
      setPhone(tester, textScale: 3);

      await tester.pumpWidget(page(scaffold('Tea')));

      expect(
        tester.getRect(find.text('Tea')).width,
        closeTo(widthOf('Tea', 2), rounding),
      );
    });

    testWidgets('the subtitle scales as the reader set it', (tester) async {
      setPhone(tester, textScale: 3);

      await tester.pumpWidget(
        page(scaffold('Stock', subtitle: 'Everything you own')),
      );

      expect(paragraph(tester, 'Everything you own').textScaler.scale(14), 42);
    });

    /// The paragraph of [title] in the compact bar, after scrolling to it.
    Future<RenderParagraph> scrolledBarTitle(
      WidgetTester tester,
      String title,
    ) async {
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();

      return tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(NavigationToolbar),
          matching: find.text(title),
        ),
      );
    }

    Widget pushed(String title) {
      return MSPageScaffold(
        title: title,
        largeTitle: true,
        backLabel: 'Settings',
        backFallback: '/settings',
        children: const [SizedBox(height: 2000)],
      );
    }

    testWidgets('the compact title stops at 1.2 and keeps its words whole', (
      tester,
    ) async {
      setPhone(tester, textScale: 2);
      await tester.pumpWidget(page(pushed('Weekly plan')));

      final RenderParagraph title = await scrolledBarTitle(
        tester,
        'Weekly plan',
      );

      expect(tester.takeException(), isNull);
      expect(title.didExceedMaxLines, isFalse);
      expect(
        title.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(title.size.width + rounding),
      );
      expect(title.textScaler.scale(16), closeTo(19.2, 0.001));
    });

    testWidgets('the theme sets the compact title factor', (tester) async {
      MagicStarter.usePageHeaderTheme(
        const MagicStarterPageHeaderTheme(compactTitleMaxScale: 1.5),
      );
      setPhone(tester, textScale: 3);
      await tester.pumpWidget(page(pushed('Weekly plan')));

      final RenderParagraph title = await scrolledBarTitle(
        tester,
        'Weekly plan',
      );

      expect(title.textScaler.scale(16), closeTo(24, 0.001));
      expect(title.didExceedMaxLines, isFalse);
    });

    testWidgets('compactLeading keeps the compact title clear of a corner '
        'control', (tester) async {
      // Centred in an empty bar, this title would start under the control.
      const Key corner = Key('corner');
      setPhone(tester, textScale: 2);
      await tester.pumpWidget(
        page(
          const MSPageScaffold(
            title: 'Weekly planner',
            largeTitle: true,
            compactLeading: SizedBox(key: corner, width: 48),
            children: [SizedBox(height: 2000)],
          ),
        ),
      );
      expect(find.byKey(corner), findsNothing);

      final RenderParagraph title = await scrolledBarTitle(
        tester,
        'Weekly planner',
      );

      expect(find.byKey(corner), findsOneWidget);
      expect(title.didExceedMaxLines, isFalse);
      expect(
        title.localToGlobal(Offset.zero).dx,
        greaterThanOrEqualTo(tester.getRect(find.byKey(corner)).right),
      );
    });

    testWidgets('a compact title too long for the bar ends in an ellipsis and '
        'is heard whole', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      const String long = 'Weekly plan for the whole team';
      setPhone(tester, textScale: 2);
      await tester.pumpWidget(page(pushed(long)));

      final RenderParagraph title = await scrolledBarTitle(tester, long);

      expect(title.overflow, TextOverflow.ellipsis);
      expect(title.didExceedMaxLines, isTrue);
      expect(
        _headerNodes(tester)
            .map((SemanticsNode n) => n.getSemanticsData().label)
            .toList(),
        [long],
      );
      handle.dispose();
    });

    testWidgets('a title that changes while mounted is fitted again', (
      tester,
    ) async {
      setPhone(tester, textScale: 2);
      final ValueNotifier<String> title = ValueNotifier<String>('Tea');
      addTearDown(title.dispose);

      await tester.pumpWidget(
        page(
          ValueListenableBuilder<String>(
            valueListenable: title,
            builder: (_, String value, _) => scaffold(value),
          ),
        ),
      );
      expect(shrinkOf(tester, 'Tea'), closeTo(1, 0.001));

      title.value = 'Workspace';
      await tester.pump();
      expect(
        shrinkOf(tester, 'Workspace'),
        closeTo(room / widthOf('Workspace', 1.5), 0.01),
      );
      expect(linesOfWords(tester, 'Workspace', ['Workspace']), [
        {0},
      ]);

      title.value = 'Tea';
      await tester.pump();
      expect(shrinkOf(tester, 'Tea'), closeTo(1, 0.001));
    });

    testWidgets('a long word stays inside the page right to left', (
      tester,
    ) async {
      setPhone(tester, textScale: 2);

      await tester.pumpWidget(
        page(scaffold('Workspace'), textDirection: ui.TextDirection.rtl),
      );

      final Rect title = tester.getRect(find.text('Workspace'));
      expect(title.right, closeTo(375 - edge, 0.01));
      expect(title.width, closeTo(room, 1));
      expect(linesOfWords(tester, 'Workspace', ['Workspace']), [
        {0},
      ]);
    });

    testWidgets('a shrunk title is still one heading with the whole text', (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      setPhone(tester, textScale: 3);

      await tester.pumpWidget(page(scaffold('Workspace plan')));

      expect(
        _headerNodes(tester)
            .map((SemanticsNode n) => n.getSemanticsData().label)
            .toList(),
        ['Workspace plan'],
      );
      handle.dispose();
    });

    testWidgets('the header answers an intrinsic height query', (tester) async {
      setPhone(tester, textScale: 2);

      await tester.pumpWidget(
        page(
          const SingleChildScrollView(
            child: IntrinsicHeight(
              child: MSPageHeader(
                title: 'Workspace',
                size: MSPageHeaderSize.large,
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(IntrinsicHeight)).height,
        tester.getSize(find.byType(MSPageHeader)).height,
      );
      expect(shrinkOf(tester, 'Workspace'), lessThan(1));
    });
  });
}

/// The label of every node the platform would receive, in tree order.
///
/// Folded and hidden nodes are skipped for the reason [_headerNodes] gives.
List<String> _visibleLabels(WidgetTester tester) {
  final List<String> found = <String>[];

  void walk(SemanticsNode node) {
    final SemanticsData data = node.getSemanticsData();
    if (!node.isMergedIntoParent && !data.flagsCollection.isHidden) {
      found.add(data.label);
    }
    node.visitChildren((SemanticsNode child) {
      walk(child);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(MaterialApp)));

  return found;
}

/// Every heading node the platform would receive, in tree order.
///
/// A node folded into its parent, or flagged hidden because a scroll view has
/// moved it out of the viewport, is never sent to assistive technology, so
/// counting one reports a heading nobody can reach.
List<SemanticsNode> _headerNodes(WidgetTester tester) {
  final List<SemanticsNode> found = <SemanticsNode>[];

  void walk(SemanticsNode node) {
    final SemanticsFlags flags = node.getSemanticsData().flagsCollection;
    if (!node.isMergedIntoParent && flags.isHeader && !flags.isHidden) {
      found.add(node);
    }
    node.visitChildren((SemanticsNode child) {
      walk(child);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(MaterialApp)));

  return found;
}
