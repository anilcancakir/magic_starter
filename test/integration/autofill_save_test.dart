import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// How long one keychain write takes here: several frames.
const Duration _writeTime = Duration(milliseconds: 100);

/// A vault whose writes outlast a frame, as a platform keychain's can.
class _SlowVault extends FakeVaultService {
  @override
  Future<void> put(String key, String value) async {
    await Future<void>.delayed(_writeTime);
    await super.put(key, value);
  }
}

/// Short link copy: a raw key is wider than the card in the test font.
class _ShortCopyLoader implements TranslationLoader {
  const _ShortCopyLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async => <String, dynamic>{
    'auth.dont_have_account': 'New?',
    'auth.sign_up': 'Join',
    'auth.already_have_account': 'Member?',
    'auth.sign_in': 'Enter',
  };
}

/// The guard notifies the router before it finishes caching the user, so the
/// guest redirect takes the form, and its autofill group, off the screen while
/// `Auth.login` is still running. These tests run the real guard, router and
/// middleware, because a fake guard has no such window.
void main() {
  late _SlowVault vault;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    setUpMagicStarterForTests();
    Log.fake();
    Translator.instance.setLoader(const _ShortCopyLoader());
    await Translator.instance.setLocale(const Locale('en'));

    vault = _SlowVault();
    Magic.singleton('vault', () => vault);

    Config.set('auth', {
      'defaults': {'guard': 'api'},
      'guards': {
        'api': {'driver': 'bearer'},
      },
    });
    Magic.singleton('auth', AuthManager.new);
    Auth.manager.forgetGuards();

    Config.set('magic_starter.features.registration', true);
    Kernel.registerAll({
      'guest': () => RedirectIfAuthenticated(),
      'auth': () => EnsureAuthenticated(),
    });
  });

  tearDown(() {
    Auth.manager.forgetGuards();
    EventDispatcher.instance.clear();
    Http.unfake();
    Log.unfake();
    Translator.reset();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  /// Opens [location] on the real router, with [answer] for every request.
  Future<void> open(
    WidgetTester tester,
    String location, {
    required MagicResponse answer,
  }) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Http.fake((MagicRequest request) => answer);
    MagicRoute.page('/', () => const Text('home-page'));
    registerMagicStarterAuthRoutes();
    MagicRouter.instance.setInitialLocation(location);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Types [values] into the page's fields, top to bottom, and submits.
  Future<void> submit(
    WidgetTester tester,
    List<String> values,
    String buttonLabel,
  ) async {
    for (final (int index, String value) in values.indexed) {
      await tester.enterText(find.byType(EditableText).at(index), value);
    }
    await tester.pump();
    tester.testTextInput.log.clear();

    await tester.tap(find.widgetWithText(MSButton, buttonLabel));
    // Frame by frame, so the redirect can land inside a vault write.
    for (int frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
  }

  /// The `shouldSave` of every autofill context the platform saw finished.
  List<Object?> finished(WidgetTester tester) => tester.testTextInput.log
      .where((call) => call.method == 'TextInput.finishAutofillContext')
      .map((call) => call.arguments)
      .toList();

  MagicResponse session() => Http.response({
    'data': {
      'token': 'session-token',
      'user': {'id': 7, 'name': 'Ada', 'email': 'ada@example.com'},
    },
  });

  const List<String> credentials = ['ada@example.com', 'secret-password'];

  testWidgets('a sign-in offers the password before the guest redirect '
      'cancels the form', (tester) async {
    await open(tester, MagicStarterConfig.loginRoute(), answer: session());

    await submit(tester, credentials, trans('auth.login_title'));

    expect(find.text('home-page'), findsOneWidget);
    expect(finished(tester), [true, false]);
  });

  testWidgets('a sign-up offers the password before the guest redirect '
      'cancels the form', (tester) async {
    await open(tester, '/auth/register', answer: session());

    await submit(tester, [
      'Ada',
      ...credentials,
      'secret-password',
    ], trans('auth.register_title'));

    expect(find.text('home-page'), findsOneWidget);
    expect(finished(tester), [true, false]);
  });

  testWidgets('a sign-in the device cannot store still offers the password', (
    tester,
  ) async {
    // The server accepted the password, so it is worth saving even though the
    // keychain refused the session.
    vault.throwOnPut();
    await open(tester, MagicStarterConfig.loginRoute(), answer: session());

    await submit(tester, credentials, trans('auth.login_title'));

    expect(Auth.check(), isFalse);
    expect(find.text('home-page'), findsNothing);
    expect(finished(tester), [true]);
  });

  testWidgets('a two-factor challenge offers nothing', (tester) async {
    Config.set('magic_starter.features.two_factor', true);
    await open(
      tester,
      MagicStarterConfig.loginRoute(),
      answer: Http.response({
        'two_factor': true,
        'two_factor_token': 'challenge',
      }),
    );

    await submit(tester, credentials, trans('auth.login_title'));

    expect(
      MagicRouter.instance.currentPath,
      MagicStarterConfig.twoFactorChallengeRoute(),
    );
    expect(finished(tester), isNot(contains(true)));
  });

  testWidgets('a refused sign-in offers nothing', (tester) async {
    await open(
      tester,
      MagicStarterConfig.loginRoute(),
      answer: Http.response({'message': 'Wrong password.'}, 401),
    );

    await submit(tester, credentials, trans('auth.login_title'));

    expect(find.text('home-page'), findsNothing);
    expect(finished(tester), isEmpty);
  });
}
