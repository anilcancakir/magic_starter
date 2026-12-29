import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

const String _twoFactor = 'magic_starter.features.two_factor';
const String _challengeSwitch = 'magic_starter.features.two_factor_challenge';
const String _challengeRoute = '/auth/two-factor-challenge';

Map<String, dynamic> _challenge() => <String, dynamic>{
  'two_factor': true,
  'two_factor_token': 'challenge-token',
};

class _Bridge implements MagicStarterSocialAuth {
  @override
  Future<Map<String, dynamic>> signIn(String provider) async => _challenge();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAuthManager auth;

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Log.fake();
    Vault.fake();
    auth = Auth.fake();
    Http.fake((MagicRequest request) {
      if (request.url == MagicStarterDeviceCodeController.issuePath) {
        return Http.response(<String, dynamic>{
          'device_code': 'dvc_code',
          'user_code': 'BCDF-GHJK',
          'verification_uri': 'https://example.com/device',
          'verification_uri_complete': 'https://example.com/device?code=BCDF',
          'expires_in': 600,
          'interval': 5,
        });
      }

      return Http.response(_challenge());
    });
    Config.set('magic_starter.features.device_code', true);
    Config.set('magic_starter.features.guest_auth', true);
    Config.set('magic_starter.features.email_otp', true);
  });

  tearDown(() {
    Http.unfake();
    Auth.unfake();
    Vault.unfake();
    Log.unfake();
    Kernel.flush();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
    for (final String key in <String>[
      _twoFactor,
      _challengeSwitch,
      'magic_starter.features.device_code',
      'magic_starter.features.guest_auth',
      'magic_starter.features.email_otp',
    ]) {
      Config.set(key, null);
    }
  });

  /// Boots the starter's auth routes with the two toggles, on a page to sign
  /// in from. [ownPage] registers a challenge page of the app's own.
  Future<void> boot(
    WidgetTester tester, {
    bool? twoFactor,
    bool? challenge,
    bool ownPage = false,
  }) async {
    Config.set(_twoFactor, twoFactor);
    Config.set(_challengeSwitch, challenge);
    Kernel.registerAll(<String, MagicMiddleware Function()>{
      'auth': EnsureAuthenticated.new,
      'guest': RedirectIfAuthenticated.new,
    });
    setUpMagicStarterForTests();
    MagicStarter.useSocialAuth(_Bridge());
    MagicStarter.view.register(
      'auth.two_factor_challenge',
      () => const Text('challenge-page'),
    );
    registerMagicStarterAuthRoutes();
    MagicRoute.page('/start', () => const Text('start'));
    if (ownPage) MagicRoute.page(_challengeRoute, () => const Text('own'));
    MagicRouter.instance.setInitialLocation('/start');
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Every way of signing in, as the call that receives the challenge and
  /// answers whether the person was told something went wrong.
  final Map<String, Future<bool> Function(WidgetTester)> ways =
      <String, Future<bool> Function(WidgetTester)>{
        'the password sign-in': (WidgetTester tester) async {
          final controller = MagicStarterAuthController.instance;
          await controller.doLogin(
            email: 'ada@example.com',
            password: 'secret',
          );

          return controller.isError;
        },
        'the social sign-in': (WidgetTester tester) async {
          final controller = MagicStarterAuthController.instance;
          await controller.doSocialSignIn('google');

          return controller.isError;
        },
        'the one-time code': (WidgetTester tester) async {
          final controller = MagicStarterOtpController.instance;
          await controller.verifyOtp(email: 'ada@example.com', code: '123456');

          return controller.isError;
        },
        'the guest sign-in': (WidgetTester tester) async {
          final controller = MagicStarterGuestAuthController.instance;
          await controller.doGuestLogin();

          return controller.isError;
        },
        'the handoff': (WidgetTester tester) async {
          final controller = MagicStarterHandoffController(
            driver: () => FakeNetworkDriver(
              stubs: (MagicRequest request) => Http.response(_challenge()),
            ),
          );
          await controller.handOff(code: 'hnd_code');
          final bool offered = controller.isConfirming;
          if (offered) await controller.confirm();

          return !offered;
        },
        'the device code': (WidgetTester tester) async {
          final controller = MagicStarterDeviceCodeController();
          controller.start();
          await tester.pump(const Duration(seconds: 5));
          await tester.pump();
          final bool failed =
              controller.status == MagicStarterDeviceCodeStatus.failed;
          controller.dispose();

          return failed;
        },
      };

  for (final (String state, bool? twoFactor, bool? challenge, bool opens)
      in <(String, bool?, bool?, bool)>[
        ('unset with two_factor on', true, null, true),
        ('unset with two_factor off', false, null, false),
        ('on with two_factor off', false, true, true),
        ('off with two_factor on', true, false, false),
      ]) {
    group('the challenge switch $state', () {
      for (final MapEntry(key: way, value: signIn) in ways.entries) {
        testWidgets(
          '$way ${opens ? 'opens the challenge' : 'says so where it is'}',
          (tester) async {
            await boot(tester, twoFactor: twoFactor, challenge: challenge);

            final bool refused = await signIn(tester);
            await tester.pumpAndSettle();

            expect(refused, !opens);
            expect(
              find.text('challenge-page'),
              opens ? findsOneWidget : findsNothing,
            );
            // A refused handoff code goes to sign-in, as any dead code does.
            if (!opens && way == 'the handoff') {
              expect(
                MagicRouter.instance.currentPath,
                MagicStarterConfig.loginRoute(),
              );
            } else {
              expect(find.text('start'), opens ? findsNothing : findsOneWidget);
            }
            auth.assertLoginCount(0);
            // A refusal's own timers run out.
            await tester.pump(const Duration(seconds: 3));
          },
        );
      }

      testWidgets('registers the page and its view only when on', (
        tester,
      ) async {
        await boot(tester, twoFactor: twoFactor, challenge: challenge);

        final RouteMatchList match = MagicRouter
            .instance
            .routerConfig
            .configuration
            .findMatch(Uri.parse(_challengeRoute));

        expect(match.isError, !opens);
        expect(
          MagicStarterManager().view.has('auth.two_factor_challenge'),
          opens,
        );
        expect(
          MagicStarterManager().view.has('settings.security.two_factor'),
          twoFactor ?? false,
        );
        expect(MagicStarterConfig.hasTwoFactorFeatures(), twoFactor ?? false);
      });
    });
  }

  testWidgets('a challenge page of the app own is opened with the switch off', (
    tester,
  ) async {
    await boot(tester, ownPage: true);

    await MagicStarterAuthController.instance.doLogin(
      email: 'ada@example.com',
      password: 'secret',
    );
    await tester.pumpAndSettle();

    expect(find.text('own'), findsOneWidget);
    expect(MagicStarterAuthController.instance.isError, isFalse);
  });

  testWidgets('the challenge page stays open to a held account', (
    tester,
  ) async {
    Config.set(_challengeSwitch, true);
    Config.set('magic_starter.features.email_verification', true);
    addTearDown(
      () => Config.set('magic_starter.features.email_verification', null),
    );
    setUpMagicStarterForTests();
    auth = Auth.fake(
      user: MagicStarterAuthUser.fromMap(<String, dynamic>{
        'id': 1,
        'requires_email_verification': true,
      }),
    );

    expect(
      EnsureEmailVerified().redirectTargetFor(
        Uri.parse(_challengeRoute),
        _challengeRoute,
      ),
      isNull,
    );
  });
}
