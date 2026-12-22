import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// What the auth forms share: they stay on screen while a request runs, and
/// the links under them are tall enough for a thumb.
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
