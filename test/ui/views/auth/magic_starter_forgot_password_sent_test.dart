import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The package's shipped English catalogue, flattened to the dotted keys
/// `trans()` reads, so a key the screen uses that the stub lacks renders raw
/// and fails here.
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

const String _email = 'alice@example.com';
const String _masked = 'a***@example.com';

void main() {
  late FakeNetworkDriver server;

  /// Answers the n-th reset request with the n-th status, the last one for
  /// every request after it.
  void arrange([List<int> statuses = const [200]]) {
    int sent = 0;
    server = Http.fake((MagicRequest request) {
      final int status =
          statuses[sent < statuses.length ? sent : statuses.length - 1];
      sent++;

      return status == 200
          ? Http.response({'data': null, 'message': 'Sent.'})
          : Http.response({'message': 'Too Many Attempts.'}, status);
    });
  }

  List<Object?> resetRequests() => server.recorded
      .where((entry) => entry.$1.url == '/auth/forgot-password')
      .map((entry) => entry.$1.data)
      .toList();

  Future<void> mount(WidgetTester tester) async {
    MagicStarterAuthController.instance;
    await tester.pumpWidget(
      MaterialApp(
        home: WindTheme(
          data: WindThemeData(),
          child: Scaffold(
            body: SingleChildScrollView(
              child: MagicStarter.view.make('auth.forgot_password'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> answer(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  Future<void> sendLink(WidgetTester tester) async {
    await tester.enterText(find.byType(EditableText), _email);
    await tester.tap(find.text(trans('auth.send_reset_link')));
    await answer(tester);
  }

  Finder wText(String data) => find.byWidgetPredicate(
    (Widget widget) => widget is WText && widget.data == data,
  );

  /// The circle around [icon]: the nearest box above it.
  Finder markOf(IconData icon) =>
      find.ancestor(of: find.byIcon(icon), matching: find.byType(WDiv)).first;

  /// The nearest box above [inner].
  Finder boxAbove(Finder inner) =>
      find.ancestor(of: inner, matching: find.byType(WDiv)).first;

  String resendIn(String time) =>
      trans('auth.resend_reset_link_in', {'time': time});

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    setUpMagicStarterForTests();
    Log.fake();
    Auth.fake();
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    Http.unfake();
    Auth.unfake();
    Log.unfake();
    Translator.reset();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  group('MagicStarterForgotPasswordView sent page', () {
    testWidgets('replaces the form with the result page', (tester) async {
      arrange();
      await mount(tester);

      await sendLink(tester);

      expect(find.byType(EditableText), findsNothing);
      expect(find.text(trans('auth.reset_link_sent_title')), findsOneWidget);
      expect(find.text(trans('auth.reset_link_sent_to')), findsOneWidget);
      expect(find.text(_masked), findsOneWidget);
      expect(find.textContaining(_email), findsNothing);
      expect(
        find.text(trans('auth.reset_link_expires', {'minutes': '60'})),
        findsOneWidget,
      );
      expect(find.text(trans('auth.reset_link_junk_hint')), findsOneWidget);
      expect(find.text(trans('auth.back_to_login')), findsOneWidget);
      expect(find.text(resendIn('1:00')), findsOneWidget);
    });

    testWidgets('focuses the Back to Sign In button, so a remote has a stop', (
      tester,
    ) async {
      arrange();
      await mount(tester);

      await sendLink(tester);
      await tester.pump();

      final Finder back = find.ancestor(
        of: find.text(trans('auth.back_to_login')),
        matching: find.byType(MSButton),
      );
      final BuildContext? focused = FocusManager.instance.primaryFocus?.context;

      expect(focused, isNotNull);
      expect(
        find.descendant(
          of: back,
          matching: find.byElementPredicate((Element e) => e == focused),
        ),
        findsOneWidget,
      );
    });

    testWidgets('reads the link lifetime from the config', (tester) async {
      Config.set('magic_starter.password_reset.link_expires_minutes', 30);
      arrange();
      await mount(tester);

      await sendLink(tester);

      expect(find.textContaining('30 minutes'), findsOneWidget);
    });

    testWidgets('counts the resend down and holds it back meanwhile', (
      tester,
    ) async {
      arrange();
      await mount(tester);
      await sendLink(tester);

      await tester.pump(const Duration(seconds: 15));
      expect(find.text(resendIn('0:45')), findsOneWidget);

      // A disabled button absorbs no pointer, so the tap lands on nothing.
      await tester.tap(find.text(resendIn('0:45')), warnIfMissed: false);
      await answer(tester);
      expect(resetRequests(), hasLength(1));
    });

    testWidgets('resends to the same address and restarts the countdown', (
      tester,
    ) async {
      Config.set('magic_starter.password_reset.resend_seconds', 30);
      arrange();
      await mount(tester);
      await sendLink(tester);

      await tester.pump(const Duration(seconds: 30));
      await tester.tap(find.text(trans('auth.resend_reset_link')));
      await answer(tester);

      expect(resetRequests(), [
        {'email': _email},
        {'email': _email},
      ]);
      expect(find.text(_masked), findsOneWidget);
      expect(find.text(resendIn('0:30')), findsOneWidget);
    });

    testWidgets('a refused resend shows the error on the result page', (
      tester,
    ) async {
      arrange([200, 429]);
      await mount(tester);
      await sendLink(tester);

      await tester.pump(const Duration(seconds: 60));
      await tester.tap(find.text(trans('auth.resend_reset_link')));
      await answer(tester);

      expect(
        find.text('Too many attempts. Please wait a moment and try again.'),
        findsOneWidget,
      );
      expect(find.text(trans('auth.reset_link_sent_title')), findsOneWidget);
      expect(find.text(_masked), findsOneWidget);
      expect(find.text(trans('auth.resend_reset_link')), findsOneWidget);
    });

    testWidgets('keeps the footer slot', (tester) async {
      MagicStarter.view.slot(
        'auth.forgot_password',
        'footer',
        (context) => const Text('Custom Footer'),
      );
      arrange();
      await mount(tester);

      await sendLink(tester);

      expect(find.text('Custom Footer'), findsOneWidget);
    });

    testWidgets('paints the parts with the auth theme', (tester) async {
      MagicStarter.useAuthTheme(
        MagicStarter.authTheme.copyWith(
          sentEmailClassName: 'text-lg font-bold',
          sentNoteClassName: 'text-base',
          sentHintClassName: 'text-xs italic',
        ),
      );
      arrange();
      await mount(tester);

      await sendLink(tester);

      expect(
        tester.widget<WText>(wText(_masked)).className,
        'text-lg font-bold',
      );
      expect(
        tester.widget<WText>(wText(trans('auth.reset_link_sent_to'))).className,
        'text-base',
      );
      expect(
        tester
            .widget<WText>(wText(trans('auth.reset_link_junk_hint')))
            .className,
        'text-xs italic',
      );
      expect(
        tester
            .widget<WText>(wText(trans('auth.reset_link_sent_title')))
            .className,
        MagicStarter.authTheme.titleClassName,
      );
    });

    testWidgets(
      'draws the mark, body, actions and buttons as before by default',
      (tester) async {
        arrange();
        await mount(tester);

        await sendLink(tester);

        expect(
          tester.widget<WDiv>(markOf(Icons.check_circle_outline)).className,
          'w-16 h-16 rounded-full bg-green-50 dark:bg-green-900/20 '
          'flex items-center justify-center',
        );
        expect(
          tester
              .widget<WIcon>(
                find.byWidgetPredicate(
                  (Widget widget) =>
                      widget is WIcon &&
                      widget.icon == Icons.check_circle_outline,
                ),
              )
              .className,
          'text-[32px] text-green-600 dark:text-green-400',
        );
        expect(
          tester
              .widget<WDiv>(
                boxAbove(wText(trans('auth.reset_link_sent_title'))),
              )
              .className,
          'flex flex-col items-center gap-3',
        );
        expect(
          find.descendant(
            of: find.byWidgetPredicate(
              (Widget widget) =>
                  widget is WDiv &&
                  widget.className == 'flex flex-col items-stretch gap-3',
            ),
            matching: find.byType(MSButton),
          ),
          findsNWidgets(2),
        );
        expect(
          tester.widget<MSButton>(find.byType(MSButton).first).className,
          MagicStarter.formTheme.primaryButtonClassName,
        );
        expect(
          tester.widget<MSButton>(find.byType(MSButton).last).className,
          'w-full',
        );
      },
    );

    testWidgets('paints the mark, title, body, actions and buttons with the '
        'sent hooks', (tester) async {
      MagicStarter.useAuthTheme(
        MagicStarter.authTheme.copyWith(
          sentMarkClassName: 'sent-mark flex items-center justify-center',
          sentMarkIconClassName: 'sent-mark-icon',
          sentMarkIcon: Icons.mail_outline,
          sentTitleClassName: 'sent-title',
          sentBodyClassName: 'sent-body flex flex-col items-center',
          sentActionsClassName: 'sent-actions flex flex-col items-center',
          sentPrimaryButtonClassName: 'sent-primary',
          resendButtonClassName: 'sent-resend',
        ),
      );
      arrange();
      await mount(tester);

      await sendLink(tester);

      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
      expect(
        tester.widget<WDiv>(markOf(Icons.mail_outline)).className,
        'sent-mark flex items-center justify-center',
      );
      expect(
        tester
            .widget<WIcon>(
              find.byWidgetPredicate(
                (Widget widget) =>
                    widget is WIcon && widget.icon == Icons.mail_outline,
              ),
            )
            .className,
        'sent-mark-icon',
      );
      expect(
        tester
            .widget<WText>(wText(trans('auth.reset_link_sent_title')))
            .className,
        'sent-title',
      );
      expect(
        find.byWidgetPredicate(
          (Widget widget) =>
              widget is WDiv &&
              widget.className == 'sent-body flex flex-col items-center',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (Widget widget) =>
              widget is WDiv &&
              widget.className == 'sent-actions flex flex-col items-center',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<MSButton>(find.byType(MSButton).first).className,
        'sent-primary',
      );
      expect(
        tester.widget<MSButton>(find.byType(MSButton).last).className,
        'sent-resend',
      );
    });

    testWidgets('leaving the page forgets the address and the countdown', (
      tester,
    ) async {
      arrange();
      await mount(tester);
      await sendLink(tester);

      await tester.pumpWidget(const SizedBox());
      final MagicStarterAuthController controller =
          MagicStarterAuthController.instance;

      expect(controller.resetLinkEmail, isNull);
      expect(controller.resendCountdown.value, 0);

      await mount(tester);
      expect(find.byType(EditableText), findsOneWidget);
    });
  });
}
