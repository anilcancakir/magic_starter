import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// The auth screens' theme hooks, measured on the render tree: what a host
/// sets on [MagicStarterAuthTheme] reaches the register, forgot password and
/// reset password screens, and the stock theme draws them as before.
void main() {
  late MagicStarterAuthController controller;

  void setUpApp() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Magic.singleton('log', () => LogManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    controller = MagicStarterAuthController();
    Magic.put(controller);
  }

  Future<void> setSurface(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> mount(
    WidgetTester tester,
    Widget view, {
    bool television = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WindTheme(
          data: WindThemeData(television: television),
          child: Scaffold(body: SingleChildScrollView(child: view)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The reset screen reads its link off the router, so it is mounted on one.
  Future<void> mountReset(
    WidgetTester tester, {
    bool television = false,
  }) async {
    MagicRoute.page(
      '/auth/reset-password',
      () => const MagicStarterResetPasswordView(),
    );
    MagicRouter.instance.setInitialLocation('/auth/reset-password?token=t');

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) => WindTheme(
          data: WindThemeData(television: television),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder submitOf(String label) => find.widgetWithText(MSButton, trans(label));

  Finder inputOf(String label) =>
      find.widgetWithText(WFormInput, trans(label)).first;

  /// The box above the [label] submit that was handed [className].
  Finder submitBox(String label, String className) => find.ancestor(
    of: submitOf(label),
    matching: find.byWidgetPredicate(
      (Widget widget) => widget is WDiv && widget.className == className,
    ),
  );

  /// A TV design whose sign-in submit fills the form, while the other three
  /// centre nothing and take their own width.
  const loginApart = MagicStarterAuthTheme(
    submitButtonClassName: 'tv:min-w-[360px] bg-primary text-white',
    submitContainerClassName: 'flex flex-col items-stretch tv:items-start',
    loginSubmitButtonClassName: 'bg-primary text-white tv:text-xl',
    // Unlike every other box on the sign-in card, so a finder matches it alone.
    loginSubmitContainerClassName: 'flex flex-col tv:items-stretch',
  );

  /// The circle around [icon]: the nearest box above it.
  Finder markAround(IconData icon) =>
      find.ancestor(of: find.byIcon(icon), matching: find.byType(WDiv)).first;

  /// The circle around the success check.
  Finder successMark() => markAround(Icons.check_circle_outline);

  /// The forgot password sent page appears once a link really went out, so
  /// the request is sent against a fake server that accepts it.
  Future<void> sendResetLink(WidgetTester tester) async {
    Http.fake((MagicRequest _) => Http.response({'message': 'Sent.'}));
    addTearDown(Http.unfake);
    await tester.enterText(find.byType(EditableText), 'alice@example.com');
    await tester.tap(submitOf('auth.send_reset_link'));
    await tester.pump();
    await tester.pump();
  }

  group('success mark', () {
    setUp(setUpApp);

    const customTheme = MagicStarterAuthTheme(
      successMarkClassName:
          'w-[72px] h-[72px] rounded-full bg-primary/10 '
          'flex items-center justify-center',
      successMarkIconClassName: 'text-[40px] text-green-500',
      successMessageClassName: 'text-base text-fg-muted text-center',
    );

    testWidgets('forgot password draws the stock 64 px mark by default', (
      tester,
    ) async {
      await mount(tester, const MagicStarterForgotPasswordView());
      await sendResetLink(tester);

      expect(tester.getSize(successMark()), const Size(64, 64));
      expect(
        tester.getSize(find.byIcon(Icons.check_circle_outline)),
        const Size(32, 32),
      );
    });

    testWidgets(
      'forgot password keeps its own mark when the reset one is set',
      (tester) async {
        MagicStarter.useAuthTheme(customTheme);

        await mount(tester, const MagicStarterForgotPasswordView());
        await sendResetLink(tester);

        expect(tester.getSize(successMark()), const Size(64, 64));
        expect(
          tester.getSize(find.byIcon(Icons.check_circle_outline)),
          const Size(32, 32),
        );
      },
    );

    testWidgets('forgot password draws the host sent mark and icon', (
      tester,
    ) async {
      MagicStarter.useAuthTheme(
        const MagicStarterAuthTheme(
          sentMarkClassName:
              'w-32 h-32 rounded-full bg-primary/10 '
              'flex items-center justify-center',
          sentMarkIconClassName: 'text-[52px] text-primary',
          sentMarkIcon: Icons.mail_outline,
        ),
      );

      await mount(tester, const MagicStarterForgotPasswordView());
      await sendResetLink(tester);

      expect(
        tester.getSize(markAround(Icons.mail_outline)),
        const Size(128, 128),
      );
      expect(
        tester.getSize(find.byIcon(Icons.mail_outline)),
        const Size(52, 52),
      );
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    });

    testWidgets('reset password draws the host mark and message', (
      tester,
    ) async {
      MagicStarter.useAuthTheme(customTheme);

      await mountReset(tester);
      controller.setSuccess(true);
      await tester.pumpAndSettle();

      expect(tester.getSize(successMark()), const Size(72, 72));
      final _PaintedText message = _PaintedText(
        tester,
        trans('auth.password_reset_success'),
      );
      expect(message.fontSize, 16);
    });
  });

  group('legal line', () {
    setUp(() {
      setUpApp();
      Config.set('magic_starter.legal.terms_url', 'https://example.test/t');
      Config.set('magic_starter.legal.privacy_url', 'https://example.test/p');
    });

    testWidgets('centres the stock line in extra-small type', (tester) async {
      await setSurface(tester, const Size(1280, 1400));
      await mount(tester, const MagicStarterRegisterView());

      final Rect lead = tester.getRect(find.text(trans('auth.agree_to_legal')));
      final Rect field = tester.getRect(inputOf('attributes.name'));
      expect(lead.left, greaterThan(field.left));
      expect(_PaintedText(tester, trans('auth.terms_of_service')).fontSize, 12);
    });

    testWidgets('a TV host starts the line at the form edge in its type', (
      tester,
    ) async {
      await setSurface(tester, const Size(1280, 1400));
      MagicStarter.useAuthTheme(
        const MagicStarterAuthTheme(
          legalClassName: 'wrap justify-center tv:justify-start gap-1',
          legalTextClassName: 'text-[13px] text-fg-muted',
          legalLinkClassName: 'text-[13px] font-semibold text-fg underline',
        ),
      );

      await mount(tester, const MagicStarterRegisterView(), television: true);

      final Rect lead = tester.getRect(find.text(trans('auth.agree_to_legal')));
      final Rect field = tester.getRect(inputOf('attributes.name'));
      expect(lead.left, field.left);
      expect(_PaintedText(tester, trans('auth.agree_to_legal')).fontSize, 13);
      final _PaintedText link = _PaintedText(
        tester,
        trans('auth.privacy_policy'),
      );
      expect(link.fontSize, 13);
      expect(link.decoration, TextDecoration.underline);
    });
  });

  group('link row', () {
    setUp(setUpApp);

    testWidgets('keeps the stock row on one centred line', (tester) async {
      await setSurface(tester, const Size(1280, 1400));
      await mount(tester, const MagicStarterRegisterView());

      final Rect lead = tester.getRect(
        find.text(trans('auth.already_have_account')),
      );
      final Rect link = tester.getRect(find.text(trans('auth.sign_in')));
      expect(link.top, lead.top);
      expect(
        lead.left,
        greaterThan(tester.getRect(inputOf('attributes.name')).left),
      );
    });

    testWidgets('a host row wraps on a narrow screen instead of overflowing', (
      tester,
    ) async {
      await setSurface(tester, const Size(400, 1600));
      MagicStarter.useAuthTheme(
        const MagicStarterAuthTheme(
          linkRowClassName: 'flex flex-col items-center',
          linkRowContentClassName: 'wrap justify-center gap-x-1',
        ),
      );

      await mount(tester, const MagicStarterRegisterView());

      expect(tester.takeException(), isNull);
      final Rect lead = tester.getRect(
        find.text(trans('auth.already_have_account')),
      );
      final Rect link = tester.getRect(find.text(trans('auth.sign_in')));
      expect(link.top, greaterThanOrEqualTo(lead.bottom));
    });

    testWidgets('a TV host starts the back link at the form edge', (
      tester,
    ) async {
      await setSurface(tester, const Size(1280, 900));
      MagicStarter.useAuthTheme(
        const MagicStarterAuthTheme(
          linkRowClassName: 'flex flex-col items-center tv:items-start',
        ),
      );

      await mount(
        tester,
        const MagicStarterForgotPasswordView(),
        television: true,
      );

      final Rect back = tester.getRect(find.text(trans('auth.back_to_login')));
      final Rect field = tester.getRect(inputOf('attributes.email'));
      expect(back.left, field.left);
    });
  });

  group('submit button', () {
    setUp(setUpApp);

    const tvSubmit = MagicStarterAuthTheme(
      submitButtonClassName: 'tv:min-w-[360px] bg-primary text-white',
      submitContainerClassName: 'flex flex-col items-stretch tv:items-start',
    );

    final screens =
        <(String, String, String, Future<void> Function(WidgetTester, bool))>[
          (
            'register',
            'auth.register_title',
            'attributes.name',
            (tester, tv) =>
                mount(tester, const MagicStarterRegisterView(), television: tv),
          ),
          (
            'forgot password',
            'auth.send_reset_link',
            'attributes.email',
            (tester, tv) => mount(
              tester,
              const MagicStarterForgotPasswordView(),
              television: tv,
            ),
          ),
          (
            'reset password',
            'auth.reset_password_button',
            'attributes.email',
            (tester, tv) => mountReset(tester, television: tv),
          ),
        ];

    for (final (name, label, field, mountScreen) in screens) {
      testWidgets('$name falls back to the form theme primary button', (
        tester,
      ) async {
        await setSurface(tester, const Size(1280, 1400));
        await mountScreen(tester, false);

        expect(
          tester.widget<MSButton>(submitOf(label)).className,
          MagicStarter.formTheme.primaryButtonClassName,
        );
        expect(
          tester.getSize(submitOf(label)).width,
          tester.getSize(inputOf(field)).width,
        );
      });

      testWidgets('$name draws the host submit at its own width on a TV', (
        tester,
      ) async {
        await setSurface(tester, const Size(1280, 1400));
        MagicStarter.useAuthTheme(tvSubmit);

        await mountScreen(tester, true);

        expect(
          tester.widget<MSButton>(submitOf(label)).className,
          tvSubmit.submitButtonClassName,
        );
        final Rect button = tester.getRect(submitOf(label));
        final Rect input = tester.getRect(inputOf(field));
        expect(button.width, greaterThanOrEqualTo(360));
        expect(button.width, lessThan(input.width));
        expect(button.left, input.left);
      });

      testWidgets('$name keeps the shared submit when the login one is set', (
        tester,
      ) async {
        await setSurface(tester, const Size(1280, 1400));
        MagicStarter.useAuthTheme(loginApart);

        await mountScreen(tester, true);

        expect(
          tester.widget<MSButton>(submitOf(label)).className,
          loginApart.submitButtonClassName,
        );
        expect(
          submitBox(label, loginApart.submitContainerClassName),
          findsOneWidget,
        );
      });

      // A phone and a tablet sit below lg, where the button has a hit area
      // around it; the painted button is measured, not the area. 600 px, not
      // 390: the stock link row's raw keys overflow narrower in the test font.
      for (final Size surface in const [
        Size(600, 1600),
        Size(820, 1600),
        Size(1280, 1400),
      ]) {
        testWidgets('$name keeps the host submit full width off a TV at '
            '${surface.width.toInt()} px', (tester) async {
          await setSurface(tester, surface);
          MagicStarter.useAuthTheme(tvSubmit);

          await mountScreen(tester, false);

          final Rect painted = tester.getRect(
            find.descendant(
              of: submitOf(label),
              matching: find.byType(WButton),
            ),
          );
          expect(painted.width, tester.getSize(inputOf(field)).width);
          expect(
            tester
                .getCenter(
                  find.descendant(
                    of: submitOf(label),
                    matching: find.text(trans(label)),
                  ),
                )
                .dx,
            closeTo(painted.center.dx, 1),
          );
        });
      }
    }
  });

  group('login submit button', () {
    setUp(setUpApp);

    const tvSubmit = MagicStarterAuthTheme(
      submitButtonClassName: 'tv:min-w-[360px] bg-primary text-white',
      submitContainerClassName: 'flex flex-col items-stretch tv:items-start',
    );

    testWidgets('falls back to the form theme primary button', (tester) async {
      MagicStarter.useFormTheme(
        const MagicStarterFormTheme(primaryButtonClassName: 'host-primary'),
      );

      await mount(tester, const MagicStarterLoginView());

      expect(
        tester.widget<MSButton>(submitOf('auth.login_title')).className,
        'host-primary',
      );
    });

    testWidgets('draws the host submit className', (tester) async {
      MagicStarter.useFormTheme(
        const MagicStarterFormTheme(primaryButtonClassName: 'host-primary'),
      );
      MagicStarter.useAuthTheme(
        const MagicStarterAuthTheme(submitButtonClassName: 'tv:text-xl'),
      );

      await mount(tester, const MagicStarterLoginView(), television: true);

      expect(
        tester.widget<MSButton>(submitOf('auth.login_title')).className,
        'tv:text-xl',
      );
    });

    testWidgets('takes its own classes over the shared ones', (tester) async {
      await setSurface(tester, const Size(1280, 1400));
      MagicStarter.useAuthTheme(loginApart);

      await mount(tester, const MagicStarterLoginView(), television: true);

      expect(
        tester.widget<MSButton>(submitOf('auth.login_title')).className,
        loginApart.loginSubmitButtonClassName,
      );
      expect(
        submitBox(
          'auth.login_title',
          loginApart.loginSubmitContainerClassName!,
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(submitOf('auth.login_title')).width,
        tester.getSize(inputOf('attributes.email')).width,
      );
    });

    testWidgets('keeps the shared classes when its own are unset', (
      tester,
    ) async {
      MagicStarter.useAuthTheme(tvSubmit);

      await mount(tester, const MagicStarterLoginView(), television: true);

      expect(tvSubmit.loginSubmitButtonClassName, isNull);
      expect(tvSubmit.loginSubmitContainerClassName, isNull);
      expect(
        tester.widget<MSButton>(submitOf('auth.login_title')).className,
        tvSubmit.submitButtonClassName,
      );
      expect(
        submitBox('auth.login_title', tvSubmit.submitContainerClassName),
        findsOneWidget,
      );
    });

    testWidgets('falls back one field at a time', (tester) async {
      MagicStarter.useAuthTheme(
        tvSubmit.copyWith(loginSubmitButtonClassName: 'tv:text-xl'),
      );

      await mount(tester, const MagicStarterLoginView(), television: true);

      expect(
        tester.widget<MSButton>(submitOf('auth.login_title')).className,
        'tv:text-xl',
      );
      expect(
        submitBox('auth.login_title', tvSubmit.submitContainerClassName),
        findsOneWidget,
      );
    });

    testWidgets('takes its own box and keeps the shared button', (
      tester,
    ) async {
      MagicStarter.useAuthTheme(
        tvSubmit.copyWith(
          loginSubmitContainerClassName:
              loginApart.loginSubmitContainerClassName,
        ),
      );

      await mount(tester, const MagicStarterLoginView(), television: true);

      expect(
        tester.widget<MSButton>(submitOf('auth.login_title')).className,
        tvSubmit.submitButtonClassName,
      );
      expect(
        submitBox(
          'auth.login_title',
          loginApart.loginSubmitContainerClassName!,
        ),
        findsOneWidget,
      );
    });

    testWidgets('fills the form width by default', (tester) async {
      await setSurface(tester, const Size(1280, 1400));

      await mount(tester, const MagicStarterLoginView());

      expect(
        tester.getSize(submitOf('auth.login_title')).width,
        tester.getSize(inputOf('attributes.email')).width,
      );
    });

    testWidgets('keeps the host submit full width off a TV', (tester) async {
      await setSurface(tester, const Size(600, 1600));
      MagicStarter.useAuthTheme(tvSubmit);

      await mount(tester, const MagicStarterLoginView());

      final Rect painted = tester.getRect(
        find.descendant(
          of: submitOf('auth.login_title'),
          matching: find.byType(WButton),
        ),
      );
      expect(painted.width, tester.getSize(inputOf('attributes.email')).width);
    });

    testWidgets('draws the host submit at its own width on a TV', (
      tester,
    ) async {
      await setSurface(tester, const Size(1280, 1400));
      MagicStarter.useAuthTheme(tvSubmit);

      await mount(tester, const MagicStarterLoginView(), television: true);

      final Rect button = tester.getRect(submitOf('auth.login_title'));
      final Rect input = tester.getRect(inputOf('attributes.email'));
      expect(button.width, greaterThanOrEqualTo(360));
      expect(button.width, lessThan(input.width));
      expect(button.left, input.left);
    });
  });

  group('register fields', () {
    setUp(setUpApp);

    testWidgets('stack in one column by default', (tester) async {
      await setSurface(tester, const Size(1280, 1400));
      await mount(tester, const MagicStarterRegisterView(), television: true);

      final Rect name = tester.getRect(inputOf('attributes.name'));
      final Rect email = tester.getRect(inputOf('attributes.email'));
      expect(email.left, name.left);
      expect(email.top - name.bottom, 16);
    });

    testWidgets('a TV host lays them out in two columns', (tester) async {
      await setSurface(tester, const Size(1280, 1400));
      MagicStarter.useAuthTheme(
        const MagicStarterAuthTheme(
          registerFieldsClassName:
              'flex flex-col items-stretch gap-4 '
              'tv:grid tv:grid-cols-2 tv:items-start tv:gap-x-8 tv:gap-y-4',
        ),
      );

      await mount(tester, const MagicStarterRegisterView(), television: true);

      final Rect name = tester.getRect(inputOf('attributes.name'));
      final Rect email = tester.getRect(inputOf('attributes.email'));
      final Rect password = tester.getRect(inputOf('attributes.password'));
      expect(email.top, name.top);
      expect(email.left, greaterThan(name.right));
      expect(password.left, name.left);
      expect(password.top, greaterThan(name.bottom));
    });

    testWidgets('a TV host gives email and phone a cell each', (tester) async {
      Config.set('magic_starter.auth.email', true);
      Config.set('magic_starter.auth.phone', true);
      await setSurface(tester, const Size(1280, 1400));
      MagicStarter.useAuthTheme(
        const MagicStarterAuthTheme(
          registerFieldsClassName:
              'flex flex-col items-stretch gap-4 '
              'tv:grid tv:grid-cols-2 tv:items-start tv:gap-x-8',
        ),
      );

      await mount(tester, const MagicStarterRegisterView(), television: true);

      final Rect name = tester.getRect(inputOf('attributes.name'));
      final Rect email = tester.getRect(inputOf('attributes.email'));
      final Rect phone = tester.getRect(inputOf('attributes.phone'));
      final Rect password = tester.getRect(inputOf('attributes.password'));
      expect(email.top, name.top);
      expect(email.left, greaterThan(name.right));
      expect(phone.left, name.left);
      expect(phone.top, greaterThan(name.bottom));
      expect(password.top, phone.top);
      expect(password.left, email.left);
    });
  });

  group('theme toggle', () {
    setUp(setUpApp);

    const hiddenOnTv = MagicStarterAuthTheme(
      themeToggleRowClassName:
          'w-full flex flex-row justify-end mb-2 tv:hidden',
    );

    testWidgets('shows by default', (tester) async {
      final handle = tester.ensureSemantics();
      await mount(tester, const MagicStarterRegisterView(), television: true);

      expect(find.bySemanticsLabel('Toggle theme'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a host hides it on a TV', (tester) async {
      final handle = tester.ensureSemantics();
      MagicStarter.useAuthTheme(hiddenOnTv);

      await mount(tester, const MagicStarterLoginView(), television: true);

      expect(find.bySemanticsLabel('Toggle theme'), findsNothing);
      handle.dispose();
    });

    testWidgets('the same host keeps it off a TV', (tester) async {
      final handle = tester.ensureSemantics();
      MagicStarter.useAuthTheme(hiddenOnTv);

      await mount(tester, const MagicStarterLoginView());

      expect(find.bySemanticsLabel('Toggle theme'), findsOneWidget);
      handle.dispose();
    });
  });

  group('forgot password sent actions', () {
    setUp(setUpApp);

    // A television shape: stacked and full width on a phone, a centred row of
    // buttons at their own width on a television. Neither button string names
    // a width: the box around the buttons sets it.
    const customActions = MagicStarterAuthTheme(
      sentActionsClassName:
          'flex flex-col items-stretch gap-3 '
          'tv:flex-row tv:justify-center tv:items-center tv:gap-4',
      sentPrimaryButtonClassName: 'bg-primary text-on-primary tv:px-8',
      resendButtonClassName: 'tv:px-8',
    );

    Finder painted(int index) => find.descendant(
      of: find.byType(MSButton).at(index),
      matching: find.byType(WButton),
    );

    /// The box around the whole result: the width a stretched button fills.
    Rect column(WidgetTester tester) => tester.getRect(
      find.byWidgetPredicate(
        (Widget widget) =>
            widget is WDiv &&
            widget.className == 'w-full flex flex-col items-stretch',
      ),
    );

    Future<void> mountSent(
      WidgetTester tester,
      Size surface, {
      bool television = false,
    }) async {
      await setSurface(tester, surface);
      await mount(
        tester,
        const MagicStarterForgotPasswordView(),
        television: television,
      );
      await sendResetLink(tester);
    }

    for (final Size surface in const [Size(600, 1600), Size(1280, 1400)]) {
      testWidgets(
        'stack the stock buttons full width, 12 px apart, 24 px below '
        'the text at ${surface.width.toInt()} px',
        (tester) async {
          await mountSent(tester, surface);

          final Rect primary = tester.getRect(painted(0));
          final Rect resend = tester.getRect(painted(1));
          final Rect hint = tester.getRect(
            find.text(trans('auth.reset_link_junk_hint')),
          );
          expect(primary.width, column(tester).width);
          expect(resend.left, primary.left);
          expect(resend.width, primary.width);
          expect(resend.top - primary.bottom, 12);
          expect(primary.top - hint.bottom, 24);
        },
      );
    }

    testWidgets('a TV host lays the buttons in one centred row at their own '
        'width', (tester) async {
      MagicStarter.useAuthTheme(customActions);

      await mountSent(tester, const Size(1280, 1400), television: true);

      final Rect primary = tester.getRect(painted(0));
      final Rect resend = tester.getRect(painted(1));
      expect(resend.top, primary.top);
      expect(resend.left - primary.right, 16);
      expect(primary.width, lessThan(column(tester).width / 2));
      expect(resend.width, lessThan(column(tester).width / 2));
      expect(
        (primary.left + resend.right) / 2,
        closeTo(
          tester.getCenter(find.text(trans('auth.reset_link_sent_title'))).dx,
          1,
        ),
      );
    });

    testWidgets('a TV host keeps the row below lg, inside the hit areas', (
      tester,
    ) async {
      MagicStarter.useAuthTheme(customActions);

      // 1000 px is the widest surface under lg (1024): the buttons sit in
      // their hit areas, and the raw keys of the test font still fit the row.
      await mountSent(tester, const Size(1000, 1400), television: true);

      final Rect primary = tester.getRect(painted(0));
      final Rect resend = tester.getRect(painted(1));
      expect(tester.takeException(), isNull);
      expect(resend.top, primary.top);
      expect(resend.left - primary.right, 16);
      expect(primary.width, lessThan(column(tester).width / 2));
    });

    testWidgets('the same host stacks the buttons full width off a TV', (
      tester,
    ) async {
      MagicStarter.useAuthTheme(customActions);

      await mountSent(tester, const Size(1280, 1400));

      final Rect primary = tester.getRect(painted(0));
      final Rect resend = tester.getRect(painted(1));
      expect(primary.width, column(tester).width);
      expect(resend.width, primary.width);
      expect(resend.top - primary.bottom, 12);
    });
  });
}

/// The text style a [RichText] painted for [text], read off its render
/// object rather than the className that asked for it.
class _PaintedText {
  _PaintedText(WidgetTester tester, String text)
    : _style = tester
          .widget<RichText>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style;

  final TextStyle? _style;

  double? get fontSize => _style?.fontSize;

  TextDecoration? get decoration => _style?.decoration;
}
