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

/// The secret half of a pending sign-up: request bodies and the Vault only.
const String _handle = 'hndSecret0123456789abcdefghijklmnop';

const String _check = 'I have verified';
const String _resend = 'Send the mail again';
const String _change = 'Use a different address';
const String _submit = 'Send the mail to this address';
const String _sent = 'We sent a new mail.';
const String _notYet =
    'This address is not confirmed yet. Open the link in the mail, then try '
    'again.';
const String _gone = 'This sign-up is over. Sign in, or register again.';
const String _proven = 'This address is confirmed.';
const String _provenOther =
    'The address is confirmed. Sign out to sign in with it.';
const String _dead = 'This link is invalid or has expired.';
const String _tooMany =
    'Too many attempts. Please wait a moment and try again.';

const String _linkQuery = 'id=9&hash=AbC123&expires=1900000000&signature=sig';

/// A host's controller that overrides [restore].
class _CountingSignUpController extends MagicStarterPendingSignUpController {
  int restores = 0;

  @override
  Future<bool> restore() {
    restores++;

    return super.restore();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNetworkDriver server;
  late FakeNetworkDriver revoker;
  late FakeVaultService vault;
  late FakeLogManager log;

  /// What the server answers, by method and url.
  final Map<String, FutureOr<MagicResponse> Function()> answers =
      <String, FutureOr<MagicResponse> Function()>{};

  /// Every location the router showed.
  final List<String> visited = <String>[];

  String expiry([Duration left = const Duration(hours: 24)]) =>
      DateTime.now().toUtc().add(left).toIso8601String();

  MagicResponse pending({
    String email = 'ada@example.com',
    String? expiresAt,
  }) => Http.response(<String, dynamic>{
    'data': <String, dynamic>{
      'handle': _handle,
      'email': email,
      'expires_at': expiresAt ?? expiry(),
    },
    'message': 'Check your email to finish signing up.',
  }, 202);

  MagicResponse session({int status = 200}) => Http.response(<String, dynamic>{
    'data': <String, dynamic>{
      'token': 'new-token',
      'user': <String, dynamic>{'id': 9, 'name': 'Ada'},
    },
  }, status);

  MagicResponse refusal(int status, {String? code, Object? retryAfter}) =>
      MagicResponse(
        statusCode: status,
        data: <String, dynamic>{
          'message': status == 429 ? '' : 'Refused.',
          'code': ?code,
        },
        headers: <String, dynamic>{'retry-after': ?retryAfter},
      );

  List<String> requests() => <String>[
    for (final (MagicRequest request, _) in server.recorded)
      '${request.method} ${request.url}',
  ];

  Object? bodyOf(String request) => server.recorded
      .lastWhere((entry) => '${entry.$1.method} ${entry.$1.url}' == request)
      .$1
      .data;

  /// The bearer of every session given back.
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
      Vault.get(MagicStarterPendingSignUpController.vaultKey);

  Future<void> store({String? expiresAt}) => Vault.put(
    MagicStarterPendingSignUpController.vaultKey,
    jsonEncode(<String, dynamic>{
      'handle': _handle,
      'email': 'ada@example.com',
      'expires_at': expiresAt ?? expiry(),
    }),
  );

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.registration', true);
    log = Log.fake();
    vault = Vault.fake();
    Magic.singleton('auth', () => AuthManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    revoker = FakeNetworkDriver();
    Magic.put(MagicStarterPendingSignUpController(driver: () => revoker));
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
    Config.set('magic_starter.features.registration', null);
    Config.set('magic_starter.features.two_factor_challenge', null);
  });

  String? path() => MagicRouter.instance.currentPath;

  Future<void> open(
    WidgetTester tester, {
    String location = '/auth/pending-sign-up',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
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
    addTearDown(() => MagicStarterPendingSignUpController.instance.dispose());
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  /// Registers through the auth controller, as the register page does.
  Future<void> register(
    WidgetTester tester, {
    Map<String, Object?> extra = const <String, Object?>{},
  }) async {
    final controller = MagicStarterAuthController.instance;
    await controller.doRegister(
      name: 'Ada',
      email: 'ada@example.com',
      password: 'Password1',
      passwordConfirmation: 'Password1',
      extra: extra,
    );
    await tester.pumpAndSettle();
  }

  group('registration', () {
    testWidgets('a 201 signs in as before and keeps nothing', (tester) async {
      await open(tester, location: '/auth/register');
      answers['POST /auth/register'] = () => session(status: 201);

      await register(tester);

      expect(Auth.check(), isTrue);
      expect(path(), '/');
      expect(await stored(), isNull);
    });

    testWidgets('a 202 opens no session, keeps the handle and says where the '
        'mail went', (tester) async {
      await open(tester, location: '/auth/register');
      answers['POST /auth/register'] = pending;

      await register(tester, extra: <String, Object?>{'company': 'Acme'});

      expect(Auth.check(), isFalse);
      expect(await Auth.hasToken(), isFalse);
      expect(path(), MagicStarterConfig.pendingSignUpRoute());
      expect(find.text('ada@example.com'), findsOneWidget);
      expect(find.text('We sent a mail to'), findsOneWidget);
      expect(await stored(), contains(_handle));
      expect(
        (bodyOf('POST /auth/register')! as Map<String, dynamic>)['company'],
        'Acme',
      );
    });

    testWidgets('a 202 without a handle leads to sign-in as before', (
      tester,
    ) async {
      await open(tester, location: '/auth/register');
      answers['POST /auth/register'] = () =>
          Http.response(<String, dynamic>{'data': <String, dynamic>{}}, 202);

      await register(tester);

      expect(path(), MagicStarterConfig.loginRoute());
      expect(await stored(), isNull);
    });
  });

  group('I have verified', () {
    testWidgets('200 signs in like a login and drops the handle', (
      tester,
    ) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/session'] = session;

      await press(tester, _check);

      expect(bodyOf('POST /auth/pending-sign-up/session'), <String, dynamic>{
        'handle': _handle,
      });
      expect(Auth.check(), isTrue);
      expect(path(), '/');
      expect(await stored(), isNull);
    });

    testWidgets('a session that comes after another sign-in is given back', (
      tester,
    ) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      answers['POST /auth/pending-sign-up/session'] = () => answer.future;

      await tester.tap(find.text(_check));
      await tester.pump();
      await signIn(5);
      answer.complete(session());
      await tester.pumpAndSettle();

      expect(Auth.id(), 5);
      expect(await Auth.getToken(), 'token-5');
      expect(revoked(), <String>['Bearer new-token']);
      expect(await stored(), isNull);
    });

    testWidgets('a session that comes after the sign-up was dropped is given '
        'back', (tester) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      answers['POST /auth/pending-sign-up/session'] = () => answer.future;

      await tester.tap(find.text(_check));
      await tester.pump();
      await MagicStarterPendingSignUpController.forgetStored();
      answer.complete(session());
      await tester.pumpAndSettle();

      expect(Auth.check(), isFalse);
      expect(revoked(), <String>['Bearer new-token']);
    });

    testWidgets('a challenge opens the two-factor page', (tester) async {
      Config.set('magic_starter.features.two_factor_challenge', true);
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/session'] = () => Http.response(
        <String, dynamic>{'two_factor': true, 'two_factor_token': 'challenge'},
      );

      await press(tester, _check);

      expect(path(), MagicStarterConfig.twoFactorChallengeRoute());
      expect(Auth.check(), isFalse);
      expect(await stored(), isNull);
    });

    testWidgets('409 stays on the page and says so', (tester) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/session'] = () =>
          refusal(409, code: 'pending_sign_up_unverified');

      await press(tester, _check);

      expect(find.text(_notYet), findsOneWidget);
      expect(path(), MagicStarterConfig.pendingSignUpRoute());
      expect(await stored(), contains(_handle));
    });

    testWidgets('422 drops the handle and leads to sign-in', (tester) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/session'] = () =>
          refusal(422, code: 'pending_sign_up_invalid');

      await tester.tap(find.text(_check));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(path(), MagicStarterConfig.loginRoute());
      expect(find.text(_gone), findsOneWidget);
      expect(await stored(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('429 holds the button for the time the server names', (
      tester,
    ) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/session'] = () =>
          refusal(429, retryAfter: '20');

      await tester.tap(find.text(_check));
      await tester.pump();
      await tester.pump();

      expect(find.text(_tooMany), findsOneWidget);
      expect(find.text('$_check · 0:20'), findsOneWidget);
      await tester.tap(find.text('$_check · 0:20'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 20));

      expect(find.text(_check), findsOneWidget);
      expect(requests(), <String>['POST /auth/pending-sign-up/session']);
    });
  });

  group('send again and another address', () {
    testWidgets('a resend that went out says so and holds the button', (
      tester,
    ) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/resend'] = pending;

      await tester.tap(find.text(_resend));
      await tester.pump();
      await tester.pump();

      expect(bodyOf('POST /auth/pending-sign-up/resend'), <String, dynamic>{
        'handle': _handle,
      });
      expect(find.text(_sent), findsOneWidget);
      expect(find.text('$_resend · 1:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 60));
    });

    testWidgets('a 429 on a resend holds it for the time the server names', (
      tester,
    ) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/resend'] = () =>
          refusal(429, retryAfter: '90');

      await tester.tap(find.text(_resend));
      await tester.pump();
      await tester.pump();

      expect(find.text(_tooMany), findsOneWidget);
      expect(find.text('$_resend · 1:30'), findsOneWidget);
      await tester.pump(const Duration(seconds: 90));
    });

    testWidgets('a changed address is mailed and kept', (tester) async {
      await store();
      await open(tester);
      answers['PUT /auth/pending-sign-up'] = () =>
          pending(email: 'grace@example.com');

      await press(tester, _change);
      await tester.enterText(find.byType(EditableText), 'grace@example.com');
      await tester.ensureVisible(find.text(_submit));
      await tester.tap(find.text(_submit));
      await tester.pump();
      await tester.pump();

      expect(bodyOf('PUT /auth/pending-sign-up'), <String, dynamic>{
        'handle': _handle,
        'email': 'grace@example.com',
      });
      expect(find.text('grace@example.com'), findsOneWidget);
      expect(find.text(_sent), findsOneWidget);
      expect(await stored(), contains('grace@example.com'));
      await tester.pump(const Duration(seconds: 60));
    });

    // A link opened on another device leaves nothing to mail, while the handle
    // still opens a session.
    void answerResendGone() {
      answers['POST /auth/pending-sign-up/resend'] = () =>
          refusal(422, code: 'pending_sign_up_invalid');
    }

    const List<String> resendThenSession = <String>[
      'POST /auth/pending-sign-up/resend',
      'POST /auth/pending-sign-up/session',
    ];

    testWidgets('a resend with nothing left to mail signs in', (tester) async {
      await store();
      await open(tester);
      answerResendGone();
      answers['POST /auth/pending-sign-up/session'] = session;

      await press(tester, _resend);

      expect(requests(), resendThenSession);
      expect(bodyOf(resendThenSession.last), <String, dynamic>{
        'handle': _handle,
      });
      expect(await Auth.hasToken(), isTrue);
      expect(await stored(), isNull);
      expect(path(), MagicStarterConfig.homeRoute());
    });

    testWidgets('a handle the server no longer knows leads to sign-in', (
      tester,
    ) async {
      await store();
      await open(tester);
      answerResendGone();
      answers['POST /auth/pending-sign-up/session'] = () =>
          refusal(422, code: 'pending_sign_up_invalid');

      await tester.tap(find.text(_resend));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(requests(), resendThenSession);
      expect(path(), MagicStarterConfig.loginRoute());
      expect(find.text(_gone), findsOneWidget);
      expect(await stored(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('a resend refused while still unconfirmed keeps the handle', (
      tester,
    ) async {
      await store();
      await open(tester);
      answerResendGone();
      answers['POST /auth/pending-sign-up/session'] = () =>
          refusal(409, code: 'pending_sign_up_unverified');

      await press(tester, _resend);

      expect(requests(), resendThenSession);
      expect(find.text(_notYet), findsOneWidget);
      expect(path(), MagicStarterConfig.pendingSignUpRoute());
      expect(await stored(), contains(_handle));
    });

    // Asking for the session here would sign the person in under the address
    // they were replacing.
    testWidgets('a changed address with nothing left to mail asks for no '
        'session', (tester) async {
      await store();
      await open(tester);
      answers['PUT /auth/pending-sign-up'] = () =>
          refusal(422, code: 'pending_sign_up_invalid');
      answers['POST /auth/pending-sign-up/session'] = session;

      await press(tester, _change);
      await tester.enterText(find.byType(EditableText), 'grace@example.com');
      await tester.ensureVisible(find.text(_submit));
      await tester.tap(find.text(_submit));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(requests(), <String>['PUT /auth/pending-sign-up']);
      expect(await Auth.hasToken(), isFalse);
      expect(path(), MagicStarterConfig.loginRoute());
      expect(await stored(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    for (final (String after, bool isReplaced) in <(String, bool)>[
      ('was dropped does not bring it back', false),
      ('was replaced leaves the newer one', true),
    ]) {
      testWidgets('a resend answered after its sign-up $after', (tester) async {
        final controller = MagicStarterPendingSignUpController.instance;
        await store();
        await open(tester);
        final Completer<MagicResponse> answer = Completer<MagicResponse>();
        answers['POST /auth/pending-sign-up/resend'] = () => answer.future;

        await tester.tap(find.text(_resend));
        await tester.pump();
        await MagicStarterPendingSignUpController.forgetStored();
        if (isReplaced) {
          await controller.keep(<String, dynamic>{
            'handle': 'newer',
            'email': 'grace@example.com',
            'expires_at': expiry(),
          });
        }
        answer.complete(pending());
        await tester.pumpAndSettle();

        expect(controller.email, isReplaced ? 'grace@example.com' : isNull);
        expect(await stored(), isReplaced ? contains('newer') : isNull);
        expect(controller.isMailSent, isFalse);
      });
    }

    testWidgets('back to sign-in keeps the handle', (tester) async {
      await store();
      await open(tester);

      await press(tester, trans('auth.back_to_login'));

      expect(path(), MagicStarterConfig.loginRoute());
      expect(await stored(), contains(_handle));
    });
  });

  group('the kept handle', () {
    testWidgets('a restart opens the page again from it', (tester) async {
      await open(tester, location: '/auth/register');
      answers['POST /auth/register'] = pending;
      await register(tester);

      // A new controller holds nothing of the old one.
      MagicStarterPendingSignUpController.instance.dispose();
      Magic.delete<MagicStarterPendingSignUpController>();
      MagicRoute.to('/auth/login');
      await tester.pumpAndSettle();
      MagicRoute.to(MagicStarterConfig.pendingSignUpRoute());
      await tester.pumpAndSettle();

      expect(find.text('ada@example.com'), findsOneWidget);
    });

    testWidgets('an expired one is dropped and nothing is asked', (
      tester,
    ) async {
      await store(expiresAt: expiry(const Duration(minutes: -1)));
      await open(tester);

      expect(path(), MagicStarterConfig.loginRoute());
      expect(await stored(), isNull);
      expect(requests(), isEmpty);
    });

    testWidgets('without one the page leads to sign-in', (tester) async {
      await open(tester);

      expect(path(), MagicStarterConfig.loginRoute());
    });

    testWidgets('a sign-out drops it', (tester) async {
      await store();
      await Auth.login(<String, dynamic>{
        'token': 'guest-token',
      }, MagicStarterAuthUser.fromMap(<String, dynamic>{'id': 1}));
      MagicStarterServiceProvider(MagicApp.instance).register();
      await MagicStarterServiceProvider(MagicApp.instance).boot();

      await Auth.logout();
      await tester.pump();

      expect(await stored(), isNull);
    });

    testWidgets('reaches no URL, route or log', (tester) async {
      await open(tester, location: '/auth/register');
      answers['POST /auth/register'] = pending;
      answers['POST /auth/pending-sign-up/resend'] = pending;
      answers['PUT /auth/pending-sign-up'] = pending;
      answers['POST /auth/pending-sign-up/session'] = () =>
          throw StateError('no network');

      await register(tester);
      await press(tester, _check);
      await tester.tap(find.text(_resend));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 60));
      await press(tester, _change);
      await tester.enterText(find.byType(EditableText), 'ada@example.com');
      await press(tester, _submit);
      await tester.pump(const Duration(seconds: 60));

      for (final (MagicRequest request, _) in server.recorded) {
        expect(
          '${request.url} ${request.queryParameters}',
          isNot(contains(_handle)),
        );
      }
      expect(visited.join(' '), isNot(contains(_handle)));
      expect(log.entries, isNotEmpty);
      for (final FakeLogEntry entry in log.entries) {
        expect('${entry.message} ${entry.context}', isNot(contains(_handle)));
      }
    });

    testWidgets('lives in the Vault alone', (tester) async {
      await open(tester, location: '/auth/register');
      answers['POST /auth/register'] = pending;

      await register(tester);

      vault.assertWritten(MagicStarterPendingSignUpController.vaultKey);
    });
  });

  group('back in the foreground', () {
    Future<void> leaveAndReturn(WidgetTester tester) async {
      for (final AppLifecycleState state in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    testWidgets('the page asks once, stays quiet while unproven and never '
        'polls', (tester) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/session'] = () =>
          refusal(409, code: 'pending_sign_up_unverified');
      await tester.pump(const Duration(minutes: 10));
      expect(requests(), isEmpty);

      await leaveAndReturn(tester);

      expect(requests(), <String>['POST /auth/pending-sign-up/session']);
      expect(find.text(_notYet), findsNothing);
      expect(MagicStarterPendingSignUpController.instance.isError, isFalse);
    });

    testWidgets('a proven address signs in on return', (tester) async {
      await store();
      await open(tester);
      answers['POST /auth/pending-sign-up/session'] = session;

      await leaveAndReturn(tester);

      expect(Auth.check(), isTrue);
      expect(path(), '/');
    });

    /// Returns to the app and holds the quiet question unanswered.
    Future<Completer<MagicResponse>> askAndHold(WidgetTester tester) async {
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      answers['POST /auth/pending-sign-up/session'] = () => answer.future;
      for (final AppLifecycleState state in <AppLifecycleState>[
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();

      return answer;
    }

    testWidgets('a link opened while the question is out is still replayed', (
      tester,
    ) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = await askAndHold(tester);
      answers['GET /auth/pending-sign-up/verify/9/AbC123'] = session;

      MagicRoute.to('/auth/verify-sign-up?$_linkQuery');
      await tester.pump();
      answers['POST /auth/pending-sign-up/session'] = session;
      answer.complete(refusal(409, code: 'pending_sign_up_unverified'));
      await tester.pumpAndSettle();

      expect(requests(), <String>[
        'POST /auth/pending-sign-up/session',
        'GET /auth/pending-sign-up/verify/9/AbC123',
        'POST /auth/pending-sign-up/session',
      ]);
      expect(Auth.check(), isTrue);
    });

    testWidgets('a handle refused while a link is being replayed leaves the '
        'link page on screen', (tester) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = await askAndHold(tester);
      answers['GET /auth/pending-sign-up/verify/9/AbC123'] = () =>
          Http.response(<String, dynamic>{'data': null}, 200);

      MagicRoute.to('/auth/verify-sign-up?$_linkQuery');
      await tester.pump();
      answer.complete(refusal(422, code: 'pending_sign_up_invalid'));
      await tester.pumpAndSettle();

      expect(path(), '/auth/verify-sign-up');
      expect(find.text(_proven), findsOneWidget);
      expect(await stored(), isNull);
    });

    testWidgets('a press while the question is out shows its own answer', (
      tester,
    ) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = await askAndHold(tester);

      await tester.tap(find.text(_check));
      await tester.pump();
      answers['POST /auth/pending-sign-up/session'] = () =>
          refusal(409, code: 'pending_sign_up_unverified');
      answer.complete(refusal(409, code: 'pending_sign_up_unverified'));
      await tester.pumpAndSettle();

      expect(requests(), hasLength(2));
      expect(find.text(_notYet), findsOneWidget);
    });

    testWidgets('a press that waited for a question which was throttled asks '
        'nothing more', (tester) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = await askAndHold(tester);

      await tester.tap(find.text(_check));
      await tester.pump();
      answer.complete(refusal(429, retryAfter: '20'));
      await tester.pump();
      await tester.pump();

      expect(requests(), hasLength(1));
      expect(find.text(_tooMany), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('a press that waited for a question which signed in asks '
        'nothing more', (tester) async {
      await store();
      await open(tester);
      final Completer<MagicResponse> answer = await askAndHold(tester);

      await tester.tap(find.text(_check));
      await tester.pump();
      answer.complete(session());
      await tester.pumpAndSettle();

      expect(requests(), hasLength(1));
      expect(path(), '/');
    });
  });

  test("every call asks a subclass's restore()", () async {
    final _CountingSignUpController controller = _CountingSignUpController();
    addTearDown(controller.dispose);
    await store();
    answers['GET /auth/pending-sign-up/verify/9/AbC123'] = () =>
        Http.response(<String, dynamic>{});

    for (final Future<Object?> Function() call in <Future<Object?> Function()>[
      controller.checkSession,
      controller.resend,
      () => controller.changeEmail('grace@example.com'),
      () => controller.verifyLink(
        id: '9',
        hash: 'AbC123',
        expires: '1900000000',
        signature: 'sig',
      ),
    ]) {
      final int before = controller.restores;
      await call();
      expect(controller.restores, before + 1);
    }
  });

  group('the mailed link', () {
    const String link = '/auth/verify-sign-up?$_linkQuery';
    const String request = 'GET /auth/pending-sign-up/verify/9/AbC123';
    const String swap = 'POST /auth/pending-sign-up/session';

    /// The session the sign-up waiting on this device is swapped for.
    MagicResponse own() => Http.response(<String, dynamic>{
      'data': <String, dynamic>{
        'token': 'own-token',
        'user': <String, dynamic>{'id': 9, 'name': 'Ada'},
      },
    });

    /// Lets a page just opened build and ask, its spinner still turning.
    Future<void> arrive(WidgetTester tester) async {
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('replays the signed link, signs in with the handle and drops '
        'it', (tester) async {
      await store();
      answers[request] = session;
      answers[swap] = own;

      await open(tester, location: link);

      expect(requests(), <String>[request, swap]);
      expect(server.recorded.first.$1.queryParameters, <String, dynamic>{
        'expires': '1900000000',
        'signature': 'sig',
      });
      expect(bodyOf(swap), <String, dynamic>{'handle': _handle});
      expect(await Auth.getToken(), 'own-token');
      expect(revoked(), <String>['Bearer new-token']);
      expect(path(), '/');
      expect(await stored(), isNull);
    });

    for (final (String viewer, bool isGuest) in <(String, bool)>[
      ('nobody', false),
      ('a guest', true),
    ]) {
      testWidgets('signs $viewer in to nothing where no sign-up waits', (
        tester,
      ) async {
        if (isGuest) await signIn(1, isGuest: true);
        answers[request] = session;

        await open(tester, location: link);

        expect(requests(), <String>[request]);
        expect(find.text(_proven), findsOneWidget);
        expect(Auth.id(), isGuest ? 1 : isNull);
        expect(await Auth.getToken(), isGuest ? 'token-1' : isNull);
        expect(revoked(), <String>['Bearer new-token']);
        await press(tester, trans('auth.back_to_login'));
        expect(path(), MagicStarterConfig.loginRoute());
      });
    }

    for (final (int status, String code, bool isKept) in <(int, String, bool)>[
      (409, 'pending_sign_up_unverified', true),
      (422, 'pending_sign_up_invalid', false),
    ]) {
      testWidgets('of another sign-up than the one waiting ($status) signs in '
          'to neither', (tester) async {
        await store();
        answers[request] = session;
        answers[swap] = () => refusal(status, code: code);

        await open(tester, location: link);

        expect(find.text(_proven), findsOneWidget);
        expect(path(), '/auth/verify-sign-up');
        expect(Auth.check(), isFalse);
        expect(revoked(), <String>['Bearer new-token']);
        expect(await stored(), isKept ? contains(_handle) : isNull);
      });
    }

    testWidgets('proven elsewhere before, it still signs in the sign-up that '
        'waits', (tester) async {
      await store();
      answers[request] = () => Http.response(<String, dynamic>{'data': null});
      answers[swap] = own;

      await open(tester, location: link);

      expect(await Auth.getToken(), 'own-token');
      expect(path(), '/');
    });

    testWidgets('whose sign-in failed can be asked again', (tester) async {
      await store();
      answers[request] = session;
      answers[swap] = () => refusal(429, retryAfter: '30');
      await open(tester, location: link);

      expect(find.text(_tooMany), findsOneWidget);
      expect(await stored(), contains(_handle));
      await tester.pump(const Duration(seconds: 30));
      answers[request] = () => Http.response(<String, dynamic>{'data': null});
      answers[swap] = own;
      await press(tester, 'Try again');

      expect(await Auth.getToken(), 'own-token');
    });

    testWidgets('keeps a sign-in made while its own was out', (tester) async {
      await store();
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      answers[request] = session;
      answers[swap] = () => answer.future;
      await open(tester);
      MagicRoute.to(link);
      await arrive(tester);

      await signIn(5);
      answer.complete(own());
      await tester.pumpAndSettle();

      expect(Auth.id(), 5);
      expect(find.text(_provenOther), findsOneWidget);
      expect(revoked(), <String>['Bearer new-token', 'Bearer own-token']);
    });

    testWidgets('a newer link opened over the page is replayed', (
      tester,
    ) async {
      const String newer = 'GET /auth/pending-sign-up/verify/9/NewHash';
      answers[request] = () =>
          refusal(422, code: 'pending_sign_up_link_invalid');
      answers[newer] = session;
      answers[swap] = own;
      await store();
      await open(tester, location: link);
      expect(find.text(_dead), findsOneWidget);

      MagicRoute.to(link.replaceFirst('AbC123', 'NewHash'));
      await tester.pumpAndSettle();

      expect(requests(), <String>[request, newer, swap]);
      expect(Auth.check(), isTrue);
    });

    for (final (String pressed, String call, int status, String? code)
        in <(String, String, int, String?)>[
          (_resend, 'POST /auth/pending-sign-up/resend', 202, null),
          (
            _check,
            'POST /auth/pending-sign-up/session',
            409,
            'pending_sign_up_unverified',
          ),
        ]) {
      testWidgets('the late answer of "$pressed" does not overwrite a link '
          'opened meanwhile', (tester) async {
        await store();
        await open(tester);
        final Completer<MagicResponse> answer = Completer<MagicResponse>();
        answers[call] = () => answer.future;
        answers[request] = () =>
            refusal(422, code: 'pending_sign_up_link_invalid');

        await tester.tap(find.text(pressed));
        await tester.pump();
        MagicRoute.to(link);
        await arrive(tester);
        answer.complete(
          status == 202 ? pending() : refusal(status, code: code),
        );
        await tester.pumpAndSettle();

        expect(find.text(_dead), findsOneWidget);
        expect(find.text(_proven), findsNothing);
      });
    }

    testWidgets('a link opened again while the server holds it says when to '
        'try again', (tester) async {
      answers[request] = () => refusal(429, retryAfter: '30');
      await open(tester, location: link);

      MagicRoute.to('/auth/login');
      await tester.pumpAndSettle();
      MagicRoute.to(link);
      await tester.pumpAndSettle();

      expect(requests(), <String>[request]);
      expect(find.text(_tooMany), findsOneWidget);
      expect(find.textContaining('Try again ·'), findsOneWidget);
    });

    testWidgets(
      'an expired handle met on return does not leave the link page',
      (tester) async {
        addTearDown(Carbon.setTestNow);
        await store();
        await open(tester);
        answers[request] = () => Http.response(<String, dynamic>{'data': null});
        Carbon.setTestNow(Carbon.now().addDays(2));

        for (final AppLifecycleState state in <AppLifecycleState>[
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        MagicRoute.to(link);
        await tester.pumpAndSettle();

        expect(path(), '/auth/verify-sign-up');
        expect(find.text(_proven), findsOneWidget);
      },
    );

    testWidgets('a superseded link leaves no wait on the newer one', (
      tester,
    ) async {
      const String newer = 'GET /auth/pending-sign-up/verify/9/NewHash';
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      answers[request] = () => answer.future;
      answers[newer] = () => Http.response(<String, dynamic>{}, 500);
      await store();
      await open(tester);
      MagicRoute.to(link);
      await arrive(tester);

      MagicRoute.to(link.replaceFirst('AbC123', 'NewHash'));
      await arrive(tester);
      answer.complete(refusal(429, retryAfter: '30'));
      await tester.pumpAndSettle();

      expect(requests().last, newer);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('a second opening says the address is proven already', (
      tester,
    ) async {
      answers[request] = () => Http.response(<String, dynamic>{
        'data': null,
        'message': 'Your email address is already verified.',
      });

      await open(tester, location: link);

      expect(find.text(_proven), findsOneWidget);
      expect(Auth.check(), isFalse);
      await press(tester, trans('auth.back_to_login'));
      expect(path(), MagicStarterConfig.loginRoute());
    });

    for (final (int status, String? code) in <(int, String?)>[
      (422, 'pending_sign_up_link_invalid'),
      (403, null),
    ]) {
      testWidgets('a dead link ($status) says so, with a way to sign-in', (
        tester,
      ) async {
        answers[request] = () => refusal(status, code: code);

        await open(tester, location: link);

        expect(find.text(_dead), findsOneWidget);
        await press(tester, trans('auth.back_to_login'));
        expect(path(), MagicStarterConfig.loginRoute());
      });
    }

    testWidgets('a 429 says when to try again, and the same link is asked '
        'again', (tester) async {
      answers[request] = () => refusal(429, retryAfter: '30');
      await open(tester, location: link);

      expect(find.text(_tooMany), findsOneWidget);
      expect(find.text('Try again · 0:30'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      answers[request] = session;
      await press(tester, 'Try again');

      expect(find.text(_proven), findsOneWidget);
    });

    testWidgets('a link without its parts asks nothing', (tester) async {
      await open(tester, location: '/auth/verify-sign-up?id=..&hash=a');

      expect(find.text(_dead), findsOneWidget);
      expect(requests(), isEmpty);
    });

    testWidgets('opened over another account, it keeps that session and '
        'revokes the new one', (tester) async {
      await signIn(1);
      await store();
      answers[request] = session;

      await open(tester, location: link);

      expect(requests(), <String>[request]);
      expect(find.text(_provenOther), findsOneWidget);
      expect(await Auth.getToken(), 'token-1');
      expect(Auth.id(), 1);
      expect(revoked(), <String>['Bearer new-token']);
    });

    testWidgets('a guest whose sign-up waits here is signed in to the new '
        'account', (tester) async {
      await signIn(1, isGuest: true);
      await store();
      answers[request] = session;
      answers[swap] = own;

      await open(tester, location: link);

      expect(Auth.id(), 9);
      expect(await Auth.getToken(), 'own-token');
    });
  });

  group('the routes and views', () {
    test('are registered only with registration on', () {
      final MagicStarterManager manager = MagicStarterManager();
      expect(manager.view.has('auth.pending_sign_up'), isTrue);
      expect(manager.view.has('auth.verify_sign_up'), isTrue);

      Config.set('magic_starter.features.registration', false);
      final MagicStarterManager off = MagicStarterManager();
      expect(off.view.has('auth.pending_sign_up'), isFalse);
      expect(off.view.has('auth.verify_sign_up'), isFalse);
    });

    testWidgets('the link page is open to a signed-in viewer and the waiting '
        'page is not', (tester) async {
      await Auth.login(<String, dynamic>{
        'token': 'mine',
      }, MagicStarterAuthUser.fromMap(<String, dynamic>{'id': 1}));

      await open(tester);

      expect(path(), '/');
    });
  });
}
