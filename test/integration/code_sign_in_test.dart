import 'dart:async';

import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// A vault whose writes outlast a frame, as a platform keychain's can: the
/// guest redirect closes the page while the login still runs.
class _SlowVault extends FakeVaultService {
  @override
  Future<void> put(String key, String value) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await super.put(key, value);
  }
}

/// A code sign-in, the guest redirect and the intended url together: the session
/// the page logs in closes the page itself.
void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    setUpMagicStarterForTests();
    Log.fake();
    Magic.singleton('vault', _SlowVault.new);

    Config.set('auth', {
      'defaults': {'guard': 'api'},
      'guards': {
        'api': {'driver': 'bearer'},
      },
    });
    Magic.singleton('auth', AuthManager.new);
    Auth.manager.forgetGuards();

    Config.set('magic_starter.features.device_code', true);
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
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  /// Opens the gated `/invitation` signed out, then the sign-in page at [path].
  Future<void> openInvitation(WidgetTester tester, String path) async {
    tester.view.physicalSize = const Size(1600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Http.fake((MagicRequest request) {
      if (request.url == MagicStarterDeviceCodeController.issuePath) {
        return Http.response({
          'device_code': 'device-secret',
          'user_code': 'ABCD-EFGH',
          'verification_uri': 'https://example.com/link',
          'verification_uri_complete':
              'https://example.com/link?code=ABCD-EFGH',
          'expires_in': 600,
          'interval': 5,
        });
      }

      return Http.response({
        'data': {
          'token': 'session-token',
          'user': {'id': 7, 'name': 'Ada', 'email': 'ada@example.com'},
        },
      });
    });
    MagicRoute.page('/', () => const Text('home-page'));
    MagicRoute.page(
      '/invitation',
      () => const Text('invitation-page'),
    ).middleware(['auth']);
    registerMagicStarterAuthRoutes();
    MagicRouter.instance.setInitialLocation('/invitation');
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
      ),
    );
    await tester.pumpAndSettle();
    expect(MagicRouter.instance.currentPath, MagicStarterConfig.loginRoute());

    MagicRoute.to(path);
    await tester.pumpAndSettle();
    expect(MagicRouter.instance.currentPath, path);
  }

  Future<void> expectInvitation(WidgetTester tester) async {
    // Frame by frame, so the redirect can land inside a vault write.
    for (int frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();

    expect(Auth.check(), isTrue);
    expect(find.text('invitation-page'), findsOneWidget);
  }

  for (final bool confirmed in [false, true]) {
    testWidgets('lands on the invitation the viewer opened '
        '(signed-in state ${confirmed ? 'on' : 'off'})', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', confirmed);
      await openInvitation(tester, MagicStarterConfig.deviceCodeRoute());

      // The first poll comes five seconds after the code.
      for (int second = 0; second < 5; second++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      if (confirmed) {
        await tester.tap(
          find.text('magic_starter.device_code.continue_button'),
        );
      }

      await expectInvitation(tester);
    });
  }

  testWidgets('a one-time code lands there too', (tester) async {
    Config.set('magic_starter.features.email_otp', true);
    await openInvitation(tester, '/auth/otp');

    unawaited(
      MagicStarterOtpController.instance.verifyOtp(
        email: 'ada@example.com',
        code: '123456',
      ),
    );

    await expectInvitation(tester);
  });
}
