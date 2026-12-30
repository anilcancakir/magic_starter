import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String gated = '/settings/profile';
  final String notice = MagicStarterConfig.verifyEmailNoticeRoute();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.email_verification', true);
  });

  tearDown(() {
    Auth.unfake();
    MagicRouter.reset();
    for (final String key in <String>[
      'magic_starter.features.email_verification',
      'magic_starter.features.required_update',
      'magic_starter.features.suspensions',
      'magic_starter.routes.account_deletion',
      'magic_starter.routes.verify_email_notice',
      'magic_starter.email_verification.gate_routes',
    ]) {
      Config.set(key, null);
    }
  });

  void signIn(Map<String, dynamic> attributes) => Auth.fake(
    user: MagicStarterAuthUser.fromMap(<String, dynamic>{
      'id': 1,
      'email': 'ada@example.com',
      ...attributes,
    }),
  );

  String? redirect(MagicMiddleware middleware, String url) {
    final Uri uri = Uri.parse(url);

    return middleware.redirectTargetFor(uri, uri.path);
  }

  group('EnsureEmailVerified', () {
    test('sends an account that has to prove its address to the notice page, '
        'and keeps the page it asked for', () {
      signIn({'requires_email_verification': true});

      expect(redirect(EnsureEmailVerified(), '$gated?tab=2'), notice);
      expect(MagicRouter.instance.pullIntendedUrl(), '$gated?tab=2');
    });

    for (final (String who, Map<String, dynamic> attributes)
        in <(String, Map<String, dynamic>)>[
          ('a proven account', {'requires_email_verification': false}),
          (
            'a user of a server without the flag, whatever else it sends',
            {'email_verified_at': null},
          ),
        ]) {
      test('lets $who through', () {
        signIn(attributes);

        expect(redirect(EnsureEmailVerified(), gated), isNull);
        expect(MagicRouter.instance.pullIntendedUrl(), isNull);
      });
    }

    test('leaves a signed-out visitor to the auth guard', () {
      Auth.fake();

      expect(redirect(EnsureEmailVerified(), gated), isNull);
    });

    test('holds nobody while email_verification is off', () {
      Config.set('magic_starter.features.email_verification', false);
      signIn({'requires_email_verification': true});

      expect(redirect(EnsureEmailVerified(), gated), isNull);
    });

    test('leaves support, deletion, sign-in and the notice page open', () {
      Config.set('magic_starter.routes.account_deletion', '/delete-me');
      Config.set('magic_starter.features.required_update', true);
      Config.set('magic_starter.features.suspensions', true);
      signIn({'requires_email_verification': true});

      for (final String open in <String>[
        notice,
        '/auth/verify-email',
        '/auth/login',
        '/support',
        '/support/7',
        '/delete-me',
        MagicStarterConfig.requiredUpdateRoute(),
        MagicStarterConfig.suspendedRoute(),
      ]) {
        expect(redirect(EnsureEmailVerified(), open), isNull, reason: open);
      }
      expect(redirect(EnsureEmailVerified(), '/supporters'), notice);
    });
  });

  test('keeps the link a gated home would replace', () {
    signIn({'requires_email_verification': true});

    expect(redirect(EnsureEmailVerified(), '/plans?x=1'), notice);
    // The guest redirect sends a finished sign-in home, over the held link.
    expect(redirect(EnsureEmailVerified(), '/'), notice);
    expect(MagicRouter.instance.pullIntendedUrl(), '/plans?x=1');

    expect(redirect(EnsureEmailVerified(), '/'), notice);
    expect(MagicRouter.instance.pullIntendedUrl(), '/');
  });

  test('compares the app\'s own paths as the router reports them', () {
    Config.set('magic_starter.routes.account_deletion', '/hesabı-sil');
    Config.set('magic_starter.routes.login', '/giriş');
    addTearDown(() => Config.set('magic_starter.routes.login', null));
    signIn({'requires_email_verification': true});

    for (final String open in <String>['/hesabı-sil', '/giriş']) {
      expect(
        redirect(EnsureEmailVerified(), Uri(path: open).path),
        isNull,
        reason: open,
      );
    }
  });

  test('holds an app page at the path of a sign-in page that is off', () {
    signIn({'requires_email_verification': true});

    for (final String page in <String>[
      'register',
      'two-factor-challenge',
      'otp',
      'device',
      'device/approve',
      'handoff',
    ]) {
      expect(
        redirect(EnsureEmailVerified(), '/auth/$page'),
        notice,
        reason: page,
      );
    }
    for (final String page in <String>['forgot-password', 'reset-password']) {
      expect(redirect(EnsureEmailVerified(), '/auth/$page'), isNull);
    }
  });

  for (final String prefix in <String>['', '/account', '/hesabım']) {
    test('holds an app page beside the auth pages under "$prefix"', () {
      for (final String feature in <String>[
        'registration',
        'two_factor',
        'email_otp',
        'device_code',
        'handoff',
        'social_login',
      ]) {
        Config.set('magic_starter.features.$feature', true);
        addTearDown(() => Config.set('magic_starter.features.$feature', null));
      }
      Config.set('magic_starter.routes.auth_prefix', prefix);
      addTearDown(() => Config.set('magic_starter.routes.auth_prefix', null));
      signIn({'requires_email_verification': true});
      final String at = Uri(path: prefix).path;

      expect(
        redirect(EnsureEmailVerified(), '$at/plans'),
        MagicStarterConfig.verifyEmailNoticeRoute(),
      );
      for (final String open in <String>[
        'login',
        'register',
        'forgot-password',
        'reset-password',
        'two-factor-challenge',
        'otp',
        'device',
        'device/approve',
        'verify-email',
        'verify-email-notice',
        'handoff',
        'social-link',
        'confirm-social-link',
      ]) {
        expect(
          redirect(EnsureEmailVerified(), '$at/$open'),
          isNull,
          reason: open,
        );
      }
    });
  }

  group('RedirectIfEmailVerified', () {
    for (final (String? intended, String target) in <(String?, String)>[
      (null, MagicStarterConfig.homeRoute()),
      ('$gated?tab=2', '$gated?tab=2'),
      ('//elsewhere.example', MagicStarterConfig.homeRoute()),
      (notice, MagicStarterConfig.homeRoute()),
    ]) {
      test('sends a proven account that asked for $intended to $target', () {
        signIn({'requires_email_verification': false});
        if (intended != null) MagicRouter.instance.setIntendedUrl(intended);

        // The router asks again when the app reloads for the changed user.
        expect(redirect(RedirectIfEmailVerified(), notice), target);
        expect(redirect(RedirectIfEmailVerified(), notice), target);
      });
    }

    test('keeps an account that has to prove its address', () {
      signIn({'requires_email_verification': true});

      expect(redirect(RedirectIfEmailVerified(), notice), isNull);
    });
  });

  group('the alias', () {
    test('is registered by the provider and leaves the app its own', () {
      addTearDown(Kernel.flush);
      Kernel.flush();
      MagicStarterServiceProvider(MagicApp.instance).register();
      expect(Kernel.resolve('verified'), isA<EnsureEmailVerified>());

      Kernel.register('verified', RedirectIfAuthenticated.new);
      MagicStarterServiceProvider(MagicApp.instance).register();
      expect(Kernel.resolve('verified'), isA<RedirectIfAuthenticated>());
    });
  });

  group('the starter\'s own pages', () {
    List<RouteDefinition> registered() {
      MagicRouter.reset();
      registerMagicStarterProfileRoutes();
      registerMagicStarterSupportRoutes();

      return <RouteDefinition>[
        for (final layout in MagicRouter.instance.mergedLayouts)
          ...layout.children,
      ];
    }

    List<dynamic> middlewareOf(String path) =>
        registered().singleWhere((route) => route.fullPath == path).middlewares;

    test('name the guard only with gate_routes on, support never', () {
      Config.set('magic_starter.features.support', true);
      addTearDown(() => Config.set('magic_starter.features.support', null));

      expect(middlewareOf('/settings'), <String>['auth']);

      Config.set('magic_starter.email_verification.gate_routes', true);
      expect(middlewareOf('/settings'), <String>['auth', 'verified']);
      expect(middlewareOf('/support'), <String>['auth']);

      Config.set('magic_starter.features.email_verification', false);
      expect(middlewareOf('/settings'), <String>['auth']);
    });
  });
}
