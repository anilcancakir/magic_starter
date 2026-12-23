import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/src/configuration/magic_starter_config.dart';
import 'package:magic_starter/src/http/controllers/concerns/navigates_routes.dart';

/// Bare host exercising [NavigatesRoutes] in isolation, without pulling in a
/// full controller's HTTP/auth surface.
class _TestHost with NavigatesRoutes {
  bool get seesHome => isAtHome;
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    TitleManager.reset();
    MagicRouter.reset();
    Auth.fake();
  });

  tearDown(() {
    Auth.unfake();
  });

  group('NavigatesRoutes.navigateHome', () {
    testWidgets('targets the stored intended URL when one is set', (
      tester,
    ) async {
      final host = _TestHost();
      MagicRoute.page('/', () => const Text('home'));
      MagicRoute.page('/incidents/123', () => const Text('incident'));

      await tester.pumpWidget(
        MaterialApp.router(routerConfig: MagicRouter.instance.routerConfig),
      );
      await tester.pumpAndSettle();

      MagicRouter.instance.setIntendedUrl('/incidents/123');
      host.navigateHome();
      await tester.pumpAndSettle();

      expect(MagicRouter.instance.currentPath, '/incidents/123');
    });

    testWidgets(
      'falls back to the configured home route when no intent is stored',
      (tester) async {
        final host = _TestHost();
        MagicRoute.page('/', () => const Text('home'));
        MagicRoute.page('/monitors', () => const Text('monitors'));

        MagicRouter.instance.setInitialLocation('/monitors');

        await tester.pumpWidget(
          MaterialApp.router(routerConfig: MagicRouter.instance.routerConfig),
        );
        await tester.pumpAndSettle();

        host.navigateHome();
        await tester.pumpAndSettle();

        expect(
          MagicRouter.instance.currentPath,
          MagicStarterConfig.homeRoute(),
        );
      },
    );

    testWidgets(
      'falls back to the configured home route when the stored intent is '
      'poisoned',
      (tester) async {
        final host = _TestHost();
        MagicRoute.page('/', () => const Text('home'));
        MagicRoute.page('/monitors', () => const Text('monitors'));

        MagicRouter.instance.setInitialLocation('/monitors');

        await tester.pumpWidget(
          MaterialApp.router(routerConfig: MagicRouter.instance.routerConfig),
        );
        await tester.pumpAndSettle();

        // Set directly rather than via a deep link parse, to prove
        // navigateHome itself rejects a non-leading-slash value regardless
        // of how it got stored.
        MagicRouter.instance.setIntendedUrl('https://evil.example/x');
        host.navigateHome();
        await tester.pumpAndSettle();

        expect(
          MagicRouter.instance.currentPath,
          MagicStarterConfig.homeRoute(),
        );
      },
    );
  });

  group('NavigatesRoutes.navigateHome over a page pushed on home', () {
    for (final (String form, bool layout) in [
      ('plain', false),
      ('in a layout', true),
    ]) {
      testWidgets('goes back to home ($form)', (tester) async {
        void pages() => MagicRoute.page('/', () => const Text('home-page'));

        MagicRoute.page('/spent', () => const Text('spent-page'));

        layout
            ? MagicRoute.group(
                layout: (Widget child) => Column(children: [child]),
                routes: pages,
              )
            : pages();
        await tester.pumpWidget(
          MaterialApp.router(routerConfig: MagicRouter.instance.routerConfig),
        );
        await tester.pumpAndSettle();
        MagicRoute.push('/spent');
        await tester.pumpAndSettle();
        expect(find.text('spent-page'), findsOneWidget);

        _TestHost().navigateHome();
        await tester.pumpAndSettle();

        expect(find.text('home-page'), findsOneWidget);
        expect(find.text('spent-page'), findsNothing);
        expect(
          MagicRouter
              .instance
              .routerConfig
              .routerDelegate
              .currentConfiguration
              .matches,
          hasLength(1),
          reason: 'home is not stacked on home',
        );
      });
    }
  });

  testWidgets('going home keeps the query home has and the pages before it', (
    tester,
  ) async {
    Config.set('magic_starter.routes.home', '/dashboard?tab=all');
    MagicRoute.page('/', () => const Text('landing'));
    MagicRoute.page('/dashboard', () => const Text('dashboard'));
    MagicRoute.page('/title', () => const Text('title'));
    MagicRoute.page('/spent', () => const Text('spent-page'));
    await tester.pumpWidget(
      MaterialApp.router(routerConfig: MagicRouter.instance.routerConfig),
    );
    await tester.pumpAndSettle();
    for (final String path in [
      '/dashboard?tab=all',
      '/title',
      '/dashboard?tab=2',
    ]) {
      MagicRoute.to(path);
      await tester.pumpAndSettle();
    }
    final int opened = MagicRouter.instance.historyDepth;
    MagicRoute.push('/spent');
    await tester.pumpAndSettle();

    _TestHost().navigateHome();
    await tester.pumpAndSettle();

    expect(
      MagicRouter.instance.routerConfig.state.uri.toString(),
      '/dashboard?tab=2',
    );
    expect(MagicRouter.instance.historyDepth, opened);
  });

  test('a router without a page is not at home', () {
    MagicRoute.page('/', () => const Text('home'));

    expect(_TestHost().seesHome, isFalse);
  });

  group('MagicStarterNextPath', () {
    tearDown(() => MagicRouter.instance.pullIntendedUrl());

    test('accepts an in-app path, its query and its fragment', () {
      final List<String> accepted = [
        '/',
        '/monitors',
        '/monitors/42/edit',
        '/connect?code=clm_abc',
        '/search?q=a..b',
        '/docs#install',
        '/a.b/c..d/...',
        '/şirket/ayarlar?q=çğü',
        '/日本',
        '/${'a' * 511}',
      ];

      for (final String path in accepted) {
        expect(MagicStarterNextPath.parse(path), path, reason: path);
      }
    });

    test('refuses anything that is not one in-app path', () {
      final List<String?> refused = [
        null,
        '',
        'monitors',
        'https://evil.example/x',
        '//evil.example/x',
        '///evil.example',
        r'/\evil.example',
        r'/a\b',
        '/a b',
        '/a\tb',
        '/a\nb',
        '/a\u0000b',
        '/a\u007fb',
        // What the server's `SameAppPath` refuses as `\p{C}` and `\p{Z}`:
        // a C1 control, bidi and zero-width format characters, a BOM, a
        // private-use and an unassigned code point, and Unicode separators.
        for (final int codePoint in [
          0x0085,
          0x202E,
          0x200B,
          0xFEFF,
          0xE000,
          0x0378,
          0x00A0,
          0x2028,
          0x3000,
        ])
          '/a${String.fromCharCode(codePoint)}b',
        ' /monitors',
        '/../admin',
        '/a/../b',
        '/a/..',
        '/a/%2e%2e/b',
        '/a/.%2E/b',
        '/${'a' * 512}',
      ];

      for (final String? path in refused) {
        expect(MagicStarterNextPath.parse(path), isNull, reason: path);
      }
    });

    test('remember stores a valid path as the intended url', () {
      MagicStarterNextPath.remember('/monitors/42');

      expect(MagicRouter.instance.pullIntendedUrl(), '/monitors/42');
    });

    test('remember ignores an invalid path and keeps any stored intent', () {
      MagicRouter.instance.setIntendedUrl('/teams');

      MagicStarterNextPath.remember('//evil.example');
      MagicStarterNextPath.remember(null);

      expect(MagicRouter.instance.pullIntendedUrl(), '/teams');
    });
  });
}
