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
    required String name,
    String? email,
    String? phone,
    String? invitation,
    bool subscribeNewsletter = false,
    required String password,
    required String passwordConfirmation,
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
  Future<void> sendOtp({required String phone}) async =>
      submitted.add('otp $phone');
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
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();

        expect([...auth.submitted, ...otp.submitted], [sent]);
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
        ]) {
      testWidgets(name, (tester) async {
        Magic.put(MagicStarterAuthController());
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
