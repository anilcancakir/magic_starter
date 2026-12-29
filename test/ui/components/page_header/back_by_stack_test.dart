import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// Rows that push and headers that go back by the stack, on a real router with
/// instant-swap pages, in a layout and without one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    setUpMagicStarterForTests();
  });

  tearDown(() {
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  /// The page under test: a back control towards `/hub`, and a row to it.
  Widget detail({required bool popBack, required bool scaffold}) {
    if (scaffold) {
      return MSPageScaffold(
        title: 'Detail',
        backLabel: 'Hub',
        backFallback: '/hub',
        popBack: popBack,
        children: const <Widget>[],
      );
    }

    return Column(
      children: <Widget>[
        MSPageHeader(
          title: 'Detail',
          backLabel: 'Hub',
          backFallback: '/hub',
          popBack: popBack,
        ),
      ],
    );
  }

  Future<void> mount(
    WidgetTester tester, {
    required String at,
    bool popBack = false,
    bool scaffold = false,
    bool push = false,
    bool layout = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1000);
    addTearDown(tester.view.reset);

    void pages() {
      MagicRoute.page(
        '/start',
        () => Column(
          children: <Widget>[
            const Text('start'),
            MSSettingsNavRow(title: 'Open', to: '/detail', push: push),
          ],
        ),
      ).transition(RouteTransition.none);
      MagicRoute.page(
        '/hub',
        () => const Text('hub'),
      ).transition(RouteTransition.none);
      MagicRoute.page(
        '/detail',
        () => detail(popBack: popBack, scaffold: scaffold),
      ).transition(RouteTransition.none);
    }

    if (layout) {
      MagicRoute.group(
        layoutId: 'shell',
        layout: (Widget child) => Scaffold(body: child),
        routes: pages,
      );
    } else {
      pages();
    }
    MagicRouter.instance.setInitialLocation(at);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (BuildContext context, Widget? child) => WindTheme(
          data: WindThemeData(),
          child: Material(child: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder back() => find.byIcon(Icons.chevron_left);
  String? path() => MagicRouter.instance.currentPath;
  bool canPop() => MagicRouter.instance.routerConfig.canPop();

  for (final bool layout in <bool>[false, true]) {
    final String where = layout ? 'in a layout' : 'without a layout';

    for (final bool push in <bool>[false, true]) {
      testWidgets('a row with push $push '
          '${push ? 'keeps' : 'replaces'} the page beneath, $where', (
        tester,
      ) async {
        await mount(tester, at: '/start', push: push, layout: layout);

        await press(tester, find.text('Open'));

        expect(find.text('Detail'), findsOneWidget);
        expect(canPop(), push);
      });
    }

    for (final bool scaffold in <bool>[false, true]) {
      final String what = scaffold ? 'scaffold' : 'header';

      testWidgets('a $what with popBack goes back to the page beneath, $where, '
          'and tears nothing down', (tester) async {
        await mount(
          tester,
          at: '/start',
          push: true,
          popBack: true,
          scaffold: scaffold,
          layout: layout,
        );

        // Twice, so a popped instant-swap page is built and torn down again.
        for (int i = 0; i < 2; i++) {
          await press(tester, find.text('Open'));
          await press(tester, back());

          expect(tester.takeException(), isNull);
          expect(find.text('start'), findsOneWidget);
          expect(path(), '/start');
        }
      });

      testWidgets('a $what with popBack and nothing beneath goes to '
          'backFallback, $where', (tester) async {
        await mount(
          tester,
          at: '/detail',
          popBack: true,
          scaffold: scaffold,
          layout: layout,
        );

        await press(tester, back());

        expect(path(), '/hub');
      });

      testWidgets('a $what with popBack on a page that replaced another goes '
          'to backFallback, $where', (tester) async {
        await mount(
          tester,
          at: '/start',
          popBack: true,
          scaffold: scaffold,
          layout: layout,
        );
        await press(tester, find.text('Open'));

        await press(tester, back());

        expect(path(), '/hub');
      });

      testWidgets('a $what goes to backFallback by default, $where', (
        tester,
      ) async {
        await mount(
          tester,
          at: '/start',
          push: true,
          scaffold: scaffold,
          layout: layout,
        );
        await press(tester, find.text('Open'));

        await press(tester, back());

        expect(find.text('hub'), findsOneWidget);
        expect(canPop(), isFalse);
      });
    }
  }
}
