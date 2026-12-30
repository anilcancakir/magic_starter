import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// Stands for the app's wrapper, a screen kept out of the app switcher.
class _Guarded extends StatelessWidget {
  const _Guarded({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Every surface that takes or shows a one-time or a recovery code is drawn
/// inside the wrapper of `MagicStarter.useCodeSurface`.
void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Auth.fake(
      user: MagicStarterAuthUser.fromMap(<String, dynamic>{
        'id': 1,
        'has_password': false,
        'two_factor_enabled': true,
        'name': 'Ada',
        'email': 'a@example.com',
      }),
    );
    Magic.singleton('log', () => LogManager());
    Config.set('magic_starter.features.two_factor', true);
    Config.set('magic_starter.features.email_otp', true);
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Magic.put(MagicStarterAuthController());
    Magic.put(MagicStarterOtpController());
  });

  tearDown(() {
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  Future<void> pumpPage(WidgetTester tester, Widget Function() page) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    MagicRoute.page('/page', page);
    MagicRouter.instance.setInitialLocation('/page');
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) => WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder guarded(Type surface) => find.ancestor(
    of: find.byType(WFormInput),
    matching: find.descendant(
      of: find.byType(surface),
      matching: find.byType(_Guarded),
    ),
  );

  void useGuard() =>
      MagicStarter.useCodeSurface((Widget child) => _Guarded(child: child));

  final Map<Type, Widget Function()> pages = <Type, Widget Function()>{
    MagicStarterOtpVerifyView: () => const MagicStarterOtpVerifyView(),
    MagicStarterTwoFactorChallengeView: () =>
        const MagicStarterTwoFactorChallengeView(),
  };

  for (final MapEntry<Type, Widget Function()> page in pages.entries) {
    testWidgets('${page.key} is drawn inside the wrapper', (tester) async {
      useGuard();
      await pumpPage(tester, page.value);

      expect(guarded(page.key), findsOneWidget);
    });

    testWidgets('${page.key} is drawn bare without one', (tester) async {
      await pumpPage(tester, page.value);

      expect(find.byType(WFormInput), findsOneWidget);
      expect(find.byType(_Guarded), findsNothing);
    });
  }

  Widget opener(void Function(BuildContext context) open) => Builder(
    builder: (BuildContext context) =>
        TextButton(onPressed: () => open(context), child: const Text('open')),
  );

  final Map<String, void Function(BuildContext)>
  dialogs = <String, void Function(BuildContext)>{
    'the step-up dialog': (BuildContext context) => confirmIdentity(context),
    'the step-up dialog that narrows what it takes': (BuildContext context) =>
        confirmIdentity(context, accepts: ValueNotifier<List<String>?>(null)),
    'the two-factor setup': (BuildContext context) =>
        MagicStarterTwoFactorModal.show(
          context,
          setupData: const <String, dynamic>{'secret': 'ABC'},
          onConfirm: (_) async => false,
        ),
  };

  for (final MapEntry<String, void Function(BuildContext)> dialog
      in dialogs.entries) {
    testWidgets('${dialog.key} has the wrapper for as long as it is open', (
      tester,
    ) async {
      useGuard();
      await pumpPage(tester, () => opener(dialog.value));
      expect(find.byType(_Guarded), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(_Guarded),
          matching: find.byType(EditableText),
        ),
        findsWidgets,
      );

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(find.byType(_Guarded), findsNothing);
    });
  }

  final Map<String, Widget Function()> settings = <String, Widget Function()>{
    'the two-factor page': () =>
        MagicStarter.view.make('settings.security.two_factor'),
    'the profile settings': () =>
        const SingleChildScrollView(child: MagicStarterProfileSettingsView()),
  };

  for (final MapEntry<String, Widget Function()> page in settings.entries) {
    testWidgets('the recovery codes of ${page.key} are drawn inside it', (
      tester,
    ) async {
      Auth.fake(
        user: MagicStarterAuthUser.fromMap(<String, dynamic>{
          'id': 1,
          'has_password': true,
          'two_factor_enabled': true,
          'name': 'Ada',
        }),
      );
      Http.fake(
        (_) => Http.response(<String, dynamic>{
          'data': <String>['aaaaa-bbbbb'],
        }, 200),
      );
      addTearDown(Http.unfake);
      Magic.put(MagicStarterProfileController());
      Gate.define('starter.manage-two-factor', (user, [_]) => true);
      addTearDown(Gate.flush);
      useGuard();
      await pumpPage(tester, page.value);
      expect(find.byType(_Guarded), findsNothing);

      final Finder show = find.text(
        trans('profile.two_factor_show_recovery_codes'),
      );
      await tester.ensureVisible(show);
      await tester.tap(show);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(MagicStarterPasswordConfirmDialog),
          matching: find.byType(EditableText),
        ),
        'secret-1',
      );
      await tester.tap(find.text(trans('common.confirm')));
      await tester.pumpAndSettle();
      expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);

      expect(
        find.descendant(
          of: find.byType(_Guarded),
          matching: find.text('aaaaa-bbbbb'),
        ),
        findsOneWidget,
      );
    });
  }

  test('a reset manager forgets the wrapper', () {
    useGuard();
    MagicStarter.manager.reset();

    const Widget child = SizedBox();
    expect(MagicStarter.codeSurface(child), same(child));
  });
}
