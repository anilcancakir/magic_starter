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

  /// Opens [path] over the page on screen, as a link would.
  Future<void> open(WidgetTester tester, String path) async {
    MagicRoute.to(path);
    await tester.pumpAndSettle();
    expect(location(), Uri.parse(path).path);
  }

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
    await open(tester, '/auth/login');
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

  for (final String path in <String>[
    '/auth/login',
    '/auth/register',
    '/auth/otp',
  ]) {
    testWidgets('$path opens as the platform does, its back swipe included', (
      tester,
    ) async {
      Config.set('magic_starter.features.phone_otp', true);
      addTearDown(() => Config.set('magic_starter.features.phone_otp', false));
      await openSignIn(tester);
      await open(tester, '/from');
      MagicRoute.push(path);
      await tester.pumpAndSettle();
      expect(location(), path);

      final TestGesture swipe = await tester.startGesture(
        const Offset(2, 1200),
      );
      for (int i = 0; i < 4; i++) {
        await swipe.moveBy(const Offset(200, 0));
        await tester.pump();
      }
      await swipe.up();
      await tester.pumpAndSettle();

      expect(location(), '/from');
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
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

  testWidgets('the sent page\'s button to the sign-in adds no step', (
    tester,
  ) async {
    Http.fake((_) => Http.response({'data': null, 'message': 'Sent.'}));
    await openSignIn(tester);
    await follow(tester, 'auth.forgot_password', '/auth/forgot-password');
    await tester.enterText(find.byType(EditableText), 'alice@example.com');
    await tester.tap(find.text(trans('auth.send_reset_link')));
    await tester.pumpAndSettle();
    expect(find.text(trans('auth.reset_link_sent_title')), findsOneWidget);
    await follow(tester, 'auth.back_to_login', '/auth/login');

    await back(tester);

    expect(location(), '/from');
  });

  testWidgets('a used reset link is not behind the sign-in', (tester) async {
    Http.fake((_) => Http.response({'data': null, 'message': 'Reset.'}));
    await openSignIn(tester);
    await open(
      tester,
      '/auth/reset-password?token=t&email=alice%40example.com',
    );
    final Finder fields = find.byType(EditableText);
    await tester.enterText(fields.at(1), 'correct horse 42');
    await tester.enterText(fields.at(2), 'correct horse 42');
    await tester.tap(find.text(trans('auth.reset_password_button')).last);
    await tester.pumpAndSettle();
    await follow(tester, 'auth.back_to_login', '/auth/login');

    await back(tester);

    expect(location(), '/from');
  });

  testWidgets('a used verification link is not behind the sign-in', (
    tester,
  ) async {
    Config.set('magic_starter.features.email_verification', true);
    Kernel.register('auth', EnsureAuthenticated.new);
    addTearDown(
      () => Config.set('magic_starter.features.email_verification', false),
    );
    Http.fake((_) => Http.response({'message': 'Expired.'}, 403));
    await openSignIn(tester);
    await open(tester, '/auth/verify-email?id=1&hash=h&expires=1&signature=s');
    await follow(tester, 'auth.back_to_login', '/auth/login');

    await back(tester);

    expect(location(), '/from');
  });

  testWidgets('the code page\'s link to the sign-in adds no step', (
    tester,
  ) async {
    Config.set('magic_starter.features.phone_otp', true);
    addTearDown(() => Config.set('magic_starter.features.phone_otp', false));
    await openSignIn(tester);
    await open(tester, '/auth/otp');
    await follow(tester, 'auth.back_to_login', '/auth/login');

    await back(tester);

    expect(location(), '/from');
  });

  testWidgets('a sign-up answered without a session is not behind the '
      'sign-in', (tester) async {
    Http.fake((_) => Http.response({'data': null, 'message': 'Verify.'}));
    await openSignIn(tester);
    await follow(tester, 'auth.sign_up', '/auth/register');
    await MagicStarterAuthController.instance.doRegister(
      name: 'Alice',
      email: 'alice@example.com',
      password: 'correct horse 42',
      passwordConfirmation: 'correct horse 42',
    );
    await tester.pumpAndSettle();
    expect(location(), '/auth/login');

    await back(tester);

    expect(location(), '/from');
  });

  testWidgets('a finished sign-in is left out of the way back', (tester) async {
    await openSignIn(tester);

    MagicStarterAuthController.instance.navigateHome();
    await tester.pumpAndSettle();
    expect(location(), '/');

    await back(tester);
    expect(location(), '/from');
  });

  testWidgets('going home after a sign-in keeps the pages opened since home', (
    tester,
  ) async {
    await openSignIn(tester);
    await open(tester, '/');
    await open(tester, '/from');
    await open(tester, '/auth/login');
    final int opened = MagicRouter.instance.historyDepth;

    MagicStarterAuthController.instance.navigateHome();
    await tester.pumpAndSettle();
    expect(location(), '/');
    expect(MagicRouter.instance.historyDepth, opened);

    await back(tester);
    expect(location(), '/from');
  });

  testWidgets('going home from home changes nothing', (tester) async {
    await openSignIn(tester);
    await open(tester, '/');
    final int opened = MagicRouter.instance.historyDepth;

    MagicStarterAuthController.instance.navigateHome();
    await tester.pumpAndSettle();

    expect(location(), '/');
    expect(MagicRouter.instance.historyDepth, opened);
  });

  testWidgets('a sign-in that returns to the page it was asked from adds '
      'nothing to the way back', (tester) async {
    await openSignIn(tester);
    MagicRouter.instance.setIntendedUrl('/from');

    MagicStarterAuthController.instance.navigateHome();
    await tester.pumpAndSettle();

    expect(location(), '/from');
    expect(MagicRouter.instance.historyDepth, 0);
  });
}

/// Lets every page of the guest group through.
class _Open extends MagicMiddleware {
  @override
  Future<void> handle(void Function() next) async => next();
}
