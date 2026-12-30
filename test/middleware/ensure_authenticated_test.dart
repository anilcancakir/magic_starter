import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// Minimal authenticated user for the fake auth manager, mirroring the
/// `_FakeUser` helper in `magic/test/routing/router_auth_refresh_test.dart`.
class _FakeUser extends Model with Authenticatable {
  @override
  String get table => 'users';

  @override
  String get resource => 'users';

  @override
  List<String> get fillable => ['id', 'name'];
}

_FakeUser _fakeUser() {
  final user = _FakeUser();
  user.fill({'id': 1, 'name': 'Alice'});
  user.exists = true;
  return user;
}

void main() {
  // The starter provider's boot reads `WidgetsBinding.instance` for its primary
  // colour fallback, and one group below boots it for real.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
  });

  tearDown(() {
    Auth.unfake();
  });

  group('EnsureAuthenticated.redirectTargetFor', () {
    /// Asks [middleware] about [url] the way the router does: the full uri,
    /// and the matched location, which carries no query.
    String? redirect(EnsureAuthenticated middleware, String url) {
      final Uri uri = Uri.parse(url);

      return middleware.redirectTargetFor(uri, uri.path);
    }

    test('leaves the required-update route alone while the feature is on', () {
      Auth.fake();
      final middleware = EnsureAuthenticated();
      final String route = MagicStarterConfig.requiredUpdateRoute();
      addTearDown(
        () => Config.set('magic_starter.features.required_update', false),
      );

      Config.set('magic_starter.features.required_update', true);
      expect(redirect(middleware, route), isNull);
      expect(MagicRouter.instance.hasIntendedUrl, isFalse);

      Config.set('magic_starter.features.required_update', false);
      expect(redirect(middleware, route), MagicStarterConfig.loginRoute());
    });

    test('leaves the suspended route alone while the feature is on', () {
      Auth.fake();
      final middleware = EnsureAuthenticated();
      final String route = MagicStarterConfig.suspendedRoute();
      addTearDown(() => Config.set('magic_starter.features.suspensions', null));

      Config.set('magic_starter.features.suspensions', true);
      expect(redirect(middleware, route), isNull);
      expect(MagicRouter.instance.hasIntendedUrl, isFalse);

      Config.set('magic_starter.features.suspensions', false);
      expect(redirect(middleware, route), MagicStarterConfig.loginRoute());
    });

    test('redirects an unauthenticated navigation to the login route', () {
      Auth.fake();
      final middleware = EnsureAuthenticated();

      expect(redirect(middleware, '/'), MagicStarterConfig.loginRoute());
    });

    test('allows a guest already resting on the login route (no loop)', () {
      Auth.fake();
      final middleware = EnsureAuthenticated();

      expect(redirect(middleware, MagicStarterConfig.loginRoute()), isNull);
      expect(
        redirect(middleware, '${MagicStarterConfig.loginRoute()}?next=/x'),
        isNull,
      );
    });

    test('allows an authenticated navigation to any route', () {
      Auth.fake(user: _fakeUser());
      final middleware = EnsureAuthenticated();

      expect(redirect(middleware, '/'), isNull);
      expect(redirect(middleware, '/monitors'), isNull);
    });

    test(
      'sends a guest account to sign in from the device approval page alone, '
      'and back to it after',
      () {
        Config.set('magic_starter.features.device_code', true);
        Auth.fake(user: _fakeUser()..set('is_guest', true));
        final middleware = EnsureAuthenticated();
        final String approve =
            '${MagicStarterConfig.deviceApproveRoute()}?code=ABCD-EFGH';

        expect(redirect(middleware, approve), MagicStarterConfig.loginRoute());
        expect(MagicRouter.instance.pullIntendedUrl(), approve);
        expect(redirect(middleware, '/monitors'), isNull);
        expect(MagicRouter.instance.hasIntendedUrl, isFalse);
      },
    );

    test('lets a guest account through while device_code is off, when the path '
        'is the host\'s own', () {
      Config.set('magic_starter.features.device_code', false);
      Auth.fake(user: _fakeUser()..set('is_guest', true));

      expect(
        redirect(
          EnsureAuthenticated(),
          MagicStarterConfig.deviceApproveRoute(),
        ),
        isNull,
      );
    });

    test('lets an account through to the device approval page', () {
      Config.set('magic_starter.features.device_code', true);
      Auth.fake(user: _fakeUser()..set('is_guest', false));

      expect(
        redirect(
          EnsureAuthenticated(),
          MagicStarterConfig.deviceApproveRoute(),
        ),
        isNull,
      );
    });

    test('records the requested location as the intended URL before bouncing '
        'to login', () {
      Auth.fake();
      final middleware = EnsureAuthenticated();

      redirect(middleware, '/incidents/123');

      expect(MagicRouter.instance.hasIntendedUrl, isTrue);
      expect(MagicRouter.instance.pullIntendedUrl(), '/incidents/123');
    });

    test('records the query with the location, so a link survives the '
        'sign-in', () {
      Auth.fake();

      redirect(EnsureAuthenticated(), '/auth/device/approve?code=ABC');

      expect(
        MagicRouter.instance.pullIntendedUrl(),
        '/auth/device/approve?code=ABC',
      );
    });

    test('records nothing for a guest-only route that carries a query', () {
      Auth.fake();

      redirect(EnsureAuthenticated(), '/auth/reset-password?token=t');

      expect(MagicRouter.instance.hasIntendedUrl, isFalse);
    });

    test(
      'records nothing when the bounce target is itself a guest-only auth '
      'route, so a bounced visitor is never sent back to one they cannot use',
      () {
        Auth.fake();
        final middleware = EnsureAuthenticated();

        redirect(middleware, '/auth/register');
        expect(MagicRouter.instance.hasIntendedUrl, isFalse);

        redirect(middleware, '/auth/forgot-password');
        expect(MagicRouter.instance.hasIntendedUrl, isFalse);

        redirect(middleware, MagicStarterConfig.pendingSignUpRoute());
        expect(MagicRouter.instance.hasIntendedUrl, isFalse);
      },
    );

    test(
      'records nothing for the social link page while social_login is on',
      () {
        Config.set('magic_starter.features.social_login', true);
        addTearDown(
          () => Config.set('magic_starter.features.social_login', null),
        );
        Auth.fake();

        redirect(EnsureAuthenticated(), MagicStarterConfig.socialLinkRoute());

        expect(MagicRouter.instance.hasIntendedUrl, isFalse);
      },
    );

    test('records nothing for the device-code TV screen while device_code is '
        'on, which registers it as a guest route', () {
      Config.set('magic_starter.features.device_code', true);
      Auth.fake();

      redirect(EnsureAuthenticated(), '/auth/device');

      expect(MagicRouter.instance.hasIntendedUrl, isFalse);
    });

    test(
      'records a host\'s own /auth/device page while device_code is off',
      () {
        Config.set('magic_starter.features.device_code', false);
        Auth.fake();

        redirect(EnsureAuthenticated(), '/auth/device');

        expect(MagicRouter.instance.pullIntendedUrl(), '/auth/device');
      },
    );

    test('records the device approval screen, which a signed-out phone returns '
        'to after signing in', () {
      Auth.fake();

      redirect(EnsureAuthenticated(), '/auth/device/approve');

      expect(MagicRouter.instance.pullIntendedUrl(), '/auth/device/approve');
    });

    test('records nothing for an authenticated navigation', () {
      Auth.fake(user: _fakeUser());
      final middleware = EnsureAuthenticated();

      redirect(middleware, '/monitors');

      expect(MagicRouter.instance.hasIntendedUrl, isFalse);
    });
  });

  // Through the real router: the redirect is evaluated inside go_router's
  // `redirect` callback, and the sign-in lands through `navigateHome`.
  group('a signed-out visit to a link with a query', () {
    testWidgets('signs in and comes back to the link, query included', (
      tester,
    ) async {
      Auth.fake();
      Kernel.registerAll({'auth': () => EnsureAuthenticated()});
      MagicRoute.page(
        MagicStarterConfig.loginRoute(),
        () => const Text('login-page'),
      );
      MagicRoute.page('/approve', () => const _CodeEcho()).middleware(['auth']);
      MagicRouter.instance.setInitialLocation('/approve?code=ABC');

      await tester.pumpWidget(
        MaterialApp.router(routerConfig: MagicRouter.instance.routerConfig),
      );
      await tester.pumpAndSettle();
      expect(find.text('login-page'), findsOneWidget);

      await Auth.login({'token': 't'}, _fakeUser());
      _Home().navigateHome();
      await tester.pumpAndSettle();

      expect(find.text('code=ABC'), findsOneWidget);
    });
  });

  group('the intended url a sign-out recorded', () {
    /// Boots the starter provider, which is what registers the clear.
    ///
    /// Through the provider rather than a helper, because the finding this
    /// covers was that the clear used to hang off the session-scope sync's
    /// `attach()` (now magic's `SessionScope.attach()`), which is OPT-IN and
    /// which nothing in this package calls: an app that never adopted session
    /// scoping had no clear at all. Booting the provider is what every starter
    /// app does, so that is what the test does.
    Future<void> bootProvider() async {
      final provider = MagicStarterServiceProvider(MagicApp.instance);
      provider.register();
      await provider.boot();
    }

    test('is discarded when the session ends', () async {
      Auth.fake(user: _fakeUser());
      await bootProvider();

      // What EnsureAuthenticated writes down when the auth flip re-runs
      // go_router's redirects while the app is still on a protected route.
      MagicRouter.instance.setIntendedUrl('/teams/settings');

      await Auth.logout();
      await pumpEventQueue();

      expect(MagicRouter.instance.hasIntendedUrl, isFalse);
    });

    test('survives the login it was recorded for', () async {
      Auth.fake();
      await bootProvider();

      // The whole point of the intent: a deep link lands on a signed-out
      // device, the middleware records it, and the login that follows consumes
      // it. Signing in bumps the same notifier a sign-out does, so a clear hung
      // off the bump itself would eat the feature it protects.
      MagicRouter.instance.setIntendedUrl('/incidents/1');

      await Auth.login({'token': 't'}, _fakeUser());
      await pumpEventQueue();

      expect(MagicRouter.instance.pullIntendedUrl(), '/incidents/1');
    });
  });
}

/// Shows the `code` query of the page it sits in.
class _CodeEcho extends StatelessWidget {
  const _CodeEcho();

  @override
  Widget build(BuildContext context) {
    return Text(
      'code=${MagicRouter.instance.queryParameterOf(context, 'code')}',
    );
  }
}

/// The post-sign-in seam every starter controller lands through.
class _Home with NavigatesRoutes {}
