import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// Short copy: a glyph of the test font is a full em wide, about twice a real
/// one, so the shipped sentences would not fit a phone at any text size.
class _ShortCopyLoader implements TranslationLoader {
  const _ShortCopyLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async => <String, dynamic>{
    'auth.dont_have_account': 'No account?',
    'auth.sign_up': 'Sign up',
    'auth.already_have_account': 'Registered?',
    'auth.sign_in': 'Sign in',
    'auth.remember_me': 'Stay',
    'auth.forgot_password': 'Lost?',
  };
}

void main() {
  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Magic.singleton('log', () => LogManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Magic.put(MagicStarterAuthController());
    Config.set('magic_starter.features.registration', true);
    Translator.instance.setLoader(const _ShortCopyLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    Translator.reset();
    Config.set('magic_starter.features.registration', null);
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  Future<void> mount(
    WidgetTester tester,
    Widget view, {
    required double textScale,
  }) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        home: WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: SingleChildScrollView(child: view)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (String name, Widget view, String question, String action)
      in <(String, Widget, String, String)>[
        ('sign-in', const MagicStarterLoginView(), 'No account?', 'Sign up'),
        (
          'register',
          const MagicStarterRegisterView(),
          'Registered?',
          'Sign in',
        ),
      ]) {
    group('the account link of the $name screen', () {
      // The heading of a screen may read the same, the link stands last.
      final Finder lead = find.text(question);
      final Finder link = find.text(action).last;

      testWidgets('stands on one centred line at the normal text size', (
        tester,
      ) async {
        await mount(tester, view, textScale: 1);

        final Rect first = tester.getRect(lead);
        final Rect second = tester.getRect(link);
        expect(tester.takeException(), isNull);
        expect(second.top, first.top);
        expect(second.left - first.right, 4);
        expect((first.left + second.right) / 2, closeTo(187.5, 0.5));
      });

      testWidgets(
        'takes two centred lines in one ring and one target at 200%',
        (tester) async {
          await mount(tester, view, textScale: 2);

          expect(tester.takeException(), isNull);
          final Rect first = tester.getRect(lead);
          final Rect second = tester.getRect(link);
          expect(second.top, greaterThanOrEqualTo(first.bottom));
          expect(first.center.dx, closeTo(187.5, 0.5));
          expect(second.center.dx, closeTo(187.5, 0.5));

          final Finder ring = find.ancestor(
            of: lead,
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is WDiv &&
                  (widget.className ?? '').contains('focus:ring'),
            ),
          );
          expect(ring, findsOneWidget);
          expect(
            tester.getRect(ring).expandToInclude(first),
            tester.getRect(ring),
          );
          expect(
            tester.getRect(ring).expandToInclude(second),
            tester.getRect(ring),
          );

          Element target(Finder text) => find
              .ancestor(of: text, matching: find.byType(WAnchor))
              .evaluate()
              .first;
          expect(target(link), same(target(lead)));
        },
      );
    });
  }
}
