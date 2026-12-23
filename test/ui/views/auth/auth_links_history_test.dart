import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The package's shipped English catalogue, flattened to the dotted keys
/// `trans()` reads, so a key the screen uses that the stub lacks renders raw
/// and fails here.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final Map<String, dynamic> stub = jsonDecode(
      File('assets/stubs/install/en.stub').readAsStringSync(),
    ) as Map<String, dynamic>;
    final Map<String, dynamic> flat = {};

    void walk(String prefix, Map<String, dynamic> node) {
      for (final MapEntry<String, dynamic> entry in node.entries) {
        final String key = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
        final Object? value = entry.value;
        if (value is Map<String, dynamic>) {
          walk(key, value);
        } else {
          flat[key] = value;
        }
      }
    }

    walk('', stub);

    return flat;
  }
}

/// Walking the links between the guest pages must not pile them up behind
/// Back: sign in and sign up swap places, and a password page sits one step
/// above the sign-in page it was opened from.
void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    TitleManager.reset();
    MagicRouter.reset();
    Auth.fake();
    Kernel.flush();
    Kernel.register('guest', _Open.new);
    Magic.singleton('log', LogManager.new);
    Config.set('magic_starter.features.registration', true);
    Magic.singleton('magic_starter', MagicStarterManager.new);
    Magic.put(MagicStarterAuthController());
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    Auth.unfake();
    Kernel.flush();
    Translator.reset();
    MagicRouter.reset();
  });

  String location() => MagicRouter.instance.currentPath ?? '';

  /// Mounts the app on `/from` and opens the sign-in from it, as a tap would.
  Future<void> openSignIn(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 2400);
    addTearDown(tester.view.reset);
    // The test font draws every glyph as a square, too wide for the rows.
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    MagicRoute.page('/', () => const Text('home'));
    MagicRoute.page('/from', () => const Text('from'));
    registerMagicStarterAuthRoutes();
    MagicRouter.instance.setInitialLocation('/from');

    await tester.pumpWidget(
      WindTheme(
        data: WindThemeData(),
        child: MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
        ),
      ),
    );
    await tester.pumpAndSettle();
    MagicRoute.to('/auth/login');
    await tester.pumpAndSettle();
    expect(location(), '/auth/login');
  }

  Future<void> follow(WidgetTester tester, String words, String to) async {
    await tester.tap(find.text(trans(words)).last);
    await tester.pumpAndSettle();
    expect(location(), to);
  }

  Future<void> back(WidgetTester tester) async {
    MagicRoute.back(fallback: '/');
    await tester.pumpAndSettle();
  }

  testWidgets('Back leaves sign up for the page the sign-in came from', (
    tester,
  ) async {
    await openSignIn(tester);
    await follow(tester, 'auth.sign_up', '/auth/register');

    await back(tester);

    expect(location(), '/from');
  });

  testWidgets('walking to sign up and back leaves one step', (tester) async {
    await openSignIn(tester);
    for (int i = 0; i < 2; i++) {
      await follow(tester, 'auth.sign_up', '/auth/register');
      await follow(tester, 'auth.sign_in', '/auth/login');
    }

    await back(tester);

    expect(location(), '/from');
  });

  testWidgets('Back on the password page returns to the sign-in, then to the '
      'page it came from', (tester) async {
    await openSignIn(tester);
    await follow(tester, 'auth.forgot_password', '/auth/forgot-password');

    await back(tester);
    expect(location(), '/auth/login');

    await back(tester);
    expect(location(), '/from');
  });

  testWidgets('the password page\'s own link to the sign-in adds no step', (
    tester,
  ) async {
    await openSignIn(tester);
    for (int i = 0; i < 2; i++) {
      await follow(tester, 'auth.forgot_password', '/auth/forgot-password');
      await follow(tester, 'auth.back_to_login', '/auth/login');
    }

    await back(tester);

    expect(location(), '/from');
  });
}

/// Lets every page of the guest group through.
class _Open extends MagicMiddleware {
  @override
  Future<void> handle(void Function() next) async => next();
}
