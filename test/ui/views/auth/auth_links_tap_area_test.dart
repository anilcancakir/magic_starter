import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        debugDefaultTargetPlatformOverride,
        defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The package's shipped English catalogue, flattened to the dotted keys
/// `trans()` reads.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final Map<String, dynamic> stub = jsonDecode(
      File('assets/stubs/install/en.stub').readAsStringSync(),
    ) as Map<String, dynamic>;
    final Map<String, dynamic> flat = {};

    void walk(String prefix, Map<String, dynamic> node) {
      for (final MapEntry<String, dynamic> entry in node.entries) {
        final String key = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
        final Object? value = entry.value;
        if (value is Map<String, dynamic>) {
          walk(key, value);
        } else {
          flat[key] = value;
        }
      }
    }

    walk('', stub);

    return flat;
  }
}

class _Open extends MagicMiddleware {
  @override
  Future<void> handle(void Function() next) async => next();
}

/// The text links of the guest pages take a tap in 48 px on Android, without
/// moving or resizing anything drawn.
void main() {
  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    TitleManager.reset();
    MagicRouter.reset();
    Auth.fake();
    Kernel.flush();
    Kernel.register('guest', _Open.new);
    Magic.singleton('log', LogManager.new);
    Config.set('magic_starter.features.registration', true);
    Config.set('magic_starter.features.two_factor', true);
    Config.set('magic_starter.features.phone_otp', true);
    Config.set('magic_starter.legal.terms_url', 'https://example.com/terms');
    Config.set(
      'magic_starter.legal.privacy_url',
      'https://example.com/privacy',
    );
    Magic.singleton('magic_starter', MagicStarterManager.new);
    Magic.put(MagicStarterAuthController());
    Magic.put(MagicStarterOtpController());
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    Auth.unfake();
    Kernel.flush();
    Translator.reset();
    MagicRouter.reset();
  });

  void surface(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 2400);
    addTearDown(tester.view.reset);
    // The test font draws every glyph as a square, too wide for the rows.
    tester.platformDispatcher.textScaleFactorTestValue = 0.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  /// Mounts [view] on a route of its own, which some pages read, without the
  /// guest layout around it.
  Future<void> pumpPage(WidgetTester tester, Widget Function() view) async {
    surface(tester);
    MagicRouter.reset();
    MagicRoute.page('/page', view);
    MagicRouter.instance.setInitialLocation('/page');
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (BuildContext context, Widget? child) => WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder anchor(String words) => find
      .ancestor(
        of: find.text(trans(words)),
        matching: find.byWidgetPredicate(
          (Widget w) => w is WAnchor && w.onTap != null,
        ),
      )
      .first;

  final Map<String, (Widget Function(), List<String>)> pages = {
    'sign-in': (
      () => const MagicStarterLoginView(),
      ['auth.forgot_password', 'auth.dont_have_account'],
    ),
    'sign-up': (
      () => const MagicStarterRegisterView(),
      [
        'auth.already_have_account',
        'auth.terms_of_service',
        'auth.privacy_policy',
      ],
    ),
    'forgotten password': (
      () => const MagicStarterForgotPasswordView(),
      ['auth.back_to_login'],
    ),
    'one-time code': (
      () => const MagicStarterOtpVerifyView(),
      ['auth.back_to_login'],
    ),
    'two-factor challenge': (
      () => const MagicStarterTwoFactorChallengeView(),
      ['auth.use_recovery_code'],
    ),
    'address notice': (
      () => const MagicStarterVerifyEmailNoticeView(),
      ['auth.logout'],
    ),
  };

  for (final MapEntry<String, (Widget Function(), List<String>)> page
      in pages.entries) {
    testWidgets(
      'the links of the ${page.key} page are 48 px to assistive technology '
      'on Android only',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpPage(tester, page.value.$1);

        for (final String words in page.value.$2) {
          final double height = tester.getSemantics(anchor(words)).rect.height;

          expect(
            height >= 48,
            defaultTargetPlatform == TargetPlatform.android,
            reason: '$words is $height px tall',
          );
        }
        handle.dispose();
      },
      variant: TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('nothing drawn on the ${page.key} page moves on Android', (
      tester,
    ) async {
      Future<List<Rect>> rects(TargetPlatform platform) async {
        debugDefaultTargetPlatformOverride = platform;
        await tester.pumpWidget(const SizedBox());
        await pumpPage(tester, page.value.$1);

        return [
          for (final Element element
              in find.byType(RichText, skipOffstage: false).evaluate())
            tester.getRect(find.byElementPredicate((e) => e == element)),
        ];
      }

      final List<Rect> ios = await rects(TargetPlatform.iOS);
      final List<Rect> android = await rects(TargetPlatform.android);
      debugDefaultTargetPlatformOverride = null;

      expect(ios, isNotEmpty);
      expect(android, ios);
    });
  }

  testWidgets(
    'a tap 23 px above the centre of a link follows it on Android only',
    (tester) async {
      surface(tester);
      MagicRoute.page('/', () => const Text('home'));
      registerMagicStarterAuthRoutes();
      MagicRouter.instance.setInitialLocation('/auth/login');
      await tester.pumpWidget(
        WindTheme(
          data: WindThemeData(),
          child: MaterialApp.router(
            routerConfig: MagicRouter.instance.routerConfig,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(
        tester.getCenter(anchor('auth.forgot_password')) - const Offset(0, 23),
      );
      await tester.pumpAndSettle();

      expect(
        MagicRouter.instance.currentPath,
        defaultTargetPlatform == TargetPlatform.android
            ? '/auth/forgot-password'
            : '/auth/login',
      );
    },
    variant: TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
