import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/http/controllers/concerns/completes_sign_in.dart';

/// Bare host exercising [CompletesSignIn] without a controller's state.
///
/// Logs `home` into [events] so a test can order the navigation against the
/// platform calls recorded beside it.
class _TestHost with NavigatesRoutes, CompletesSignIn {
  _TestHost([this.events]);

  final List<String>? events;

  @override
  void navigateHome() {
    events?.add('home');
    super.navigateHome();
  }
}

/// A session answer the way `POST /auth/login` and `POST /auth/guest` send it.
Map<String, dynamic> _sessionBody() {
  return {
    'data': {
      'token': 'session-token',
      'user': {'id': 7, 'name': 'Alice'},
    },
  };
}

/// A session answer of a sign-in that cancelled a scheduled deletion.
Map<String, dynamic> _cancelledDeletionBody() {
  final Map<String, dynamic> body = _sessionBody();
  (body['data'] as Map<String, dynamic>)['deletion_cancelled'] = true;

  return body;
}

/// Keeps `Auth.login` pending, so frames run while the session already exists,
/// as they do while a real guard writes its cache.
class _HoldLogin extends MagicListener<AuthLogin> {
  _HoldLogin(this.gate);

  final Completer<void> gate;

  @override
  Future<void> handle(AuthLogin event) => gate.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Auth.fake();
  });

  tearDown(() {
    Auth.unfake();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.textInput, null);
  });

  /// Records every `TextInput.finishAutofillContext` call into [events] as
  /// `finishAutofillContext(<shouldSave>)`.
  void recordAutofillCalls(List<String> events) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.textInput, (call) async {
          if (call.method == 'TextInput.finishAutofillContext') {
            events.add('finishAutofillContext(${call.arguments})');
          }

          return null;
        });
  }

  /// Mounts a router sitting on `/monitors`, away from the home route, so a
  /// navigation home is observable.
  Future<void> pumpRouterAwayFromHome(WidgetTester tester) async {
    MagicRoute.page('/', () => const Text('home'));
    MagicRoute.page('/monitors', () => const Text('monitors'));
    MagicRouter.instance.setInitialLocation('/monitors');

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('CompletesSignIn.completeSignIn', () {
    testWidgets('signs in and goes home by default', (tester) async {
      await pumpRouterAwayFromHome(tester);

      final concluded = await _TestHost().completeSignIn(_sessionBody());
      await tester.pumpAndSettle();

      expect(concluded, isTrue);
      expect(Auth.check(), isTrue);
      expect(MagicRouter.instance.currentPath, '/');
    });

    testWidgets('signs in without moving the viewer when navigate is false', (
      tester,
    ) async {
      await pumpRouterAwayFromHome(tester);
      MagicRouter.instance.setIntendedUrl('/monitors');

      final concluded = await _TestHost().completeSignIn(
        _sessionBody(),
        navigate: false,
      );
      await tester.pumpAndSettle();

      expect(concluded, isTrue);
      expect(Auth.check(), isTrue);
      expect(MagicRouter.instance.currentPath, '/monitors');
      // The intended url is the next interactive sign-in's to read.
      expect(MagicRouter.instance.pullIntendedUrl(), '/monitors');
    });

    test('a body without a session concludes nothing', () async {
      final concluded = await _TestHost().completeSignIn({
        'data': {
          'user': {'id': 7},
        },
      }, navigate: false);

      expect(concluded, isFalse);
      expect(Auth.check(), isFalse);
    });

    for (final (String shape, Map<String, dynamic> body) in [
      ('no token', {'two_factor': true}),
      ('an empty token', {'two_factor': true, 'two_factor_token': ''}),
      ('a numeric token', {'two_factor': true, 'two_factor_token': 123}),
      (
        'a nested answer with a numeric token',
        {
          'data': {'two_factor': true, 'two_factor_token': 123},
        },
      ),
    ]) {
      test('a two-factor answer with $shape concludes nothing', () async {
        // The challenge cannot be answered without the token, so opening it
        // would strand the user on a form that always fails.
        final concluded = await _TestHost().completeSignIn(
          body,
          navigate: false,
        );

        expect(concluded, isFalse);
      });
    }

    test('a two-factor answer saves no credentials', () async {
      final events = <String>[];
      recordAutofillCalls(events);

      await _TestHost(
        events,
      ).completeSignIn({'two_factor': true, 'two_factor_token': 'challenge'});

      expect(events, isEmpty);
    });
  });

  group('CompletesSignIn.completeSignIn stillWanted', () {
    const String toast = 'social.deletion_cancelled';

    Map<String, dynamic> cancelledDeletion() {
      final Map<String, dynamic> body = _sessionBody();
      (body['data'] as Map<String, dynamic>)['deletion_cancelled'] = true;

      return body;
    }

    testWidgets('a withdrawn sign-in keeps the session and the deletion '
        'notice and skips only the navigation', (tester) async {
      await pumpRouterAwayFromHome(tester);

      final concluded = await _TestHost().completeSignIn(
        cancelledDeletion(),
        stillWanted: () => false,
      );
      await tester.pump();

      expect(concluded, isTrue);
      expect(Auth.check(), isTrue);
      expect(find.text(toast), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(MagicRouter.instance.currentPath, '/monitors');
    });

    for (final String home in ['/', '/dashboard/', '/dashboard?tab=all']) {
      testWidgets('a sign-in whose page the guest redirect closed still goes '
          'where the viewer was headed (home $home)', (tester) async {
        Config.set('magic_starter.routes.home', home);
        MagicRoute.page('/dashboard', () => const Text('dashboard'));
        await pumpRouterAwayFromHome(tester);
        MagicRoute.to(home);
        await tester.pumpAndSettle();
        MagicRouter.instance.setIntendedUrl('/monitors');

        await _TestHost().completeSignIn(
          _sessionBody(),
          stillWanted: () => false,
        );
        await tester.pumpAndSettle();

        expect(MagicRouter.instance.currentPath, '/monitors');
        expect(MagicRouter.instance.hasIntendedUrl, isFalse);
      });
    }

    testWidgets('a viewer who left for another page stays there, and the '
        'intended url waits', (tester) async {
      await pumpRouterAwayFromHome(tester);
      MagicRouter.instance.setIntendedUrl('/');

      await _TestHost().completeSignIn(
        _sessionBody(),
        stillWanted: () => false,
      );
      await tester.pumpAndSettle();

      expect(MagicRouter.instance.currentPath, '/monitors');
      expect(MagicRouter.instance.hasIntendedUrl, isTrue);
    });

    testWidgets('a wanted sign-in toasts and goes home as without it', (
      tester,
    ) async {
      await pumpRouterAwayFromHome(tester);

      final concluded = await _TestHost().completeSignIn(
        cancelledDeletion(),
        stillWanted: () => true,
      );
      await tester.pump();

      expect(concluded, isTrue);
      expect(Auth.check(), isTrue);
      expect(find.text(toast), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(MagicRouter.instance.currentPath, '/');
    });
  });

  group('CompletesSignIn.completeSignIn with a deletion_cancelled route', () {
    const String page = '/welcome-back';
    const String toast = 'social.deletion_cancelled';

    setUp(() {
      Config.set('magic_starter.routes.deletion_cancelled', page);
    });

    /// Mounts a router on `/monitors`, so staying put and going home differ.
    Future<void> pumpApp(WidgetTester tester) async {
      MagicRoute.page(page, () => const Text('welcome back'));
      await pumpRouterAwayFromHome(tester);
    }

    testWidgets('lands on the page without a toast', (tester) async {
      await pumpApp(tester);

      final concluded = await _TestHost().completeSignIn(
        _cancelledDeletionBody(),
      );
      await tester.pumpAndSettle();

      expect(concluded, isTrue);
      expect(Auth.check(), isTrue);
      expect(MagicRouter.instance.currentPath, page);
      expect(find.text(toast), findsNothing);
    });

    testWidgets('leaves the intended url for a later sign-in', (tester) async {
      await pumpApp(tester);
      MagicRouter.instance.setIntendedUrl('/monitors');

      await _TestHost().completeSignIn(_cancelledDeletionBody());
      await tester.pumpAndSettle();

      expect(MagicRouter.instance.currentPath, page);
      expect(MagicRouter.instance.pullIntendedUrl(), '/monitors');
    });

    testWidgets('a sign-in that cancelled nothing goes home', (tester) async {
      await pumpApp(tester);

      await _TestHost().completeSignIn(_sessionBody());
      await tester.pumpAndSettle();

      expect(MagicRouter.instance.currentPath, '/');
      expect(find.text(toast), findsNothing);
    });

    testWidgets('a two-factor answer opens the challenge', (tester) async {
      MagicRoute.page(
        MagicStarterConfig.twoFactorChallengeRoute(),
        () => const Text('challenge'),
      );
      await pumpApp(tester);

      await _TestHost().completeSignIn({
        'data': {
          'two_factor': true,
          'two_factor_token': 'challenge',
          'deletion_cancelled': true,
        },
      });
      await tester.pumpAndSettle();

      expect(
        MagicRouter.instance.currentPath,
        MagicStarterConfig.twoFactorChallengeRoute(),
      );
      expect(Auth.check(), isFalse);
    });

    testWidgets('navigate false stays put and keeps the toast', (tester) async {
      await pumpApp(tester);

      await _TestHost().completeSignIn(
        _cancelledDeletionBody(),
        navigate: false,
      );
      await tester.pump();

      expect(find.text(toast), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(MagicRouter.instance.currentPath, '/monitors');
    });

    testWidgets('a sign-in left before the session opens stays put and keeps '
        'the toast', (tester) async {
      await pumpApp(tester);

      await _TestHost().completeSignIn(
        _cancelledDeletionBody(),
        stillWanted: () => false,
      );
      await tester.pump();

      expect(find.text(toast), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(MagicRouter.instance.currentPath, '/monitors');
    });

    group('behind the guest middleware', () {
      setUp(() {
        Kernel.registerAll({'guest': () => RedirectIfAuthenticated()});
      });

      tearDown(() {
        EventDispatcher.instance.clear();
        Kernel.flush();
        Http.unfake();
      });

      /// Holds `Auth.login` until the answer is completed. Called from a test
      /// body: a completer made in `setUp` lives outside the fake async zone,
      /// where no pump ever runs its callbacks.
      Completer<void> holdLogin() {
        final Completer<void> gate = Completer<void>();
        Event.listen<AuthLogin>(() => _HoldLogin(gate));

        return gate;
      }

      Future<void> pumpRoutes(WidgetTester tester, String location) async {
        MagicRoute.page('/', () => const Text('home'));
        MagicRoute.page(page, () => const Text('welcome back'));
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

      void expectOnlyThePage(WidgetTester tester) {
        final router = MagicRouter.instance.routerConfig;

        expect(MagicRouter.instance.currentPath, page);
        expect(find.text('welcome back'), findsOneWidget);
        expect(
          router.routerDelegate.currentConfiguration.matches,
          hasLength(1),
        );
        expect(router.canPop(), isFalse);
        expect(find.text(toast), findsNothing);
      }

      testWidgets('the password sign-in ends on the page after the guest '
          'redirect moved home first', (tester) async {
        MagicRoute.group(
          middleware: ['guest'],
          routes: () => MagicRoute.page(
            MagicStarterConfig.loginRoute(),
            () => const Text('login'),
          ),
        );
        Http.fake((request) => Http.response(_cancelledDeletionBody(), 200));
        final controller = MagicStarterAuthController();
        final Completer<void> gate = holdLogin();
        await pumpRoutes(tester, MagicStarterConfig.loginRoute());

        final Future<void> signIn = controller.doLogin(
          email: 'ada@example.com',
          password: 'secret',
        );
        await tester.pumpAndSettle();
        expect(find.text('home'), findsOneWidget);

        gate.complete();
        await signIn;
        await tester.pumpAndSettle();

        expect(controller.isError, isFalse);
        expectOnlyThePage(tester);
        controller.dispose();
      });

      testWidgets('the two-factor challenge ends on the page', (tester) async {
        MagicRoute.group(
          middleware: ['guest'],
          routes: () => MagicRoute.page(
            MagicStarterConfig.twoFactorChallengeRoute(),
            () => const Text('challenge'),
          ),
        );
        Http.fake((request) => Http.response(_cancelledDeletionBody(), 200));
        final controller = MagicStarterAuthController();
        addTearDown(controller.dispose);
        await pumpRoutes(tester, MagicStarterConfig.twoFactorChallengeRoute());

        await controller.doTwoFactorChallenge(
          twoFactorToken: 'challenge',
          code: '123456',
        );
        await tester.pumpAndSettle();

        expect(Auth.check(), isTrue);
        expectOnlyThePage(tester);
      });

      testWidgets('the one-time code sign-in ends on the page after the guest '
          'redirect closed its screen mid-login', (tester) async {
        Config.set('magic_starter.features.phone_otp', true);
        Http.fake((request) => Http.response(_cancelledDeletionBody(), 200));
        registerMagicStarterAuthRoutes();
        final Completer<void> gate = holdLogin();
        await pumpRoutes(tester, '${MagicStarterConfig.authPrefix()}/otp');
        final controller = MagicStarterOtpController.instance;

        final Future<void> signIn = controller.verifyOtp(
          phone: '+905301234567',
          code: '123456',
        );
        await tester.pumpAndSettle();
        expect(find.text('home'), findsOneWidget);

        gate.complete();
        await signIn;
        await tester.pumpAndSettle();

        expect(Auth.check(), isTrue);
        expectOnlyThePage(tester);
      });

      testWidgets('the one-time code sign-in ends on the page when its screen '
          'is still open', (tester) async {
        Config.set('magic_starter.features.phone_otp', true);
        Http.fake((request) => Http.response(_cancelledDeletionBody(), 200));
        await pumpRoutes(tester, '/');
        final controller = MagicStarterOtpController.instance;

        await controller.verifyOtp(phone: '+905301234567', code: '123456');
        await tester.pumpAndSettle();

        expectOnlyThePage(tester);
      });
    });
  });

  group('CompletesSignIn.completeSignIn autofill', () {
    testWidgets('commits the autofill context once, before going home', (
      tester,
    ) async {
      await pumpRouterAwayFromHome(tester);
      final events = <String>[];
      recordAutofillCalls(events);

      await _TestHost(events)
          .completeSignIn(_sessionBody(), saveCredentials: true);
      await tester.pumpAndSettle();

      expect(events, ['finishAutofillContext(true)', 'home']);
    });

    testWidgets('a sign-in without typed credentials saves nothing', (
      tester,
    ) async {
      // A provider or a one-time code signs in while the login form's group
      // may still hold a half-typed password that never worked.
      await pumpRouterAwayFromHome(tester);
      final events = <String>[];
      recordAutofillCalls(events);

      await _TestHost(events).completeSignIn(_sessionBody());
      await tester.pumpAndSettle();

      expect(events, ['home']);
    });

    testWidgets('a background session never saves credentials', (tester) async {
      await pumpRouterAwayFromHome(tester);
      final events = <String>[];
      recordAutofillCalls(events);

      await _TestHost(events).completeSignIn(_sessionBody(), navigate: false);
      await tester.pumpAndSettle();

      expect(events, isEmpty);
    });

    test('a body without a session saves no credentials', () async {
      final events = <String>[];
      recordAutofillCalls(events);

      final concluded = await _TestHost(events).completeSignIn({
        'data': {
          'user': {'id': 7},
        },
      });

      expect(concluded, isFalse);
      expect(events, isEmpty);
    });
  });
}
