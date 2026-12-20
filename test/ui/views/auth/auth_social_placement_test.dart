import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// A bridge with two providers whose sign-in never settles.
class _FakeSocialAuth implements MagicStarterSocialAuth {
  @override
  List<String> providers() => const ['google', 'apple'];

  @override
  String label(String provider) => provider;

  @override
  Widget icon(String provider) =>
      SizedBox.square(dimension: 16, key: Key('icon-$provider'));

  @override
  Future<Map<String, dynamic>> signIn(String provider) =>
      Completer<Map<String, dynamic>>().future;

  @override
  Future<Future<Map<String, dynamic>> Function()> beginConnect(
    String provider,
    Map<String, String> proof,
  ) => throw UnimplementedError();

  @override
  Future<String> confirm(String provider) => throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

/// Where the sign-in and register screens draw the social block: below the
/// submit by default, above the fields when the theme moves it there, and on
/// one side or the other by breakpoint when the classes say so.
void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    setUpMagicStarterForTests();
    Magic.singleton('log', () => LogManager());
    Magic.put(MagicStarterAuthController());
    Config.set('magic_starter.features.social_login', true);
    MagicStarter.useSocialAuth(_FakeSocialAuth());
  });

  Future<void> mount(WidgetTester tester, Widget view, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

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

  /// Phone first, desktop from `md`: the shape of a host that lifts the
  /// social buttons over the form on a small screen.
  const responsive = MagicStarterAuthTheme(
    socialAboveFieldsClassName: 'flex flex-col items-stretch gap-3 md:hidden',
    socialBelowSubmitClassName: 'hidden md:flex flex-col items-stretch',
    socialAboveFieldsDividerLabelKey: 'auth.or_with_email',
  );

  final screens = <(String, Widget, String)>[
    ('register', const MagicStarterRegisterView(), 'auth.register_title'),
    ('sign-in', const MagicStarterLoginView(), 'auth.login_title'),
  ];

  for (final (name, view, submitLabel) in screens) {
    Finder submit() => find.widgetWithText(MSButton, trans(submitLabel));
    Finder firstField() => find.byType(WFormInput).first;
    Finder provider() => find.byKey(const Key('icon-google'));

    void expectBelowSubmit(WidgetTester tester, String dividerKey) {
      expect(find.byType(MSSocialDivider), findsOneWidget);
      expect(provider(), findsOneWidget);
      final Rect button = tester.getRect(submit());
      final Rect divider = tester.getRect(find.byType(MSSocialDivider));
      expect(divider.top, greaterThanOrEqualTo(button.bottom));
      expect(tester.getRect(provider()).top, greaterThan(divider.bottom));
      expect(find.text(dividerKey), findsOneWidget);
    }

    void expectAboveFields(WidgetTester tester, String dividerKey) {
      expect(find.byType(MSSocialDivider), findsOneWidget);
      expect(provider(), findsOneWidget);
      final Rect field = tester.getRect(firstField());
      final Rect divider = tester.getRect(find.byType(MSSocialDivider));
      expect(tester.getRect(provider()).bottom, lessThan(divider.top));
      expect(divider.bottom, lessThanOrEqualTo(field.top));
      expect(find.text(dividerKey), findsOneWidget);
    }

    group('$name social placement', () {
      testWidgets('draws the block below the submit by default', (
        tester,
      ) async {
        await mount(tester, view, const Size(1280, 1600));

        expectBelowSubmit(tester, 'auth.or_continue_with');
      });

      testWidgets('draws the block above the fields when the theme says so', (
        tester,
      ) async {
        MagicStarter.useAuthTheme(
          const MagicStarterAuthTheme(
            socialAboveFieldsClassName: 'flex flex-col items-stretch',
            socialBelowSubmitClassName: 'hidden',
            socialAboveFieldsDividerLabelKey: 'auth.or_with_email',
          ),
        );

        await mount(tester, view, const Size(1280, 1600));

        expectAboveFields(tester, 'auth.or_with_email');
      });

      testWidgets('a below-submit label key replaces the divider text', (
        tester,
      ) async {
        MagicStarter.useAuthTheme(
          const MagicStarterAuthTheme(
            socialBelowSubmitDividerLabelKey: 'auth.or_with',
          ),
        );

        await mount(tester, view, const Size(1280, 1600));

        expectBelowSubmit(tester, 'auth.or_with');
      });

      testWidgets('a responsive host lifts the block above on a phone', (
        tester,
      ) async {
        MagicStarter.useAuthTheme(responsive);

        await mount(tester, view, const Size(600, 1800));

        expectAboveFields(tester, 'auth.or_with_email');
      });

      testWidgets('the same host keeps the block below on a desktop', (
        tester,
      ) async {
        MagicStarter.useAuthTheme(responsive);

        await mount(tester, view, const Size(1280, 1600));

        expectBelowSubmit(tester, 'auth.or_continue_with');
      });

      testWidgets('draws no block while the feature is off', (tester) async {
        Config.set('magic_starter.features.social_login', false);
        MagicStarter.useAuthTheme(responsive);

        await mount(tester, view, const Size(600, 1800));

        expect(find.byType(MSSocialDivider), findsNothing);
        expect(provider(), findsNothing);
      });
    });
  }
}
