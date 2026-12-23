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

const String _confirm = 'I have confirmed it';
const String _resend = 'Send the email again';
const String _change = 'Use a different address';
const String _submit = 'Send the link to this address';
const String _refused =
    'We could not change the address. Check it and try again.';
const String _signedOut =
    'Your email address is confirmed. Sign in again, or reset your password '
    'if you cannot.';
const String _signedOutCode =
    'Your email address is confirmed. Sign in again with a code sent to it, '
    'or reset your password.';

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
    Gate.define('starter.delete-account', (_, [_]) => true);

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
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    await Auth.login(<String, dynamic>{
      'token': 'token-1',
    }, MagicStarterAuthUser.fromMap(account()));
    registerMagicStarterAuthRoutes();
    MagicRoute.page('/', () => const Text('home'));
    MagicRoute.page(
      '/plans',
      () => const Text('plans'),
    ).middleware(<String>['auth', 'verified']);
    MagicRouter.instance.setInitialLocation('/plans');

    await tester.pumpWidget(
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

  for (final (String request, String label, bool codes)
      in <(String, String, bool)>[
        ('GET /auth/user', _confirm, false),
        ('GET /auth/user', _confirm, true),
        ('POST /email/verification-notification', _resend, false),
      ]) {
    testWidgets('a session the server ended goes to sign-in, told the address '
        'is confirmed ($label, ${codes ? 'mailed codes' : 'password only'})', (
      tester,
    ) async {
      await open(tester);
      Config.set('magic_starter.features.email_otp', codes);

      answers['GET /auth/user'] = () => refusal(401, 'Unauthenticated.');
      answers[request] = () => refusal(401, 'Unauthenticated.');
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(path(), MagicStarterConfig.loginRoute());
      expect(find.text(codes ? _signedOutCode : _signedOut), findsOneWidget);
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
  });

  testWidgets('every refused change reads the same', (tester) async {
    await open(tester);
    await press(tester, _change);
    await tester.enterText(find.byType(EditableText), 'taken@example.com');

    for (final MagicResponse answer in <MagicResponse>[
      refusal(422, 'The email has already been taken.'),
      refusal(429, 'Too Many Attempts.'),
      refusal(500, 'Server Error'),
      refusal(0, ''),
    ]) {
      answers['PUT /user/profile'] = () => answer;
      await press(tester, _submit);

      expect(find.text(_refused), findsOneWidget);
      expect(find.textContaining('taken.'), findsNothing);
      expect(countdown(), 0);
    }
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

  testWidgets('the account can be deleted from here', (tester) async {
    await open(tester);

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
