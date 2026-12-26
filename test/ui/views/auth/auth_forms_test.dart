import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// Names the action a form submitted, and sends nothing.
class _RecordingAuth extends MagicStarterAuthController {
  final List<String> submitted = [];

  @override
  Future<void> doLogin({
    String? email,
    String? phone,
    required String password,
    bool rememberMe = false,
  }) async => submitted.add('login $password');

  @override
  Future<void> doRegister({
    String? name,
    String? email,
    String? phone,
    String? invitation,
    bool subscribeNewsletter = false,
    required String password,
    required String passwordConfirmation,
    Map<String, Object?> extra = const {},
  }) async => submitted.add('register $password');

  @override
  Future<void> doForgotPassword({required String email}) async =>
      submitted.add('forgot $email');

  @override
  Future<void> doResetPassword({
    required String token,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async => submitted.add('reset $password');

  @override
  Future<void> doTwoFactorChallenge({
    required String twoFactorToken,
    String? code,
    String? recoveryCode,
  }) async => submitted.add('challenge $code');
}

/// The same for the one-time code form.
class _RecordingOtp extends MagicStarterOtpController {
  final List<String> submitted = [];

  @override
  Future<void> sendOtp({String? phone, String? email}) async =>
      submitted.add('otp ${phone ?? email}');
}

/// A one-time code flow that already sent its code, recording the code typed.
class _CodeStepOtp extends MagicStarterOtpController {
  final List<String> submitted = [];

  @override
  OtpStep get step => OtpStep.codeInput;

  @override
  Future<void> verifyOtp({
    String? phone,
    String? email,
    required String code,
    String? name,
    Map<String, Object?> extra = const {},
  }) async => submitted.add('verify $code');
}

/// The package's shipped English catalogue, flattened to the dotted keys
/// `trans()` reads.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader([this.overrides = const {}]);

  /// Sentences replaced for the test font, which draws every character a full
  /// em wide.
  final Map<String, String> overrides;

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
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

    walk(
      '',
      jsonDecode(File('assets/stubs/install/en.stub').readAsStringSync())
          as Map<String, dynamic>,
    );

    return {...flat, ...overrides};
  }
}

/// What the auth forms share: they stay on screen while a request runs, Enter
/// in the last field submits them, and the links under them are tall enough
/// for a thumb.
void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Magic.singleton('log', () => LogManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Config.set('magic_starter.features.registration', true);
  });

  tearDown(() {
    Magic.delete<MagicStarterAuthController>();
    Magic.delete<MagicStarterOtpController>();
    MagicRouter.reset();
  });

  /// Mounts [view] on a router, because some of them read the route.
  Future<void> mount(WidgetTester tester, Widget view) async {
    MagicRoute.page('/form', () => view);
    MagicRouter.instance.setInitialLocation('/form');
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) => WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('a request in flight keeps the form on screen', () {
    final auth = MagicStarterAuthController.new;
    final otp = MagicStarterOtpController.new;

    for (final (String name, MagicStateMixin Function() make, Widget view)
        in <(String, MagicStateMixin Function(), Widget)>[
          ('forgot password', auth, const MagicStarterForgotPasswordView()),
          ('reset password', auth, const MagicStarterResetPasswordView()),
          ('two factor', auth, const MagicStarterTwoFactorChallengeView()),
          ('one-time code', otp, const MagicStarterOtpVerifyView()),
        ]) {
      testWidgets(name, (tester) async {
        final MagicStateMixin controller = make();
        if (controller is MagicStarterAuthController) Magic.put(controller);
        if (controller is MagicStarterOtpController) Magic.put(controller);
        await mount(tester, view);
        final State<StatefulWidget> field = tester.state(
          find.byType(EditableText).first,
        );

        controller.setLoading();
        await tester.pump();

        // The same field, so what was typed and the focus survive.
        expect(tester.state(find.byType(EditableText).first), same(field));
        expect(find.text('Loading...'), findsNothing);
        expect(
          tester.widgetList<MSButton>(find.byType(MSButton)).first.isLoading,
          isTrue,
        );
      });
    }
  });

  group('Enter in the last field submits', () {
    for (final (String name, Widget view, List<String> typed, String sent)
        in <(String, Widget, List<String>, String)>[
          (
            'login',
            const MagicStarterLoginView(),
            ['a@example.test', 'Password1'],
            'login Password1',
          ),
          (
            'register',
            const MagicStarterRegisterView(),
            ['Ada', 'a@example.test', 'Password1', 'Password1'],
            'register Password1',
          ),
          (
            'forgot password',
            const MagicStarterForgotPasswordView(),
            ['a@example.test'],
            'forgot a@example.test',
          ),
          (
            'reset password',
            const MagicStarterResetPasswordView(),
            ['a@example.test', 'Password1', 'Password1'],
            'reset Password1',
          ),
          (
            'two factor',
            const MagicStarterTwoFactorChallengeView(),
            ['123456'],
            'challenge 123456',
          ),
          (
            'one-time code',
            const MagicStarterOtpVerifyView(),
            ['+905550000000'],
            'otp +905550000000',
          ),
        ]) {
      testWidgets(name, (tester) async {
        final _RecordingAuth auth = _RecordingAuth();
        final _RecordingOtp otp = _RecordingOtp();
        Magic.put<MagicStarterAuthController>(auth);
        Magic.put<MagicStarterOtpController>(otp);
        await mount(tester, view);

        final Finder fields = find.byType(EditableText);
        expect(fields, findsNWidgets(typed.length));
        for (int i = 0; i < typed.length; i++) {
          await tester.enterText(fields.at(i), typed[i]);
        }
        // A remote selects the field to open the keyboard, and only the
        // keyboard's own action submits.
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pump();
        expect([...auth.submitted, ...otp.submitted], isEmpty);

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();

        expect([...auth.submitted, ...otp.submitted], [sent]);
      });
    }

    testWidgets('one-time code by email', (tester) async {
      Config.set('magic_starter.features.phone_otp', false);
      Config.set('magic_starter.features.email_otp', true);
      addTearDown(() => Config.set('magic_starter.features.email_otp', false));
      final _RecordingOtp otp = _RecordingOtp();
      Magic.put<MagicStarterOtpController>(otp);
      await mount(tester, const MagicStarterOtpVerifyView());

      expect(find.byKey(const ValueKey<String>('otp-email')), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'a@example.test');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(otp.submitted, ['otp a@example.test']);
    });

    testWidgets('the code step of the one-time code', (tester) async {
      final _CodeStepOtp otp = _CodeStepOtp();
      Magic.put<MagicStarterOtpController>(otp);
      await mount(tester, const MagicStarterOtpVerifyView());

      await tester.enterText(find.byType(EditableText), '123456');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(otp.submitted, ['verify 123456']);
    });
  });

  group('a page opened over a mounted one on the same controller', () {
    setUp(() {
      Auth.fake();
      Http.fake((request) => Http.response(<String, dynamic>{'message': 'ok'}));
    });

    tearDown(() {
      Http.unfake();
      Auth.unfake();
    });

    Widget page(Widget view) =>
        Scaffold(body: SingleChildScrollView(child: view));

    const Widget login = MagicStarterLoginView();
    const Widget otp = MagicStarterOtpVerifyView();
    final String hash = 'a' * 40;

    for (final (String name, Widget under, Widget over, String query)
        in <(String, Widget, Widget, String)>[
          ('a second sign-in', login, const MagicStarterLoginView(), ''),
          ('register', login, const MagicStarterRegisterView(), ''),
          (
            'forgot password',
            login,
            const MagicStarterForgotPasswordView(),
            '',
          ),
          (
            'reset password',
            login,
            const MagicStarterResetPasswordView(),
            '?token=t&email=a%40example.test',
          ),
          (
            'two factor',
            login,
            const MagicStarterTwoFactorChallengeView(),
            '?two_factor_token=t',
          ),
          (
            'the verification notice',
            login,
            const MagicStarterVerifyEmailNoticeView(),
            '',
          ),
          (
            'a mailed verification link',
            login,
            const MagicStarterVerifyEmailView(),
            '?id=7&hash=$hash&expires=99&signature=sig',
          ),
          (
            'a broken verification link',
            login,
            const MagicStarterVerifyEmailView(),
            '',
          ),
          (
            'a second one-time code',
            otp,
            const MagicStarterOtpVerifyView(),
            '',
          ),
        ]) {
      testWidgets(name, (tester) async {
        final MagicStarterAuthController auth = MagicStarterAuthController();
        final MagicStarterOtpController code = MagicStarterOtpController();
        Magic.put(auth);
        Magic.put(code);
        MagicRoute.page('/under', () => page(under));
        // With a transition the page beneath is still on stage while this one
        // is built, so it takes a notification at once.
        MagicRoute.page(
          '/over',
          () => page(over),
        ).transition(RouteTransition.fade);
        MagicRouter.instance.setInitialLocation('/under');
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: MagicRouter.instance.routerConfig,
            builder: (context, child) =>
                WindTheme(data: WindThemeData(), child: child!),
          ),
        );
        await tester.pumpAndSettle();

        // A failed attempt of the page beneath, which the reset has to clear.
        final MagicStateMixin controller = under == otp ? code : auth;
        (controller as ValidatesRequests).validationErrors = {'email': 'taken'};
        controller.setError('stale refusal');
        await tester.pump();
        expect(find.text('stale refusal'), findsOneWidget);

        MagicRouter.instance.routerConfig.push('/over$query');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        // The page beneath is offstage now, so what is found is the new one.
        expect(find.byType(over.runtimeType), findsOneWidget);
        expect(find.text('stale refusal'), findsNothing);
        expect((controller as ValidatesRequests).validationErrors, isEmpty);
      });
    }
  });

  group('a page uncovered again shows what the one above it reset', () {
    setUp(() {
      Auth.fake();
      Http.fake((request) => Http.response(<String, dynamic>{'message': 'ok'}));
    });

    tearDown(() {
      Http.unfake();
      Auth.unfake();
    });

    Widget page(Widget view) =>
        Scaffold(body: SingleChildScrollView(child: view));

    Future<void> mountUnder(
      WidgetTester tester,
      Widget under,
      Widget over,
    ) async {
      MagicRoute.page('/under', () => page(under));
      MagicRoute.page(
        '/over',
        () => page(over),
      ).transition(RouteTransition.fade);
      MagicRouter.instance.setInitialLocation('/under');
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
          builder: (context, child) =>
              WindTheme(data: WindThemeData(), child: child!),
        ),
      );
      await tester.pumpAndSettle();
    }

    // Fixed frames, not a settle: a button left busy spins forever.
    Future<void> openAndClose(WidgetTester tester) async {
      MagicRouter.instance.routerConfig.push('/over');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      MagicRouter.instance.routerConfig.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    for (final (String name, Widget under, Widget over)
        in <(String, Widget, Widget)>[
          (
            'one-time code',
            const MagicStarterOtpVerifyView(),
            const MagicStarterOtpVerifyView(),
          ),
          (
            'forgot password',
            const MagicStarterForgotPasswordView(),
            const MagicStarterLoginView(),
          ),
          (
            'the verification notice',
            const MagicStarterVerifyEmailNoticeView(),
            const MagicStarterLoginView(),
          ),
        ]) {
      testWidgets('$name drops its old banner', (tester) async {
        final MagicStarterAuthController auth = MagicStarterAuthController();
        final MagicStarterOtpController code = MagicStarterOtpController();
        Magic.put(auth);
        Magic.put(code);
        await mountUnder(tester, under, over);

        final MagicStateMixin controller = under is MagicStarterOtpVerifyView
            ? code
            : auth;
        controller.setError('stale refusal');
        await tester.pump();
        expect(find.text('stale refusal'), findsOneWidget);

        await openAndClose(tester);

        expect(tester.takeException(), isNull);
        expect(find.byType(under.runtimeType), findsOneWidget);
        expect(find.text('stale refusal'), findsNothing);
      });
    }

    testWidgets('the one-time code button is not left busy by a send whose '
        'answer is dropped', (tester) async {
      final Completer<MagicResponse> answer = Completer<MagicResponse>();
      Http.fake((request) => answer.future);
      Magic.put(MagicStarterOtpController());
      await mountUnder(
        tester,
        const MagicStarterOtpVerifyView(),
        const MagicStarterOtpVerifyView(),
      );
      await tester.enterText(find.byType(EditableText), '+905550000000');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(tester.widget<MSButton>(find.byType(MSButton)).isLoading, isTrue);

      await openAndClose(tester);
      answer.complete(Http.response(<String, dynamic>{'message': 'ok'}));
      await tester.pump();

      expect(tester.widget<MSButton>(find.byType(MSButton)).isLoading, isFalse);
    });
  });

  group('a link that changes the form waits for the request', () {
    // The one with the tap: a text with a `hover:` class has its own.
    Finder anchorOf(String key) => find
        .ancestor(
          of: find.text(trans(key)),
          matching: find.byWidgetPredicate(
            (Widget widget) => widget is WAnchor && widget.onTap != null,
          ),
        )
        .first;

    Future<void> expectClosedWhileLoading(
      WidgetTester tester,
      MagicStateMixin controller,
      List<String> links,
    ) async {
      for (final String link in links) {
        expect(tester.widget<WAnchor>(anchorOf(link)).isDisabled, isFalse);
      }

      controller.setLoading();
      await tester.pump();

      for (final String link in links) {
        expect(
          tester.widget<WAnchor>(anchorOf(link)).isDisabled,
          isTrue,
          reason: link,
        );
      }
    }

    testWidgets('the resend link of the code step; Back stays open, so a '
        'request that hangs can be left', (tester) async {
      final _CodeStepOtp otp = _CodeStepOtp();
      Magic.put<MagicStarterOtpController>(otp);
      await mount(tester, const MagicStarterOtpVerifyView());

      await expectClosedWhileLoading(tester, otp, [
        'magic_starter.otp.resend_link',
      ]);
      expect(
        tester
            .widget<WAnchor>(anchorOf('magic_starter.otp.back_button'))
            .isDisabled,
        isFalse,
      );
    });

    testWidgets('the recovery code toggle', (tester) async {
      final MagicStarterAuthController auth = MagicStarterAuthController();
      Magic.put(auth);
      await mount(tester, const MagicStarterTwoFactorChallengeView());

      await expectClosedWhileLoading(tester, auth, ['auth.use_recovery_code']);
    });
  });

  // The focus outline is drawn by the div around the text, so padding outside
  // it made a link 44 high to a finger and 20 high to a keyboard or a remote.
  group('a text link and its focus outline are at least 44 high', () {
    final auth = MagicStarterAuthController.new;
    final otp = MagicStarterOtpController.new;

    void succeed(MagicStateMixin controller) => controller.setSuccess(true);

    for (final (
          String name,
          MagicController Function() make,
          Widget view,
          String link,
          void Function(MagicStateMixin)? then,
        )
        in <
          (
            String,
            MagicController Function(),
            Widget,
            String,
            void Function(MagicStateMixin)?,
          )
        >[
          (
            'login, forgot password',
            auth,
            const MagicStarterLoginView(),
            'auth.forgot_password',
            null,
          ),
          (
            'forgot password, back',
            auth,
            const MagicStarterForgotPasswordView(),
            'auth.back_to_login',
            null,
          ),
          (
            'reset password done, back',
            auth,
            const MagicStarterResetPasswordView(),
            'auth.back_to_login',
            succeed,
          ),
          (
            'two factor, recovery code',
            auth,
            const MagicStarterTwoFactorChallengeView(),
            'auth.use_recovery_code',
            null,
          ),
          (
            'the verification notice, sign out',
            auth,
            const MagicStarterVerifyEmailNoticeView(),
            'auth.logout',
            null,
          ),
          (
            'one-time code, back',
            otp,
            const MagicStarterOtpVerifyView(),
            'auth.back_to_login',
            null,
          ),
          (
            'one-time code, the other channel',
            otp,
            const MagicStarterOtpVerifyView(),
            'magic_starter.otp.use_email',
            null,
          ),
          (
            'one-time code step, send again',
            _CodeStepOtp.new,
            const MagicStarterOtpVerifyView(),
            'magic_starter.otp.resend_link',
            null,
          ),
          (
            'one-time code step, back',
            _CodeStepOtp.new,
            const MagicStarterOtpVerifyView(),
            'magic_starter.otp.back_button',
            null,
          ),
        ]) {
      testWidgets(name, (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        Config.set('magic_starter.features.phone_otp', true);
        Config.set('magic_starter.features.email_otp', true);
        addTearDown(() {
          Config.set('magic_starter.features.phone_otp', false);
          Config.set('magic_starter.features.email_otp', false);
        });
        // The real sentences: a raw key is wider than a phone. Two of sign in
        // are too long for it in the test font, one overflowing its row and
        // one wrapping, which would hide a short outline.
        Translator.instance.setLoader(
          const _ShippedCatalogueLoader({
            'auth.dont_have_account': 'New?',
            'auth.forgot_password': 'Forgot?',
          }),
        );
        await Translator.instance.setLocale(const Locale('en'));
        addTearDown(Translator.reset);
        Auth.fake();
        addTearDown(Auth.unfake);
        final MagicController controller = make();
        if (controller is MagicStarterAuthController) Magic.put(controller);
        if (controller is MagicStarterOtpController) Magic.put(controller);
        await mount(tester, view);
        if (then != null) {
          then(controller as MagicStateMixin);
          await tester.pumpAndSettle();
        }

        final Finder text = find.text(trans(link));
        final Finder tappable = find.ancestor(
          of: text,
          matching: find.byWidgetPredicate(
            (Widget widget) => widget is WAnchor && widget.onTap != null,
          ),
        );
        final Finder outline = find.ancestor(
          of: text,
          matching: find.byType(WDiv),
        );

        expect(tester.takeException(), isNull);
        expect(tester.getSize(tappable.first).height, greaterThanOrEqualTo(44));
        expect(tester.getSize(outline.first).height, greaterThanOrEqualTo(44));
      });
    }
  });

  group('a link under a form is at least 44 high', () {
    for (final (String name, Widget view, List<String> links)
        in <(String, Widget, List<String>)>[
          (
            'login',
            const MagicStarterLoginView(),
            ['auth.remember_me', 'auth.forgot_password', 'auth.sign_up'],
          ),
          ('register', const MagicStarterRegisterView(), ['auth.sign_in']),
          (
            'forgot password',
            const MagicStarterForgotPasswordView(),
            ['auth.back_to_login'],
          ),
          (
            'one-time code',
            const MagicStarterOtpVerifyView(),
            ['auth.back_to_login'],
          ),
        ]) {
      testWidgets(name, (tester) async {
        Magic.put(MagicStarterAuthController());
        Magic.put(MagicStarterOtpController());
        await mount(tester, view);

        for (final String link in links) {
          final Finder anchor = find.ancestor(
            of: find.text(trans(link)),
            matching: find.byWidgetPredicate(
              (Widget widget) => widget is WAnchor && widget.onTap != null,
            ),
          );

          expect(
            tester.getSize(anchor.first).height,
            greaterThanOrEqualTo(44),
            reason: link,
          );
        }
      });
    }
  });
}
