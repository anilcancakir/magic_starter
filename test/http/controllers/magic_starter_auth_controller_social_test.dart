import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// The package's shipped social copy, so an assertion on rendered copy is an
/// assertion about what a host installs rather than a literal typed here.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader();

  /// The stub's `social` section under the dotted keys `trans()` reads; the
  /// translator does not flatten a loader's nested maps.
  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final stub = jsonDecode(
      File('assets/stubs/install/en.stub').readAsStringSync(),
    ) as Map<String, dynamic>;
    final social = stub['social'] as Map<String, dynamic>;

    return {
      for (final entry in social.entries) 'social.${entry.key}': entry.value,
    };
  }
}

/// A bridge that answers [signIn] with a scripted body or failure.
class _FakeSocialAuth implements MagicStarterSocialAuth {
  _FakeSocialAuth({this.body, this.failure, this.gate});

  /// When set, [signIn] stays pending until the test completes it.
  final Completer<Map<String, dynamic>>? gate;

  final Map<String, dynamic>? body;
  final MagicStarterSocialException? failure;
  final List<String> signInCalls = [];

  @override
  List<String> providers() => const ['google'];

  @override
  String label(String provider) => 'Google';

  @override
  Widget icon(String provider) => const SizedBox();

  @override
  Future<Map<String, dynamic>> signIn(String provider) async {
    signInCalls.add(provider);
    if (gate != null) return gate!.future;
    final failure = this.failure;
    if (failure != null) throw failure;

    return body!;
  }

  @override
  Future<Future<Map<String, dynamic>> Function()> beginConnect(
    String provider,
    Map<String, String> proof,
  ) => throw UnimplementedError();

  @override
  Future<String> confirm(String provider) => throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

/// A bridge that hands every [signIn] call its own pending flow, in call order.
class _QueuedSocialAuth extends _FakeSocialAuth {
  _QueuedSocialAuth() : flows = [];

  final List<Completer<Map<String, dynamic>>> flows;

  @override
  List<String> providers() => const ['google', 'apple'];

  @override
  Future<Map<String, dynamic>> signIn(String provider) {
    signInCalls.add(provider);
    final flow = Completer<Map<String, dynamic>>();
    flows.add(flow);

    return flow.future;
  }
}

/// A bridge that also sends the app's own sign-up fields.
class _ExtraSocialAuth extends _FakeSocialAuth
    implements MagicStarterSocialSignInExtra {
  _ExtraSocialAuth({super.body});

  final List<Map<String, Object>> extras = [];

  @override
  Future<Map<String, dynamic>> signInWithExtra(
    String provider,
    Map<String, Object> extra,
  ) async {
    extras.add(extra);

    return body!;
  }
}

void main() {
  late MagicStarterAuthController controller;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Magic.singleton('log', () => LogManager());
    Config.set('logging', {
      'default': 'console',
      'channels': {
        'console': {'driver': 'console', 'level': 'debug'},
      },
    });
    setUpMagicStarterForTests();
    Auth.fake();
    Http.fake();
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
    controller = MagicStarterAuthController();
  });

  tearDown(() {
    controller.dispose();
    Auth.unfake();
    Http.unfake();
  });

  /// Mounts a router on the login page so navigation and toasts are real.
  ///
  /// [WindTheme] sits above the app because a toast is inserted into the
  /// Navigator's overlay, a sibling of the routed pages.
  Future<void> mountOnLogin(WidgetTester tester) async {
    MagicRoute.page('/', () => const Text('home'));
    MagicRoute.page(MagicStarterConfig.loginRoute(), () => const Text('login'));
    MagicRoute.page(
      MagicStarterConfig.twoFactorChallengeRoute(),
      () => const Text('challenge'),
    );
    MagicRouter.instance.setInitialLocation(MagicStarterConfig.loginRoute());

    await tester.pumpWidget(
      WindTheme(
        data: WindThemeData(),
        child: MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Lets the toast's auto-dismiss timer run out so no timer outlives a case.
  Future<void> flushToast(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  group('doSocialSignIn extra sign-up fields', () {
    const Map<String, dynamic> challenge = {
      'two_factor': true,
      'two_factor_token': 't',
    };

    test('reach a bridge that sends them, without the nulls', () async {
      final bridge = _ExtraSocialAuth(body: challenge);
      MagicStarter.useSocialAuth(bridge);

      await controller.doSocialSignIn(
        'google',
        extra: {'referral_code': 'ABC', 'source': null},
      );

      expect(bridge.extras, [
        {'referral_code': 'ABC'},
      ]);
      expect(bridge.signInCalls, isEmpty);
    });

    test('nothing to send takes the plain sign-in', () async {
      final bridge = _ExtraSocialAuth(body: challenge);
      MagicStarter.useSocialAuth(bridge);

      await controller.doSocialSignIn('google', extra: {'source': null});

      expect(bridge.signInCalls, ['google']);
      expect(bridge.extras, isEmpty);
    });

    test('a bridge that cannot send them is a mistake of the app', () async {
      final bridge = _FakeSocialAuth(body: challenge);
      MagicStarter.useSocialAuth(bridge);

      await expectLater(
        controller.doSocialSignIn('google', extra: {'referral_code': 'ABC'}),
        throwsAssertionError,
      );
      expect(bridge.signInCalls, isEmpty);
    });
  });

  group('doSocialSignIn', () {
    test('names the provider while its flow is open, then clears it', () async {
      final gate = Completer<Map<String, dynamic>>();
      MagicStarter.useSocialAuth(_FakeSocialAuth(gate: gate));

      final pending = controller.doSocialSignIn('google');

      expect(controller.pendingSocialProvider, 'google');
      expect(controller.isLoading, isFalse);

      gate.completeError(const MagicStarterSocialException(cancelled: true));
      await pending;

      expect(controller.pendingSocialProvider, isNull);
    });

    testWidgets('signs in with the token and user the bridge returns', (
      tester,
    ) async {
      await mountOnLogin(tester);
      final bridge = _FakeSocialAuth(
        body: {
          'data': {
            'token': 'social-token',
            'user': {'id': 7, 'name': 'Ada', 'email': 'ada@example.com'},
          },
          'message': 'Login successful',
        },
      );
      MagicStarter.useSocialAuth(bridge);

      await controller.doSocialSignIn('google');
      await tester.pumpAndSettle();

      expect(bridge.signInCalls, ['google']);
      expect(Auth.check(), isTrue);
      expect(Auth.user<MagicStarterAuthUser>()?.email, 'ada@example.com');
      expect(controller.isSuccess, isTrue);
      expect(MagicRouter.instance.currentPath, MagicStarterConfig.homeRoute());
    });

    testWidgets('a 2FA answer opens the challenge with its token', (
      tester,
    ) async {
      await mountOnLogin(tester);
      MagicStarter.useSocialAuth(
        _FakeSocialAuth(body: {'two_factor': true, 'two_factor_token': 't'}),
      );

      await controller.doSocialSignIn('google');
      await tester.pumpAndSettle();

      expect(Auth.check(), isFalse);
      expect(
        MagicRouter.instance.currentPath,
        MagicStarterConfig.twoFactorChallengeRoute(),
      );
      expect(MagicRouter.instance.queryParameter('two_factor_token'), 't');
    });

    testWidgets('a cancelled flow shows nothing', (tester) async {
      await mountOnLogin(tester);
      MagicStarter.useSocialAuth(
        _FakeSocialAuth(
          failure: const MagicStarterSocialException(cancelled: true),
        ),
      );

      await controller.doSocialSignIn('google');
      await tester.pumpAndSettle();

      expect(controller.isError, isFalse);
      expect(controller.isLoading, isFalse);
      expect(Auth.check(), isFalse);
      expect(MagicRouter.instance.currentPath, MagicStarterConfig.loginRoute());
    });

    testWidgets('a coded refusal shows the catalogue sentence for the code', (
      tester,
    ) async {
      await mountOnLogin(tester);
      MagicStarter.useSocialAuth(
        _FakeSocialAuth(
          failure: const MagicStarterSocialException(
            code: 'social_email_taken',
            message: 'Server sentence.',
          ),
        ),
      );

      await controller.doSocialSignIn('google');
      await tester.pumpAndSettle();

      expect(controller.isError, isTrue);
      expect(
        controller.rxStatus.message,
        'An account with this email already exists. Sign in and link the '
        'provider from your profile.',
      );
    });

    testWidgets('a code the catalogue lacks falls back to the server message', (
      tester,
    ) async {
      await mountOnLogin(tester);
      MagicStarter.useSocialAuth(
        _FakeSocialAuth(
          failure: const MagicStarterSocialException(
            code: 'some_future_code',
            message: 'Server sentence.',
          ),
        ),
      );

      await controller.doSocialSignIn('google');
      await tester.pumpAndSettle();

      expect(controller.isError, isTrue);
      expect(controller.rxStatus.message, 'Server sentence.');
    });

    testWidgets('a superseded flow that returns later is dropped', (
      tester,
    ) async {
      await mountOnLogin(tester);
      final bridge = _QueuedSocialAuth();
      MagicStarter.useSocialAuth(bridge);

      final first = controller.doSocialSignIn('google');
      final second = controller.doSocialSignIn('apple');
      bridge.flows[0].complete({
        'data': {
          'token': 'stale-token',
          'user': {'id': 1, 'email': 'stale@example.com'},
        },
      });
      await first;
      await tester.pumpAndSettle();

      expect(Auth.check(), isFalse);
      expect(controller.pendingSocialProvider, 'apple');

      bridge.flows[1].complete({
        'data': {
          'token': 'fresh-token',
          'user': {'id': 2, 'email': 'fresh@example.com'},
        },
      });
      await second;
      await tester.pumpAndSettle();

      expect(Auth.user<MagicStarterAuthUser>()?.email, 'fresh@example.com');
    });

    testWidgets('a superseded flow that fails later shows no error', (
      tester,
    ) async {
      await mountOnLogin(tester);
      final bridge = _QueuedSocialAuth();
      MagicStarter.useSocialAuth(bridge);

      final first = controller.doSocialSignIn('google');
      final second = controller.doSocialSignIn('apple');
      bridge.flows[0].completeError(
        const MagicStarterSocialException(code: 'social_email_taken'),
      );
      await first;

      expect(controller.isError, isFalse);
      expect(controller.pendingSocialProvider, 'apple');

      bridge.flows[1].completeError(
        const MagicStarterSocialException(cancelled: true),
      );
      await second;
    });

    testWidgets('a cancelled deletion is announced on social sign-in', (
      tester,
    ) async {
      await mountOnLogin(tester);
      MagicStarter.useSocialAuth(
        _FakeSocialAuth(
          body: {
            'data': {
              'token': 'social-token',
              'user': {'id': 7},
              'deletion_cancelled': true,
            },
          },
        ),
      );

      await controller.doSocialSignIn('google');
      await tester.pump();

      expect(
        find.text('Account deletion cancelled. Your account is active again.'),
        findsOneWidget,
      );
      await flushToast(tester);
    });
  });

  group('lastLoginFailure across a social attempt', () {
    /// Ends a password attempt in [status], so the two fields are set before
    /// the social attempt under test starts.
    Future<void> failLogin({
      int status = 401,
      Map<String, dynamic> headers = const {},
      Map<String, List<String>> errors = const {},
    }) async {
      Http.fake({
        '*/auth/login': MagicResponse(
          data: {'message': 'Refused', 'errors': errors},
          statusCode: status,
          headers: headers,
        ),
      });

      await controller.doLogin(email: 'ada@example.com', password: 'wrong');
    }

    const refusal = MagicStarterSocialException(code: 'social_email_taken');

    test('a refusal leaves no password failure behind its error', () async {
      await failLogin();
      expect(controller.lastLoginFailure, MagicStarterLoginFailure.credentials);
      MagicStarter.useSocialAuth(_FakeSocialAuth(failure: refusal));

      await controller.doSocialSignIn('google');

      expect(controller.isError, isTrue);
      expect(controller.lastLoginFailure, isNull);
    });

    test('a cancelled flow leaves no password failure', () async {
      await failLogin();
      MagicStarter.useSocialAuth(
        _FakeSocialAuth(
          failure: const MagicStarterSocialException(cancelled: true),
        ),
      );

      await controller.doSocialSignIn('google');

      expect(controller.isError, isFalse);
      expect(controller.lastLoginFailure, isNull);
    });

    testWidgets('a throttled wait is gone after a social sign-in', (
      tester,
    ) async {
      await mountOnLogin(tester);
      await failLogin(status: 429, headers: {'retry-after': '42'});
      expect(controller.lastLoginRetryAfter, const Duration(seconds: 42));
      MagicStarter.useSocialAuth(
        _FakeSocialAuth(
          body: {
            'data': {
              'token': 'social-token',
              'user': {'id': 7},
            },
          },
        ),
      );

      await controller.doSocialSignIn('google');
      await tester.pumpAndSettle();

      expect(controller.isSuccess, isTrue);
      expect(controller.lastLoginFailure, isNull);
      expect(controller.lastLoginRetryAfter, isNull);
    });

    test('a listener never sees the old kind during the attempt', () async {
      await failLogin(status: 429, headers: {'retry-after': '42'});
      MagicStarter.useSocialAuth(_FakeSocialAuth(failure: refusal));
      final seen = <(MagicStarterLoginFailure?, Duration?)>[];
      controller.addListener(
        () => seen.add((
          controller.lastLoginFailure,
          controller.lastLoginRetryAfter,
        )),
      );

      await controller.doSocialSignIn('google');

      expect(seen, isNotEmpty);
      expect(seen, everyElement((null, null)));
    });

    test('a tap dropped while a login is in flight changes nothing', () async {
      final bridge = _FakeSocialAuth(failure: refusal);
      MagicStarter.useSocialAuth(bridge);
      Http.fake({
        '*/auth/login': Http.response({'message': 'Refused'}, 401),
      });

      final login = controller.doLogin(
        email: 'ada@example.com',
        password: 'wrong',
      );
      final tap = controller.doSocialSignIn('google');

      expect(bridge.signInCalls, isEmpty);
      expect(controller.pendingSocialProvider, isNull);
      expect(controller.isLoading, isTrue);

      await tap;
      await login;

      expect(controller.lastLoginFailure, MagicStarterLoginFailure.credentials);
    });

    test(
      'a tap dropped by another submission keeps the last failure',
      () async {
        await failLogin(status: 429, headers: {'retry-after': '42'});
        MagicStarter.useSocialAuth(_FakeSocialAuth(failure: refusal));
        Http.fake({'*/email/verify/*': Http.response()});

        // The email verification is the submission that leaves the kind alone.
        final verification = controller.doVerifyEmail(
          id: '1',
          hash: 'hash',
          expires: '1',
          signature: 'signature',
        );
        final tap = controller.doSocialSignIn('google');

        expect(controller.lastLoginFailure, MagicStarterLoginFailure.throttled);
        expect(controller.lastLoginRetryAfter, const Duration(seconds: 42));

        await tap;
        await verification;
      },
    );

    test('a refusal after a login made meanwhile drops its kind', () async {
      final gate = Completer<Map<String, dynamic>>();
      MagicStarter.useSocialAuth(_FakeSocialAuth(gate: gate));
      final social = controller.doSocialSignIn('google');
      await failLogin(status: 429, headers: {'retry-after': '42'});

      gate.completeError(refusal);
      await social;

      expect(controller.isError, isTrue);
      expect(controller.lastLoginFailure, isNull);
      expect(controller.lastLoginRetryAfter, isNull);
    });

    test(
      'a bridge crash after a login made meanwhile drops its kind',
      () async {
        final gate = Completer<Map<String, dynamic>>();
        MagicStarter.useSocialAuth(_FakeSocialAuth(gate: gate));
        final social = controller.doSocialSignIn('google');
        await failLogin();

        gate.completeError(StateError('bridge'));
        await social;

        expect(controller.isError, isTrue);
        expect(controller.lastLoginFailure, isNull);
      },
    );

    for (final (
          String ending,
          void Function(Completer<Map<String, dynamic>>) end,
        )
        in [
          ('a refusal', (gate) => gate.completeError(refusal)),
          (
            'a bridge crash',
            (gate) => gate.completeError(StateError('bridge')),
          ),
          // A body with no token ends in the invalid-response error.
          ('an unusable session', (gate) => gate.complete({})),
        ]) {
      test(
        '$ending drops the field errors of a login made meanwhile',
        () async {
          final gate = Completer<Map<String, dynamic>>();
          MagicStarter.useSocialAuth(_FakeSocialAuth(gate: gate));
          final social = controller.doSocialSignIn('google');
          await failLogin(
            status: 422,
            errors: {
              'email': ['Not an address'],
            },
          );
          expect(controller.getError('email'), 'Not an address');

          end(gate);
          await social;

          expect(controller.isError, isTrue);
          expect(controller.getError('email'), isNull);
          expect(controller.lastLoginFailure, isNull);
        },
      );
    }

    testWidgets('a sign-in after a login made meanwhile drops its kind', (
      tester,
    ) async {
      final gate = Completer<Map<String, dynamic>>();
      MagicStarter.useSocialAuth(_FakeSocialAuth(gate: gate));
      final social = controller.doSocialSignIn('google');
      await failLogin();

      gate.complete({
        'data': {
          'token': 'social-token',
          'user': {'id': 'u-1', 'name': 'Ada', 'email': 'ada@example.com'},
        },
      });
      await social;

      expect(controller.isSuccess, isTrue);
      expect(controller.lastLoginFailure, isNull);
    });

    test('a cancel after a login made meanwhile keeps its kind', () async {
      final gate = Completer<Map<String, dynamic>>();
      MagicStarter.useSocialAuth(_FakeSocialAuth(gate: gate));
      final social = controller.doSocialSignIn('google');
      await failLogin(
        status: 422,
        errors: {
          'email': ['Not an address'],
        },
      );

      gate.completeError(const MagicStarterSocialException(cancelled: true));
      await social;

      // The error on screen is still the login's own.
      expect(controller.isError, isTrue);
      expect(controller.lastLoginFailure, MagicStarterLoginFailure.validation);
      expect(controller.getError('email'), 'Not an address');
    });
  });

  group('the shared completion', () {
    testWidgets('doTwoFactorChallenge announces a cancelled deletion', (
      tester,
    ) async {
      await mountOnLogin(tester);
      Http.fake({
        '*/auth/two-factor-challenge': Http.response({
          'data': {
            'token': 'challenge-token',
            'user': {'id': 7},
            'deletion_cancelled': true,
          },
          'message':
              'Account deletion cancelled. Your account is active again.',
        }, 200),
      });

      await controller.doTwoFactorChallenge(
        twoFactorToken: 't',
        code: '123456',
      );
      await tester.pump();

      expect(Auth.check(), isTrue);
      expect(
        find.text('Account deletion cancelled. Your account is active again.'),
        findsOneWidget,
      );
      await flushToast(tester);
    });

    testWidgets('doLogin announces a cancelled deletion', (tester) async {
      await mountOnLogin(tester);
      Http.fake({
        '*/auth/login': Http.response({
          'data': {
            'token': 'password-token',
            'user': {'id': 7},
            'deletion_cancelled': true,
          },
        }, 200),
      });

      await controller.doLogin(email: 'ada@example.com', password: 'secret');
      await tester.pump();

      expect(Auth.check(), isTrue);
      expect(
        find.text('Account deletion cancelled. Your account is active again.'),
        findsOneWidget,
      );
      await flushToast(tester);
    });

    testWidgets('a sign-in that cancelled nothing shows no toast', (
      tester,
    ) async {
      await mountOnLogin(tester);
      Http.fake({
        '*/auth/login': Http.response({
          'data': {
            'token': 'password-token',
            'user': {'id': 7},
          },
        }, 200),
      });

      await controller.doLogin(email: 'ada@example.com', password: 'secret');
      await tester.pump();

      expect(
        find.text('Account deletion cancelled. Your account is active again.'),
        findsNothing,
      );
      await flushToast(tester);
    });
  });
}
