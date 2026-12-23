import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The package's shipped English catalogue, so a key the page uses that the
/// stub lacks renders raw and fails here.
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

/// A guard of an app's own, without a read the server has to answer.
class _CachedGuard implements Guard {
  _CachedGuard(this._user);

  Authenticatable? _user;

  @override
  final ValueNotifier<int> stateNotifier = ValueNotifier<int>(0);

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async =>
      _user = user;

  @override
  Future<void> logout() async => _user = null;

  @override
  bool check() => _user != null;

  @override
  bool get guest => !check();

  @override
  T? user<T extends Model>() => _user as T?;

  @override
  dynamic id() => _user?.authIdentifier;

  @override
  void setUser(Authenticatable user) => _user = user;

  @override
  Future<bool> hasToken() async => check();

  @override
  Future<String?> getToken() async => 'token-1';

  @override
  Future<bool> refreshToken() async => false;

  @override
  Future<void> restore() async {}
}

const String _confirm = 'I have confirmed it';
const String _resend = 'Send the email again';
const String _change = 'Use a different address';
const String _submit = 'Send the link to this address';
const String _refused =
    'We could not change the address. Check it and try again.';
const String _signedOut =
    'Sign in again. If you opened the link in the mail, your address is '
    'confirmed.';

/// The gate, the notice page behind it and the login route, on the starter's
/// own routes and a real guard.
void main() {
  late FakeNetworkDriver server;

  /// What the server answers, by method and url.
  final Map<String, FutureOr<MagicResponse> Function()> answers =
      <String, FutureOr<MagicResponse> Function()>{};

  Map<String, dynamic> account({
    bool required = true,
    String email = 'ada@example.com',
  }) => <String, dynamic>{
    'id': 7,
    'name': 'Ada',
    'email': email,
    'has_password': true,
    'requires_email_verification': required,
  };

  MagicResponse user(Map<String, dynamic> attributes) =>
      Http.response(<String, dynamic>{'data': attributes});

  MagicResponse refusal(int status, String message) =>
      Http.response(<String, dynamic>{
        'message': message,
        if (status == 422)
          'errors': <String, dynamic>{
            'email': <String>[message],
          },
      }, status);

  List<String> requests() => <String>[
    for (final (MagicRequest request, _) in server.recorded)
      '${request.method} ${request.url}',
  ];

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.email_verification', true);
    Magic.singleton('log', () => LogManager());
    Magic.singleton('auth', () => AuthManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Vault.fake();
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
      'verified': EnsureEmailVerified.new,
    });
    for (final String ability in <String>[
      'delete-account',
      'update-email',
      'verify-email',
    ]) {
      Gate.define('starter.$ability', (_, [_]) => true);
    }

    answers.clear();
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
    Kernel.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.email_verification', null);
    Config.set('magic_starter.features.email_otp', null);
  });

  /// Opens a gated page as an account that has to prove its address.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Future<void> Function()? start,
    List<String> homeMiddleware = const <String>[],
    Widget? app,
    String location = '/plans',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    await Auth.login(<String, dynamic>{
      'token': 'token-1',
    }, MagicStarterAuthUser.fromMap(account()));
    await start?.call();
    registerMagicStarterAuthRoutes();
    MagicRoute.page('/', () => const Text('home')).middleware(homeMiddleware);
    MagicRoute.page(
      '/plans',
      () => const Text('plans'),
    ).middleware(<String>['auth', 'verified']);
    MagicRouter.instance.setInitialLocation(location);

    await tester.pumpWidget(
      app ??
          MaterialApp.router(
            routerConfig: MagicRouter.instance.routerConfig,
            builder: (context, child) =>
                WindTheme(data: WindThemeData(), child: child!),
          ),
    );
    await tester.pumpAndSettle();
    // The countdown outlives the page, as the server's limit does.
    addTearDown(() => MagicStarterAuthController.instance.dispose());
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  String? path() => MagicRouter.instance.currentPath;
  int countdown() =>
      MagicStarterAuthController.instance.verificationResendCountdown.value;

  testWidgets('a held account sees the whole address, and goes on to the page '
      'it asked for once the server says it is proven', (tester) async {
    await open(tester);

    expect(path(), MagicStarterConfig.verifyEmailNoticeRoute());
    expect(find.text('ada@example.com'), findsOneWidget);
    expect(requests(), isEmpty);

    answers['GET /auth/user'] = () => user(account(required: false));
    await press(tester, _confirm);

    expect(requests(), <String>['GET /auth/user']);
    expect(find.text('plans'), findsOneWidget);
  });

  for (final (String what, MagicResponse Function() answer, String sentence)
      in <(String, MagicResponse Function(), String)>[
        (
          'still unproven',
          () => user(account()),
          'This address is not confirmed yet. Open the link in the email, then '
              'try again.',
        ),
        (
          'an answer that failed',
          () => refusal(500, 'Server Error'),
          'We could not check just now. Please try again.',
        ),
      ]) {
    testWidgets('$what keeps the page and says so', (tester) async {
      await open(tester);

      answers['GET /auth/user'] = answer;
      await press(tester, _confirm);

      expect(find.text(sentence), findsOneWidget);
      expect(path(), MagicStarterConfig.verifyEmailNoticeRoute());
    });
  }

  for (final (String request, String label) in <(String, String)>[
    ('GET /auth/user', _confirm),
    ('POST /email/verification-notification', _resend),
  ]) {
    testWidgets('a session the server ended goes to sign-in, without claiming '
        'that the address is confirmed ($label)', (tester) async {
      await open(tester);

      answers['GET /auth/user'] = () => refusal(401, 'Unauthenticated.');
      answers[request] = () => refusal(401, 'Unauthenticated.');
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(path(), MagicStarterConfig.loginRoute());
      expect(find.text(_signedOut), findsOneWidget);
      expect(MagicStarterAuthController.instance.isError, isFalse);
      expect(MagicStarterAuthController.instance.isLoading, isFalse);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  }

  testWidgets('a mail that went out holds the button back and says so', (
    tester,
  ) async {
    await open(tester);

    answers['POST /email/verification-notification'] = () =>
        Http.response(<String, dynamic>{'message': 'Sent.'}, 202);
    await tester.tap(find.text(_resend));
    await tester.pump();
    await tester.pump();

    expect(find.text('We sent a new link.'), findsOneWidget);
    expect(find.text('$_resend · 1:00'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('$_resend · 0:59'), findsOneWidget);
    await tester.tap(find.text('$_resend · 0:59'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 59));

    expect(find.text(_resend), findsOneWidget);
    expect(requests(), <String>['POST /email/verification-notification']);
  });

  for (final (String what, Map<String, dynamic> headers, int status, int held)
      in <(String, Map<String, dynamic>, int, int)>[
        ('a 429', <String, dynamic>{}, 429, 60),
        (
          'a 429 with a wait of its own',
          <String, dynamic>{'retry-after': '20'},
          429,
          20,
        ),
        ('a 500', <String, dynamic>{}, 500, 0),
      ]) {
    testWidgets('$what holds the button back for $held seconds', (
      tester,
    ) async {
      await open(tester);

      answers['POST /email/verification-notification'] = () => MagicResponse(
        data: <String, dynamic>{'message': 'Too Many Attempts.'},
        statusCode: status,
        headers: headers,
      );
      await tester.tap(find.text(_resend));
      await tester.pump();
      await tester.pump();

      expect(countdown(), held);
      expect(find.text('We sent a new link.'), findsNothing);
      expect(MagicStarterAuthController.instance.isError, isTrue);
    });
  }

  testWidgets('an address already proven elsewhere goes on without a mail', (
    tester,
  ) async {
    await open(tester);

    answers['POST /email/verification-notification'] = () =>
        Http.response(<String, dynamic>{'message': 'Already verified.'});
    answers['GET /auth/user'] = () => user(account(required: false));
    await press(tester, _resend);

    expect(countdown(), 0);
    expect(find.text('plans'), findsOneWidget);
  });

  testWidgets('a mistyped address can be changed', (tester) async {
    await open(tester);

    await press(tester, _change);
    await tester.enterText(find.byType(EditableText), 'not an address');
    await press(tester, _submit);
    expect(requests(), isEmpty);

    answers['PUT /user/profile'] = () =>
        user(account(email: 'ada@example.org'));
    answers['GET /auth/user'] = () => user(account(email: 'ada@example.org'));
    await tester.enterText(find.byType(EditableText), 'ada@example.org');
    await tester.tap(find.text(_submit));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    final (MagicRequest sent, _) = server.recorded.first;
    expect(sent.data, <String, dynamic>{'email': 'ada@example.org'});
    expect(find.text('ada@example.org'), findsOneWidget);
    expect(find.text('We sent a new link.'), findsOneWidget);
    expect(countdown(), 60);

    // The starter reloads the app for a changed user, which mounts the page
    // again.
    MagicRoute.to('/auth/verify-email');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    MagicRoute.to(MagicStarterConfig.verifyEmailNoticeRoute());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('We sent a new link.'), findsOneWidget);
  });

  testWidgets('a refused address gives no reason, and a change that failed for '
      'another cause does not blame the address', (tester) async {
    await open(tester);
    await press(tester, _change);
    await tester.enterText(find.byType(EditableText), 'taken@example.com');

    for (final (MagicResponse answer, String sentence)
        in <(MagicResponse, String)>[
          (refusal(422, 'The email has already been taken.'), _refused),
          (
            refusal(429, 'Too Many Attempts.'),
            'Too many attempts. Please wait a moment and try again.',
          ),
          (
            refusal(500, 'Server Error'),
            'Failed to send verification email. Please try again.',
          ),
          (
            refusal(0, ''),
            'Network connection failed. Please check your internet connection '
                'and try again.',
          ),
        ]) {
      answers['PUT /user/profile'] = () => answer;
      await press(tester, _submit);

      expect(find.text(sentence), findsOneWidget);
      expect(find.textContaining('taken.'), findsNothing);
      expect(countdown(), 0);
    }
  });

  for (final (String ability, String hidden, String kept)
      in <(String, String, String)>[
        ('starter.update-email', _change, _resend),
        ('starter.verify-email', _resend, _change),
      ]) {
    testWidgets('an app that denies $ability hides "$hidden"', (tester) async {
      Gate.define(ability, (_, [_]) => false);

      await open(tester);

      expect(find.text(hidden), findsNothing);
      expect(find.text(kept), findsOneWidget);
      expect(find.text(_confirm), findsOneWidget);
    });
  }

  testWidgets('a person held on the way to one page can go back to an open '
      'home', (tester) async {
    await open(tester, location: '/');
    MagicRoute.to('/plans');
    await tester.pumpAndSettle();
    expect(path(), MagicStarterConfig.verifyEmailNoticeRoute());

    await press(tester, 'Back');

    expect(find.text('home'), findsOneWidget);
    // Given up, so a later way home does not end at the held page.
    expect(MagicRouter.instance.hasIntendedUrl, isFalse);
  });

  testWidgets('back goes home at once when the page before it is held too', (
    tester,
  ) async {
    MagicRoute.page(
      '/settings',
      () => const Text('settings'),
    ).middleware(<String>['auth', 'verified']);
    await open(
      tester,
      location: '/',
      start: () async {
        Auth.manager.guard().setUser(
          MagicStarterAuthUser.fromMap(account(required: false)),
        );
      },
    );
    MagicRoute.to('/plans');
    await tester.pumpAndSettle();
    expect(find.text('plans'), findsOneWidget);

    // The server asks for a proof only from here on.
    answers['GET /auth/user'] = () => user(account());
    await Auth.refreshUser();
    MagicRoute.to('/settings');
    await tester.pumpAndSettle();
    expect(path(), MagicStarterConfig.verifyEmailNoticeRoute());

    await press(tester, 'Back');

    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('back goes home when the held page was opened directly', (
    tester,
  ) async {
    await open(tester);

    await press(tester, 'Back');

    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('there is no way back while home is held too', (tester) async {
    await open(tester, homeMiddleware: <String>['verified']);
    expect(find.text('Back'), findsNothing);
  });

  testWidgets('there is no way back while home is held through a pattern', (
    tester,
  ) async {
    final String? home = Config.get<String>('magic_starter.routes.home');
    Config.set('magic_starter.routes.home', '/pages/home');
    addTearDown(() => Config.set('magic_starter.routes.home', home));
    MagicRoute.page(
      '/pages/:slug',
      () => const Text('a page'),
    ).middleware(<String>['auth', 'verified']);

    await open(tester);

    expect(find.text('Back'), findsNothing);
  });

  testWidgets('a mailed link opened while a resend is out is still replayed', (
    tester,
  ) async {
    await open(tester);
    final MagicStarterAuthController controller =
        MagicStarterAuthController.instance;
    final Completer<MagicResponse> resend = Completer<MagicResponse>();
    answers['POST /email/verification-notification'] = () => resend.future;
    answers['GET /email/verify/7/h'] = () => refusal(403, 'Invalid signature.');

    final Future<bool> sent = controller.resendVerification();
    await tester.pump();
    await controller.doVerifyEmail(
      id: '7',
      hash: 'h',
      expires: '1',
      signature: 's',
    );
    expect(requests(), contains('GET /email/verify/7/h'));
    expect(controller.isError, isTrue);

    // The late answer is not the link's.
    resend.complete(Http.response(<String, dynamic>{}, 202));
    expect(await sent, isFalse);
    expect(controller.isError, isTrue);
  });

  testWidgets('there is no way back while every page is held', (tester) async {
    Kernel.addGlobal(EnsureEmailVerified.new);
    await open(tester);
    expect(find.text('Back'), findsNothing);
  });

  testWidgets('a guard that may answer from its cache is not taken for the '
      'server\'s word', (tester) async {
    await open(tester);
    final _CachedGuard guard = _CachedGuard(Auth.user());
    Auth.manager.forgetGuards();
    Auth.manager.extend('real', (_) => guard);

    await press(tester, _confirm);

    expect(
      find.text('We could not check just now. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('the address the link went to is a resend, not a change', (
    tester,
  ) async {
    await open(tester);

    answers['POST /email/verification-notification'] = () =>
        Http.response(<String, dynamic>{'message': 'Sent.'}, 202);
    await press(tester, _change);
    await tester.enterText(find.byType(EditableText), 'Ada@Example.com');
    await tester.tap(find.text(_submit));
    await tester.pump();
    await tester.pump();

    expect(requests(), <String>['POST /email/verification-notification']);
  });

  testWidgets('signing out while a check is out claims nothing', (
    tester,
  ) async {
    await open(tester);
    final Completer<MagicResponse> answer = Completer<MagicResponse>();
    answers['GET /auth/user'] = () => answer.future;

    await tester.tap(find.text(_confirm));
    await tester.pump();
    await tester.tap(find.text('Logout'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    answer.complete(refusal(401, 'Unauthenticated.'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(path(), MagicStarterConfig.loginRoute());
    expect(find.text(_signedOut), findsNothing);
    expect(MagicStarterAuthController.instance.isLoading, isFalse);
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });

  // Every way the starter ends a session on the person's word.
  for (final (String how, Future<void> Function(WidgetTester tester) leave)
      in <(String, Future<void> Function(WidgetTester))>[
        ('the page\'s own link', (tester) => tester.tap(find.text('Logout'))),
        ('another page\'s menu', (_) => MagicStarter.signOut()),
        ('the controller', (_) => MagicStarterAuthController.instance.logout()),
        (
          'a deleted account',
          (_) => MagicStarterProfileController.instance.doDeleteAccount(
            proof: const <String, String>{'password': 'x'},
          ),
        ),
      ]) {
    testWidgets('signing out through $how during a slow check frees the next '
        'sign-in', (tester) async {
      await open(tester);
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      answers['GET /auth/user'] = () => answer.future;
      answers['POST /user'] = () => Http.response(<String, dynamic>{});

      await tester.tap(find.text(_confirm));
      await tester.pump();
      await leave(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final MagicStarterAuthController controller =
          MagicStarterAuthController.instance;
      answers['POST /auth/login'] = () => refusal(422, 'Wrong.');
      await controller.doLogin(email: 'bo@example.com', password: 'x');
      expect(requests(), contains('POST /auth/login'));
      expect(controller.isError, isTrue);

      // The late answer leaves the sign-in's own state alone.
      answer.complete(refusal(401, 'Unauthenticated.'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.isError, isTrue);
      expect(find.text(_signedOut), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });
  }

  testWidgets('the controller keeps the wait whoever asks', (tester) async {
    await open(tester);
    final MagicStarterAuthController controller =
        MagicStarterAuthController.instance;
    answers['POST /email/verification-notification'] = () =>
        Http.response(<String, dynamic>{'message': 'Sent.'}, 202);

    expect(await controller.resendVerification(), isTrue);
    expect(await controller.resendVerification(), isFalse);
    expect(await controller.changeVerificationEmail('ada@example.com'), false);

    expect(requests(), <String>['POST /email/verification-notification']);
    expect(countdown(), 60);
    // Said, since the form that asked for the same address has no countdown.
    expect(
      controller.rxStatus.message,
      'Too many attempts. Please wait a moment and try again.',
    );

    // Another address is another request, with no wait of its own.
    answers['PUT /user/profile'] = () => user(account(email: 'b@example.com'));
    answers['GET /auth/user'] = () => user(account(email: 'b@example.com'));
    expect(await controller.changeVerificationEmail('b@example.com'), isTrue);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('a proof given elsewhere goes on to the page asked for', (
    tester,
  ) async {
    await open(tester);

    answers['GET /auth/user'] = () => user(account(required: false));
    await Auth.refreshUser();
    await tester.pumpAndSettle();

    expect(find.text('plans'), findsOneWidget);

    // Arrived, so a later way home does not come back here.
    expect(MagicRouter.instance.hasIntendedUrl, isFalse);
  });

  testWidgets('the reload for a changed user does not lose the page asked '
      'for', (tester) async {
    await open(tester, app: MagicApplication(windTheme: WindThemeData()));
    expect(path(), MagicStarterConfig.verifyEmailNoticeRoute());

    // What the starter's provider does once a restore changed the user.
    answers['GET /auth/user'] = () => user(account(required: false));
    await Auth.refreshUser();
    Magic.reload();
    await tester.pumpAndSettle();

    expect(find.text('plans'), findsOneWidget);
    expect(MagicRouter.instance.hasIntendedUrl, isFalse);
  });

  testWidgets('a visitor who signs in unproven under a gated home still gets '
      'to the link they came for', (tester) async {
    await open(
      tester,
      start: Auth.logout,
      homeMiddleware: <String>['verified'],
    );
    expect(path(), MagicStarterConfig.loginRoute());

    answers['POST /auth/login'] = () => Http.response(<String, dynamic>{
      'data': <String, dynamic>{'token': 'token-2', 'user': account()},
    });
    await MagicStarterAuthController.instance.doLogin(
      email: 'ada@example.com',
      password: 'secret-123',
    );
    await tester.pumpAndSettle();
    expect(path(), MagicStarterConfig.verifyEmailNoticeRoute());

    answers['GET /auth/user'] = () => user(account(required: false));
    await press(tester, _confirm);

    expect(find.text('plans'), findsOneWidget);
    expect(MagicRouter.instance.hasIntendedUrl, isFalse);
  });

  for (final int ms in <int>[0, 5, 50, 500]) {
    testWidgets('a cold start whose proof arrives after $ms ms opens the page '
        'asked for', (tester) async {
      answers['GET /auth/user'] = () async {
        await Future<void>.delayed(Duration(milliseconds: ms));

        return user(account(required: false));
      };
      await open(tester, start: Auth.restore);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(requests(), <String>['GET /auth/user']);
      expect(find.text('plans'), findsOneWidget);
    });
  }

  testWidgets('a check that answers on another page leaves the person there', (
    tester,
  ) async {
    await open(tester);
    final Completer<MagicResponse> answer = Completer<MagicResponse>();
    answers['GET /auth/user'] = () => answer.future;

    await tester.tap(find.text(_confirm));
    await tester.pump();
    MagicRoute.to('/auth/verify-email');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    answer.complete(user(account(required: false)));
    await tester.pump(const Duration(milliseconds: 500));

    expect(path(), '/auth/verify-email');
  });

  testWidgets('a wait belongs to the account it was given to', (tester) async {
    await open(tester);

    answers['POST /email/verification-notification'] = () => MagicResponse(
      data: <String, dynamic>{},
      statusCode: 429,
      headers: <String, dynamic>{'retry-after': '900'},
    );
    await tester.tap(find.text(_resend));
    await tester.pump();
    expect(countdown(), 900);

    await Auth.logout();
    await Auth.login(<String, dynamic>{
      'token': 'token-2',
    }, MagicStarterAuthUser.fromMap({...account(), 'id': 8}));
    await tester.pump();

    expect(countdown(), 0);
    expect(MagicStarterAuthController.instance.isVerificationMailSent, isFalse);
  });

  testWidgets('a changed address is named only until the server knows it', (
    tester,
  ) async {
    final MagicStarterAuthController controller =
        MagicStarterAuthController.instance;
    await open(tester);

    // The server still reports the old one: the page names the new.
    answers['PUT /user/profile'] = () => user(account());
    answers['GET /auth/user'] = () => user(account());
    expect(await controller.changeVerificationEmail('b@example.com'), isTrue);
    expect(controller.verificationEmail, 'b@example.com');

    // Proven, then changed back in settings: the server's word counts.
    for (final String email in <String>['b@example.com', 'ada@example.com']) {
      answers['GET /auth/user'] = () => user(account(email: email));
      await Auth.refreshUser();
      expect(controller.verificationEmail, email);
    }
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('an answer after the controller closed writes nothing', (
    tester,
  ) async {
    await open(tester);
    final MagicStarterAuthController controller =
        MagicStarterAuthController.instance;
    final Completer<MagicResponse> answer = Completer<MagicResponse>();
    answers['POST /email/verification-notification'] = () => answer.future;
    final FakeLogManager log = Log.fake();

    final Future<bool> sent = controller.resendVerification();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    answer.complete(Http.response(<String, dynamic>{}, 202));

    expect(await sent, isFalse);
    log.assertNothingLogged('error');
    expect(controller.forgetResetLink, returnsNormally);
  });

  testWidgets('support is one tap away while the feature is on', (
    tester,
  ) async {
    Config.set('magic_starter.features.support', true);
    addTearDown(() => Config.set('magic_starter.features.support', null));
    MagicRoute.page('/support', () => const Text('support page'));

    await open(tester);
    await press(tester, 'Support');

    expect(find.text('support page'), findsOneWidget);
  });

  testWidgets('the account can be deleted from here', (tester) async {
    await open(tester);
    expect(find.text('Support'), findsNothing);

    await press(tester, 'Delete Account');

    expect(find.text('Delete now, permanently'), findsOneWidget);
  });

  testWidgets('fits a small phone at twice the text size', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await open(tester, size: const Size(375, 667));
    expect(tester.takeException(), isNull);
    await press(tester, _change);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Delete Account'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('draws its header and footer slots', (tester) async {
    MagicStarter.view
      ..slot('auth.verify_email_notice', 'header', (_) => const Text('above'))
      ..slot('auth.verify_email_notice', 'footer', (_) => const Text('below'));

    await open(tester);

    expect(find.text('above'), findsOneWidget);
    expect(find.text('below'), findsOneWidget);
  });
}
