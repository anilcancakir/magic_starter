import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The package's shipped English catalogue, so a key a page uses that the stub
/// lacks renders raw and fails here.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final Map<String, dynamic> flat = <String, dynamic>{};

    void walk(String prefix, Map<String, dynamic> node) {
      for (final MapEntry(:key, :value) in node.entries) {
        final String path = prefix.isEmpty ? key : '$prefix.$key';
        if (value is Map<String, dynamic>) {
          walk(path, value);
        } else {
          flat[path] = value;
        }
      }
    }

    walk(
      '',
      jsonDecode(File('assets/stubs/install/en.stub').readAsStringSync())
          as Map<String, dynamic>,
    );

    return flat;
  }
}

/// A bridge whose [signIn] fails with [failure].
class _RefusingSocialAuth implements MagicStarterSocialAuth {
  _RefusingSocialAuth(this.failure);

  MagicStarterSocialException failure;

  @override
  List<String> providers() => const <String>['google'];

  @override
  String label(String provider) => 'Google';

  @override
  Widget icon(String provider) => const SizedBox();

  @override
  Future<Map<String, dynamic>> signIn(String provider) async => throw failure;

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

/// The secret half of a waiting social link: request bodies and the Vault only.
const String _handle = 'hndSocial0123456789abcdefghijklmnop';
const String _signature = 'sigSecret0123456789';

const String _check = 'I have confirmed';
const String _resend = 'Send the mail again';
const String _confirm = 'Confirm';
const String _sent = 'We sent a new mail.';
const String _notYet =
    'The link has not been confirmed yet. Open it in the mail, then try again.';
const String _gone = 'This sign-in is over. Sign in again.';
const String _confirmed =
    'Confirmed. The session opens on the device you started on.';
const String _dead = 'This link is invalid or has expired.';
const String _taken =
    'This provider account is already linked to another account.';
const String _suspended = 'Your account is suspended.';
const String _tooMany =
    'Too many attempts. Please wait a moment and try again.';

const String _linkLocation =
    '/auth/confirm-social-link?id=9&hash=AbC123&expires=1900000000'
    '&signature=$_signature';

const String _confirmRequest =
    'POST /auth/social-link/confirm/9/AbC123'
    '?expires=1900000000&signature=$_signature';

const String _sessionRequest = 'POST /auth/social-link/session';
const String _resendRequest = 'POST /auth/social-link/resend';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNetworkDriver server;
  late FakeNetworkDriver revoker;
  late FakeVaultService vault;
  late FakeLogManager log;

  final Map<String, FutureOr<MagicResponse> Function()> answers =
      <String, FutureOr<MagicResponse> Function()>{};
  final List<String> visited = <String>[];

  String expiry([Duration left = const Duration(hours: 1)]) =>
      DateTime.now().toUtc().add(left).toIso8601String();

  Map<String, dynamic> waiting({
    String handle = _handle,
    String email = 'ada@example.com',
    String? expiresAt,
    int retryAfter = 60,
  }) => <String, dynamic>{
    'handle': handle,
    'email': email,
    'expires_at': expiresAt ?? expiry(),
    'retry_after': retryAfter,
  };

  MagicStarterSocialException linkRequired([Map<String, dynamic>? data]) =>
      MagicStarterSocialException(
        code: 'social_link_confirmation_required',
        message: 'Server sentence.',
        data: data,
      );

  MagicResponse mailed() =>
      Http.response(<String, dynamic>{'data': waiting(retryAfter: 45)}, 202);

  MagicResponse session() => Http.response(<String, dynamic>{
    'data': <String, dynamic>{
      'token': 'new-token',
      'user': <String, dynamic>{'id': 9, 'name': 'Ada'},
    },
  });

  MagicResponse challenge() => Http.response(<String, dynamic>{
    'two_factor': true,
    'two_factor_token': 'challenge',
  });

  MagicResponse refusal(
    int status, {
    String? code,
    String message = 'Refused.',
    Object? retryAfter,
    Map<String, dynamic>? data,
  }) => MagicResponse(
    statusCode: status,
    data: <String, dynamic>{
      'message': status == 429 ? '' : message,
      'code': ?code,
      'data': ?data,
    },
    headers: <String, dynamic>{'retry-after': ?retryAfter},
  );

  MagicResponse suspended() =>
      refusal(403, code: 'account_suspended', message: _suspended);

  List<String> requests() => <String>[
    for (final (MagicRequest request, _) in server.recorded)
      '${request.method} ${request.url}',
  ];

  Object? bodyOf(String request) => server.recorded
      .lastWhere((entry) => '${entry.$1.method} ${entry.$1.url}' == request)
      .$1
      .data;

  List<String?> revoked() => <String?>[
    for (final (MagicRequest request, _) in revoker.recorded)
      if (request.url == '/auth/logout')
        request.headers['Authorization'] as String?,
  ];

  Future<void> signIn(int id, {bool isGuest = false}) => Auth.login(
    <String, dynamic>{'token': 'token-$id'},
    MagicStarterAuthUser.fromMap(<String, dynamic>{
      'id': id,
      'is_guest': isGuest,
    }),
  );

  Future<String?> stored() =>
      Vault.get(MagicStarterSocialLinkController.vaultKey);

  Future<void> store({String? expiresAt}) => Vault.put(
    MagicStarterSocialLinkController.vaultKey,
    jsonEncode(waiting(expiresAt: expiresAt)),
  );

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.social_login', true);
    log = Log.fake();
    vault = Vault.fake();
    Magic.singleton('auth', () => AuthManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    revoker = FakeNetworkDriver();
    Magic.put(MagicStarterSocialLinkController(driver: () => revoker));
    final BearerTokenGuard guard = BearerTokenGuard(
      userEndpoint: '/auth/user',
      userFactory: MagicStarterAuthUser.fromMap,
    );
    Auth.manager.forgetGuards();
    Auth.manager.extend('real', (_) => guard);
    Config.set('auth.defaults.guard', 'real');
    Config.set('auth.guards', <String, dynamic>{
      'real': <String, dynamic>{'driver': 'real'},
    });
    Kernel.registerAll(<String, MagicMiddleware Function()>{
      'auth': EnsureAuthenticated.new,
      'guest': RedirectIfAuthenticated.new,
    });

    answers.clear();
    visited.clear();
    server = Http.fake(
      (MagicRequest request) =>
          answers['${request.method} ${request.url}']?.call() ??
          Http.response(<String, dynamic>{}, 500),
    );

    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    Auth.manager.forgetGuards();
    Translator.reset();
    Http.unfake();
    Vault.unfake();
    Log.unfake();
    Kernel.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.social_login', null);
    Config.set('magic_starter.features.two_factor_challenge', null);
  });

  String? path() => MagicRouter.instance.currentPath;

  Future<void> open(
    WidgetTester tester, {
    String location = '/auth/social-link',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 900);
    addTearDown(tester.view.reset);

    registerMagicStarterAuthRoutes();
    MagicRoute.page('/', () => const Text('home'));
    MagicRouter.instance.setInitialLocation(location);
    final GoRouter router = MagicRouter.instance.routerConfig;
    router.routerDelegate.addListener(
      () => visited.add('${router.routerDelegate.currentConfiguration.uri}'),
    );
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => MagicStarterSocialLinkController.instance.dispose());
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  /// Presses "Continue with Google" from the sign-in page, refused with
  /// [failure].
  Future<void> socialSignIn(
    WidgetTester tester,
    MagicStarterSocialException failure,
  ) async {
    MagicStarter.useSocialAuth(_RefusingSocialAuth(failure));
    await MagicStarterAuthController.instance.doSocialSignIn('google');
    await tester.pumpAndSettle();
  }

  group('the refusal', () {
    testWidgets('with data opens the waiting page and keeps the handle', (
      tester,
    ) async {
      await open(tester, location: '/auth/login');

      await socialSignIn(tester, linkRequired(waiting()));

      expect(path(), MagicStarterConfig.socialLinkRoute());
      expect(find.text('We sent a link to'), findsOneWidget);
      expect(find.text('ada@example.com'), findsOneWidget);
      expect(await stored(), contains(_handle));
      expect(Auth.check(), isFalse);
      expect(requests(), isEmpty);
      vault.assertWritten(MagicStarterSocialLinkController.vaultKey);
    });

    testWidgets('holds "send again" for retry_after', (tester) async {
      await open(tester, location: '/auth/login');

      await socialSignIn(tester, linkRequired(waiting(retryAfter: 30)));

      expect(find.text('$_resend · 0:30'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(find.text(_resend), findsOneWidget);
    });

    for (final (String without, Map<String, dynamic>? data)
        in <(String, Map<String, dynamic>?)>[
          ('without data', null),
          ('with data that holds no handle', <String, dynamic>{'email': 'a'}),
        ]) {
      testWidgets('$without shows the sentence on the sign-in page', (
        tester,
      ) async {
        await open(tester, location: '/auth/login');

        await socialSignIn(tester, linkRequired(data));

        final MagicStarterAuthController controller =
            MagicStarterAuthController.instance;
        expect(path(), MagicStarterConfig.loginRoute());
        expect(
          controller.rxStatus.message,
          'We sent a link to the email address of your provider account. Open '
          'it, then sign in again.',
        );
        expect(await stored(), isNull);
      });
    }

    testWidgets('an unverified provider address has its sentence', (
      tester,
    ) async {
      await open(tester, location: '/auth/login');

      await socialSignIn(
        tester,
        const MagicStarterSocialException(code: 'social_email_unverified'),
      );

      expect(
        MagicStarterAuthController.instance.rxStatus.message,
        'Your provider has not verified this email address. Verify it there, '
        'or sign in another way.',
      );
    });

    testWidgets('a newer one replaces the waiting one', (tester) async {
      await store();
      await open(tester, location: '/auth/login');

      await socialSignIn(
        tester,
        linkRequired(waiting(handle: 'newer', email: 'grace@example.com')),
      );

      expect(find.text('grace@example.com'), findsOneWidget);
      expect(await stored(), contains('newer'));
      expect(await stored(), isNot(contains(_handle)));
      await tester.pump(const Duration(seconds: 60));
    });

    test('keeps its data out of toString', () {
      expect('${linkRequired(waiting())}', isNot(contains(_handle)));
    });
  });

  group('I have confirmed', () {
    testWidgets('200 signs in like a login and drops the handle', (
      tester,
    ) async {
      await store();
      await open(tester);
      answers[_sessionRequest] = session;

      await press(tester, _check);

      expect(bodyOf(_sessionRequest), <String, dynamic>{'handle': _handle});
      expect(Auth.check(), isTrue);
      expect(path(), '/');
      expect(await stored(), isNull);
    });

    testWidgets('a challenge opens the two-factor page', (tester) async {
      Config.set('magic_starter.features.two_factor_challenge', true);
      await store();
      await open(tester);
      answers[_sessionRequest] = challenge;

      await press(tester, _check);

      expect(path(), MagicStarterConfig.twoFactorChallengeRoute());
      expect(Auth.check(), isFalse);
      expect(await stored(), isNull);
    });

    testWidgets('409 stays on the page and says so', (tester) async {
      await store();
      await open(tester);
      answers[_sessionRequest] = () =>
          refusal(409, code: 'social_link_unconfirmed');

      await press(tester, _check);

      expect(find.text(_notYet), findsOneWidget);
      expect(path(), MagicStarterConfig.socialLinkRoute());
      expect(await stored(), contains(_handle));
    });

    testWidgets('422 drops the handle and leads to sign-in', (tester) async {
      await store();
      await open(tester);
      answers[_sessionRequest] = () =>
          refusal(422, code: 'social_link_handle_invalid');

      await tester.tap(find.text(_check));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(path(), MagicStarterConfig.loginRoute());
      expect(find.text(_gone), findsOneWidget);
      expect(await stored(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('a suspension is shown and the handle dropped', (tester) async {
      await store();
      await open(tester);
      answers[_sessionRequest] = suspended;

      await press(tester, _check);

      expect(find.text(_suspended), findsOneWidget);
      expect(find.text(_check), findsNothing);
      expect(Auth.check(), isFalse);
      expect(await stored(), isNull);
    });

    testWidgets('a session that comes after another sign-in is given back', (
      tester,
    ) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      answers[_sessionRequest] = () => answer.future;

      await tester.tap(find.text(_check));
      await tester.pump();
      await signIn(5);
      answer.complete(session());
      await tester.pumpAndSettle();

      expect(Auth.id(), 5);
      expect(revoked(), <String>['Bearer new-token']);
    });
  });

  group('send again', () {
    testWidgets('a mail that went out is held for its retry_after', (
      tester,
    ) async {
      await store();
      await open(tester);
      answers[_resendRequest] = mailed;

      await tester.tap(find.text(_resend));
      await tester.pump();
      await tester.pump();

      expect(bodyOf(_resendRequest), <String, dynamic>{'handle': _handle});
      expect(find.text(_sent), findsOneWidget);
      expect(find.text('$_resend · 0:45'), findsOneWidget);
      await tester.pump(const Duration(seconds: 45));
    });

    for (final (String source, Object? header, String wait)
        in <(String, Object?, String)>[
          ('the header', '90', '1:30'),
          ('data.retry_after', null, '0:40'),
        ]) {
      testWidgets('too soon is held by $source', (tester) async {
        await store();
        await open(tester);
        answers[_resendRequest] = () => refusal(
          429,
          code: 'social_link_resend_too_soon',
          retryAfter: header,
          data: <String, dynamic>{'retry_after': 40},
        );

        await tester.tap(find.text(_resend));
        await tester.pump();
        await tester.pump();

        expect(find.text(_tooMany), findsOneWidget);
        expect(find.text('$_resend · $wait'), findsOneWidget);
        await tester.pump(const Duration(seconds: 90));
      });
    }

    MagicResponse unknown() => refusal(422, code: 'social_link_handle_invalid');

    testWidgets('a link confirmed elsewhere signs in instead', (tester) async {
      await store();
      await open(tester);
      answers[_resendRequest] = unknown;
      answers[_sessionRequest] = session;

      await press(tester, _resend);

      expect(requests(), <String>[_resendRequest, _sessionRequest]);
      expect(Auth.check(), isTrue);
      expect(path(), '/');
      expect(await stored(), isNull);
    });

    testWidgets('a handle the session still knows is kept', (tester) async {
      await store();
      await open(tester);
      answers[_resendRequest] = unknown;
      answers[_sessionRequest] = () =>
          refusal(409, code: 'social_link_unconfirmed');

      await press(tester, _resend);

      expect(find.text(_notYet), findsOneWidget);
      expect(path(), MagicStarterConfig.socialLinkRoute());
      expect(await stored(), contains(_handle));
    });

    testWidgets('a handle the server no longer knows leads to sign-in', (
      tester,
    ) async {
      await store();
      await open(tester);
      answers[_resendRequest] = unknown;
      answers[_sessionRequest] = unknown;

      await tester.tap(find.text(_resend));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(path(), MagicStarterConfig.loginRoute());
      expect(await stored(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  });

  group('the kept handle', () {
    testWidgets('a restart opens the page again from it', (tester) async {
      await store();

      await open(tester);

      expect(find.text('ada@example.com'), findsOneWidget);
      expect(find.text(_resend), findsOneWidget);
    });

    testWidgets('an expired one is dropped and nothing is asked', (
      tester,
    ) async {
      await store(expiresAt: expiry(const Duration(seconds: -1)));

      await open(tester);

      expect(path(), MagicStarterConfig.loginRoute());
      expect(await stored(), isNull);
      expect(requests(), isEmpty);
    });

    testWidgets('a sign-out drops it', (tester) async {
      await store();
      await signIn(1);
      MagicStarterServiceProvider(MagicApp.instance).register();
      await MagicStarterServiceProvider(MagicApp.instance).boot();

      await Auth.logout();
      await tester.pump();

      expect(await stored(), isNull);
    });

    testWidgets('back to sign-in keeps it', (tester) async {
      await store();
      await open(tester);

      await press(tester, 'Back to Sign In');

      expect(path(), MagicStarterConfig.loginRoute());
      expect(await stored(), contains(_handle));
    });
  });

  group('back in the foreground', () {
    testWidgets('the page asks once, quietly, and never polls', (tester) async {
      await store();
      await open(tester);
      answers[_sessionRequest] = () =>
          refusal(409, code: 'social_link_unconfirmed');
      await tester.pump(const Duration(minutes: 10));
      expect(requests(), isEmpty);

      for (final AppLifecycleState state in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();

      expect(requests(), <String>[_sessionRequest]);
      expect(find.text(_notYet), findsNothing);
    });
  });

  group('the mailed link', () {
    MagicResponse confirmed() =>
        Http.response(<String, dynamic>{'message': 'Confirmed.'});

    testWidgets('asks first and posts on the press alone', (tester) async {
      await open(tester, location: _linkLocation);

      expect(requests(), isEmpty);
      expect(find.text(_confirm), findsOneWidget);
    });

    testWidgets("carries the backend's caution before the press", (
      tester,
    ) async {
      await open(tester, location: _linkLocation);

      expect(
        find.text(
          'Confirm only if you just tried to sign in. If you did not, close '
          'this page and nothing happens. The session opens on the device you '
          'started on.',
        ),
        findsOneWidget,
      );
      expect(requests(), isEmpty);
    });

    testWidgets('on the waiting device it signs in and drops the handle', (
      tester,
    ) async {
      await store();
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = confirmed;
      answers[_sessionRequest] = session;

      await press(tester, _confirm);

      expect(requests(), <String>[_confirmRequest, _sessionRequest]);
      expect(Auth.check(), isTrue);
      expect(path(), '/');
      expect(await stored(), isNull);
    });

    testWidgets('on the waiting device a challenge opens its page', (
      tester,
    ) async {
      Config.set('magic_starter.features.two_factor_challenge', true);
      await store();
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = confirmed;
      answers[_sessionRequest] = challenge;

      await press(tester, _confirm);

      expect(path(), MagicStarterConfig.twoFactorChallengeRoute());
    });

    testWidgets('on another device it says where the session opens', (
      tester,
    ) async {
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = confirmed;

      await press(tester, _confirm);

      expect(find.text(_confirmed), findsOneWidget);
      expect(requests(), <String>[_confirmRequest]);
      await press(tester, 'Back to Sign In');
      expect(path(), MagicStarterConfig.loginRoute());
    });

    testWidgets('with another account signed in it keeps that session', (
      tester,
    ) async {
      await store();
      await signIn(5);
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = confirmed;

      await press(tester, _confirm);

      expect(find.text(_confirmed), findsOneWidget);
      expect(requests(), <String>[_confirmRequest]);
      expect(Auth.id(), 5);
      await press(tester, 'Continue');
      expect(path(), '/');
    });

    testWidgets('that is not the waiting one says where the session opens', (
      tester,
    ) async {
      await store();
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = confirmed;
      answers[_sessionRequest] = () =>
          refusal(409, code: 'social_link_unconfirmed');

      await press(tester, _confirm);

      expect(find.text(_confirmed), findsOneWidget);
      expect(await stored(), contains(_handle));
    });

    testWidgets('a session that failed is asked again, the link not', (
      tester,
    ) async {
      await store();
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = confirmed;
      answers[_sessionRequest] = () => refusal(500);

      await press(tester, _confirm);
      answers[_sessionRequest] = session;
      await press(tester, 'Try again');

      expect(requests(), <String>[
        _confirmRequest,
        _sessionRequest,
        _sessionRequest,
      ]);
      expect(Auth.check(), isTrue);
    });

    for (final (String name, MagicResponse Function() answer, String sentence)
        in <(String, MagicResponse Function(), String)>[
          ('a bad signature (403)', () => refusal(403), _dead),
          ('a suspension (403)', suspended, _suspended),
          (
            'a taken provider account (409)',
            () => refusal(409, code: 'social_account_taken'),
            _taken,
          ),
          (
            'an invalid link (422)',
            () => refusal(422, code: 'social_link_invalid'),
            _dead,
          ),
        ]) {
      testWidgets('$name says so, with a way on', (tester) async {
        await open(tester, location: _linkLocation);
        answers[_confirmRequest] = answer;

        await press(tester, _confirm);

        expect(find.text(sentence), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
        await press(tester, 'Back to Sign In');
        expect(path(), MagicStarterConfig.loginRoute());
      });
    }

    testWidgets('a 429 says when to try again', (tester) async {
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = () => refusal(429, retryAfter: '20');

      await tester.tap(find.text(_confirm));
      await tester.pump();
      await tester.pump();

      expect(find.text(_tooMany), findsOneWidget);
      expect(find.text('Try again · 0:20'), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('without its parts is dead and asks nothing', (tester) async {
      await open(tester, location: '/auth/confirm-social-link?id=9');

      expect(find.text(_dead), findsOneWidget);
      expect(find.text(_confirm), findsNothing);
      expect(requests(), isEmpty);
    });
  });

  group('a link that is spent while a sign-in waits here', () {
    MagicResponse spent() => refusal(422, code: 'social_link_invalid');

    testWidgets('after a lost answer the press again signs in', (tester) async {
      await store();
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = () => throw StateError('lost');
      await press(tester, _confirm);
      answers[_confirmRequest] = spent;
      answers[_sessionRequest] = session;

      await press(tester, 'Try again');

      // The fake records no request whose answer threw: these are the second
      // press's.
      expect(requests(), <String>[_confirmRequest, _sessionRequest]);
      expect(Auth.check(), isTrue);
      expect(path(), '/');
      expect(await stored(), isNull);
    });

    for (final (String name, MagicResponse Function() answer, bool isKept)
        in <(String, MagicResponse Function(), bool)>[
          (
            'an unconfirmed sign-in (409)',
            () => refusal(409, code: 'social_link_unconfirmed'),
            true,
          ),
          (
            'an unknown handle (422)',
            () => refusal(422, code: 'social_link_handle_invalid'),
            false,
          ),
        ]) {
      testWidgets('shows the dead link after $name', (tester) async {
        await store();
        await open(tester, location: _linkLocation);
        answers[_confirmRequest] = spent;
        answers[_sessionRequest] = answer;

        await press(tester, _confirm);

        expect(find.text(_dead), findsOneWidget);
        expect(find.text('Try again'), findsNothing);
        expect(await stored(), isKept ? contains(_handle) : isNull);
      });
    }

    testWidgets('a session that says nothing can be asked again', (
      tester,
    ) async {
      await store();
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = spent;
      answers[_sessionRequest] = () => refusal(500);

      await press(tester, _confirm);

      expect(find.text(_dead), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
      expect(await stored(), contains(_handle));
    });

    testWidgets('asks for no session over another account', (tester) async {
      await store();
      await signIn(5);
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = spent;

      await press(tester, _confirm);

      expect(find.text(_dead), findsOneWidget);
      expect(requests(), <String>[_confirmRequest]);
    });
  });

  group('the link page over the waiting page', () {
    /// Presses [label] on the waiting page, opens the link before the answer
    /// is out, and answers [answer].
    Future<void> openLinkBeforeAnswer(
      WidgetTester tester,
      String label,
      String request,
      MagicResponse answer,
    ) async {
      final Completer<MagicResponse> late = Completer<MagicResponse>();
      answers[request] = () => late.future;
      await tester.tap(find.text(label));
      await tester.pump();

      MagicRoute.to(_linkLocation);
      await tester.pumpAndSettle();
      late.complete(answer);
      await tester.pumpAndSettle();
    }

    testWidgets('a late resend leaves it asking', (tester) async {
      await store();
      await open(tester);

      await openLinkBeforeAnswer(tester, _resend, _resendRequest, mailed());

      expect(find.text(_confirm), findsOneWidget);
      await tester.pump(const Duration(seconds: 45));
    });

    testWidgets('a late check leaves it asking', (tester) async {
      await store();
      await open(tester);

      await openLinkBeforeAnswer(
        tester,
        _check,
        _sessionRequest,
        refusal(409, code: 'social_link_unconfirmed'),
      );

      expect(find.text(_confirm), findsOneWidget);
      expect(find.text(_notYet), findsNothing);
    });

    testWidgets('a newer link opened while the older one waits its turn is '
        'still asked about', (tester) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> late = Completer<MagicResponse>();
      answers[_sessionRequest] = () => late.future;
      await tester.tap(find.text(_check));
      await tester.pump();
      MagicRoute.to(_linkLocation);
      await tester.pumpAndSettle();
      answers[_confirmRequest] = () =>
          refusal(422, code: 'social_link_invalid');
      await tester.tap(find.text(_confirm));
      await tester.pump();

      MagicRoute.to(_linkLocation.replaceFirst('AbC123', 'DeF456'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      late.complete(refusal(409, code: 'social_link_unconfirmed'));
      await tester.pumpAndSettle();

      expect(find.text(_confirm), findsOneWidget);
    });
  });

  group('a session answer that cannot be used', () {
    testWidgets('on the link page ends without a retry and leads to sign-in', (
      tester,
    ) async {
      await store();
      await open(tester, location: _linkLocation);
      answers[_confirmRequest] = () => Http.response(<String, dynamic>{});
      answers[_sessionRequest] = () => Http.response(<String, dynamic>{});

      await press(tester, _confirm);

      expect(find.text(_gone), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(await stored(), isNull);
    });
  });

  group('the secrets', () {
    testWidgets('reach no URL of ours and no log', (tester) async {
      await open(tester, location: '/auth/login');
      await socialSignIn(tester, linkRequired(waiting(retryAfter: 0)));
      answers[_sessionRequest] = () => throw StateError(_handle);
      answers[_resendRequest] = () => throw StateError(_handle);
      await press(tester, _check);
      await press(tester, _resend);

      MagicRoute.to(_linkLocation);
      await tester.pumpAndSettle();
      final int arrived = visited.length;
      answers[_confirmRequest] = () => throw StateError(_linkLocation);
      await press(tester, _confirm);
      answers[_confirmRequest] = () => Http.response(<String, dynamic>{});
      await press(tester, 'Try again');
      await press(tester, 'Try again');
      await press(tester, 'Back to Sign In');

      for (final (MagicRequest request, _) in server.recorded) {
        expect(
          '${request.url} ${request.queryParameters}',
          isNot(contains(_handle)),
        );
      }
      expect(visited.join(' '), isNot(contains(_handle)));
      expect(visited.skip(arrived).join(' '), isNot(contains(_signature)));
      expect(log.entries, isNotEmpty);
      for (final FakeLogEntry entry in log.entries) {
        final String line = '${entry.message} ${entry.context}';
        expect(line, isNot(contains(_handle)));
        expect(line, isNot(contains(_signature)));
      }
    });
  });

  group('the sentences, routes and views', () {
    test('no sentence of the waiting says that an account exists', () {
      final Map<String, dynamic> stub = jsonDecode(
        File('assets/stubs/install/en.stub').readAsStringSync(),
      ) as Map<String, dynamic>;
      final Map<String, dynamic> pages =
          (stub['magic_starter'] as Map<String, dynamic>)['social_link']
              as Map<String, dynamic>;

      for (final Object? sentence in <Object?>[
        ...pages.values,
        (stub['social']
                as Map<String, dynamic>)['social_link_confirmation_required']
            .toString()
            .replaceAll('your provider account', ''),
      ]) {
        expect('$sentence'.toLowerCase(), isNot(contains('account')));
        expect('$sentence'.toLowerCase(), isNot(contains('already')));
      }
    });

    test('are registered only with social login on', () {
      final MagicStarterManager on = MagicStarterManager();
      expect(on.view.has('auth.social_link'), isTrue);
      expect(on.view.has('auth.confirm_social_link'), isTrue);

      Config.set('magic_starter.features.social_login', false);
      final MagicStarterManager off = MagicStarterManager();
      expect(off.view.has('auth.social_link'), isFalse);
      expect(off.view.has('auth.confirm_social_link'), isFalse);
    });

    testWidgets('the waiting page is closed to a signed-in viewer', (
      tester,
    ) async {
      await signIn(1);

      await open(tester);

      expect(path(), '/');
    });
  });
}
