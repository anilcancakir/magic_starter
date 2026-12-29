import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// Where the support pages go back to, on a real router, with and without tab
/// branches.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();

    Magic.singleton('log', () => LogManager());
    Config.set('logging', <String, dynamic>{
      'default': 'console',
      'channels': <String, dynamic>{
        'console': <String, dynamic>{'driver': 'console', 'level': 'debug'},
      },
    });

    Config.set('magic_starter.features.support', true);
    Config.set('magic_starter.features.support_feedback', true);
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Auth.fake(
      user: MagicStarterAuthUser.fromMap(<String, dynamic>{
        'id': 5,
        'name': 'Ada Lovelace',
        'email': 'ada@example.com',
      }),
    );
    Http.fake((request) {
      if (request.url == '/support/conversations/7') {
        return Http.response(<String, dynamic>{'data': _conversation});
      }
      if (request.url == '/support/conversations') {
        return Http.response(<String, dynamic>{
          'data': <Map<String, dynamic>>[],
        });
      }

      return Http.response(<String, dynamic>{}, 404);
    });
  });

  tearDown(() {
    Auth.unfake();
    Http.unfake();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  /// Mounts the registered support routes in the app layout. With [branches]
  /// the layout declares tab branches, `/` and the settings hub by default.
  Future<void> mount(
    WidgetTester tester, {
    required String at,
    List<String> branches = const <String>[],
  }) async {
    tester.view.devicePixelRatio = 1;
    // Wide, because untranslated keys in the test font overflow a phone.
    tester.view.physicalSize = const Size(1280, 2000);
    addTearDown(tester.view.reset);

    Kernel.register('auth', () => EnsureAuthenticated());
    MagicStarter.view.registerLayout(
      'layout.app',
      (child) => Scaffold(body: child),
    );
    MagicRoute.group(
      layoutId: MagicStarterLayoutIds.app,
      layout: (child) =>
          MagicStarter.view.makeLayout('layout.app', child: child),
      branches: branches,
      routes: () {
        MagicRoute.page('/', () => const Text('home page'));
        MagicRoute.page(
          MagicStarterConfig.settingsHubRoute(),
          () => const Text('settings hub'),
        );
      },
    );
    registerMagicStarterSupportRoutes();
    MagicRouter.instance.setInitialLocation(at);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String path) async {
    MagicRoute.to(path);
    await tester.pumpAndSettle();
  }

  Finder backControl() => find.byIcon(Icons.chevron_left);

  Future<void> tapBack(WidgetTester tester) async {
    await tester.tap(backControl());
    await tester.pumpAndSettle();
  }

  String? path() => MagicRouter.instance.currentPath;

  int openBranch(WidgetTester tester) =>
      MagicShell.of(tester.element(find.byType(Scaffold).last)).branch;

  String settings() => MagicStarterConfig.settingsHubRoute();

  final List<String> tabs = <String>['/', '/settings'];

  group('in an app with tab branches', () {
    testWidgets('the list opens in the tab it was opened from and returns', (
      tester,
    ) async {
      await mount(tester, at: settings(), branches: tabs);

      await go(tester, '/support');

      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);
      expect(openBranch(tester), 1);

      await tapBack(tester);

      expect(find.text('settings hub'), findsOneWidget);
      expect(openBranch(tester), 1);
    });

    testWidgets('a thread goes back to the list, then to the hub', (
      tester,
    ) async {
      await mount(tester, at: settings(), branches: tabs);
      await go(tester, '/support');
      await go(tester, '/support/7');

      await tapBack(tester);

      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);

      await tapBack(tester);

      expect(find.text('settings hub'), findsOneWidget);
      expect(openBranch(tester), 1);
    });

    testWidgets('a thread opened from home goes back home', (tester) async {
      await mount(tester, at: '/', branches: tabs);
      await go(tester, '/support/7');

      await tapBack(tester);

      expect(find.text('home page'), findsOneWidget);
      expect(openBranch(tester), 0);
    });

    testWidgets('the list opened by a link falls back to the hub', (
      tester,
    ) async {
      await mount(tester, at: '/support', branches: tabs);

      await tapBack(tester);

      expect(path(), settings());
    });

    testWidgets('a thread opened by a link falls back through the list', (
      tester,
    ) async {
      await mount(tester, at: '/support/7', branches: tabs);

      await tapBack(tester);

      expect(path(), '/support');

      await tapBack(tester);

      expect(path(), settings());
    });

    testWidgets('back from a just created thread skips the form', (
      tester,
    ) async {
      await mount(tester, at: settings(), branches: tabs);
      await go(tester, '/support');
      await go(tester, '/support/new');

      tester
          .widget<MagicStarterSupportCreateForm>(
            find.byType(MagicStarterSupportCreateForm),
          )
          .onCreated(MagicStarterSupportConversation.fromMap(_conversation));
      await tester.pumpAndSettle();
      expect(find.byType(MagicStarterSupportThreadView), findsOneWidget);

      await tapBack(tester);

      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);
    });
  });

  for (final List<String> branches in <List<String>>[tabs, const <String>[]]) {
    testWidgets(
      'an answer after the form was left moves nobody, branches: $branches',
      (tester) async {
        await mount(tester, at: '/support', branches: branches);
        await go(tester, '/support/new');
        final onCreated = tester
            .widget<MagicStarterSupportCreateForm>(
              find.byType(MagicStarterSupportCreateForm),
            )
            .onCreated;
        await tapBack(tester);
        expect(find.byType(MagicStarterSupportCreateForm), findsNothing);

        onCreated(MagicStarterSupportConversation.fromMap(_conversation));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(path(), '/support');
      },
    );
  }

  testWidgets('an answer after another tab was opened moves nobody', (
    tester,
  ) async {
    Config.set('magic_starter.routes.support_prefix', '/settings/support');
    await mount(tester, at: settings(), branches: tabs);
    await go(tester, MagicStarterConfig.supportCreateRoute());
    final onCreated = tester
        .widget<MagicStarterSupportCreateForm>(
          find.byType(MagicStarterSupportCreateForm),
        )
        .onCreated;
    await go(tester, '/');
    expect(openBranch(tester), 0);

    onCreated(MagicStarterSupportConversation.fromMap(_conversation));
    await tester.pumpAndSettle();

    expect(openBranch(tester), 0);
    expect(find.text('home page'), findsOneWidget);
  });

  group('with routes.support_prefix under the settings tab', () {
    testWidgets('list, form and thread open in that tab and go back', (
      tester,
    ) async {
      Config.set('magic_starter.routes.support_prefix', '/settings/support');
      await mount(tester, at: settings(), branches: tabs);

      await go(tester, MagicStarterConfig.supportRoute());
      expect(path(), '/settings/support');
      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);
      expect(openBranch(tester), 1);

      await go(tester, MagicStarterConfig.supportCreateRoute());
      expect(path(), '/settings/support/new');
      expect(find.byType(MagicStarterSupportCreateView), findsOneWidget);
      await tapBack(tester);
      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);

      await go(tester, MagicStarterConfig.supportThreadPath(7));
      expect(path(), '/settings/support/7');
      expect(find.byType(MagicStarterSupportThreadView), findsOneWidget);
      expect(openBranch(tester), 1);
      await tapBack(tester);
      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);

      await tapBack(tester);
      expect(find.text('settings hub'), findsOneWidget);
      expect(openBranch(tester), 1);
    });

    testWidgets('opened from another tab it moves to the settings tab', (
      tester,
    ) async {
      Config.set('magic_starter.routes.support_prefix', '/settings/support');
      await mount(tester, at: '/', branches: tabs);

      await go(tester, MagicStarterConfig.supportRoute());

      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);
      expect(openBranch(tester), 1);

      await tapBack(tester);

      expect(path(), settings());
    });

    testWidgets('a link opens the list in the settings tab', (tester) async {
      Config.set('magic_starter.routes.support_prefix', '/settings/support');
      await mount(tester, at: '/settings/support', branches: tabs);

      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);
      expect(openBranch(tester), 1);
    });
  });

  group('in an app without tab branches', () {
    testWidgets('the list has no back control', (tester) async {
      await mount(tester, at: settings());
      await go(tester, '/support');

      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);
      expect(backControl(), findsNothing);
    });

    testWidgets('a thread goes back to the one list beneath it', (
      tester,
    ) async {
      await mount(tester, at: '/support');
      await go(tester, '/support/7');

      await tapBack(tester);

      expect(find.byType(MagicStarterSupportIndexView), findsOneWidget);
      expect(MagicRouter.instance.routerConfig.canPop(), isFalse);
    });

    testWidgets('a thread opened elsewhere goes back where it came from', (
      tester,
    ) async {
      await mount(tester, at: '/');
      await go(tester, '/support/7');

      await tapBack(tester);

      expect(find.text('home page'), findsOneWidget);
      expect(MagicRouter.instance.routerConfig.canPop(), isFalse);
    });

    testWidgets('a form opened from the help page goes back to it', (
      tester,
    ) async {
      await mount(tester, at: '/support/help');
      await go(tester, '/support/new');

      await tapBack(tester);

      expect(path(), '/support/help');
    });

    testWidgets(
      'the list pushed from a page returns there, not to its parent',
      (tester) async {
        await mount(tester, at: '/');
        MagicRoute.push('/support');
        await tester.pumpAndSettle();

        magicStarterSupportBack(
          tester.element(find.byType(MagicStarterSupportIndexView)),
          settings(),
        );
        await tester.pumpAndSettle();

        expect(find.text('home page'), findsOneWidget);
        expect(find.text('settings hub'), findsNothing);
      },
    );

    testWidgets('a parent further down closes the pages above it', (
      tester,
    ) async {
      await mount(tester, at: '/support');
      MagicRoute.push('/support/help');
      await tester.pumpAndSettle();
      MagicRoute.push('/support/7');
      await tester.pumpAndSettle();

      await tapBack(tester);

      expect(path(), '/support');
      expect(MagicRouter.instance.routerConfig.canPop(), isFalse);
    });

    testWidgets('a link with nothing beneath opens the parent', (tester) async {
      await mount(tester, at: '/support/7');

      await tapBack(tester);

      expect(path(), '/support');
    });
  });
}

const Map<String, dynamic> _conversation = <String, dynamic>{
  'id': 7,
  'number': 107,
  'subject': 'Cannot sign in',
  'source': 'in_app',
  'status': 'open',
  'priority': 'normal',
  'last_activity_at': '2026-10-12T09:30:00+00:00',
  'created_at': '2026-10-12T09:00:00+00:00',
  'has_unread': false,
  'messages': <Map<String, dynamic>>[],
};
