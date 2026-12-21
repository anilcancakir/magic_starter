import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
