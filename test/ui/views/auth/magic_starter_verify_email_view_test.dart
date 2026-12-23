import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  /// [settle] false pumps one timed frame instead of settling, for a screen
  /// that holds a spinner, which never settles.
  Future<void> mount(
    WidgetTester tester, {
    required String location,
    bool settle = true,
  }) async {
    MagicRoute.page(
      '/auth/verify-email',
      () => const MagicStarterVerifyEmailView(),
    );
    MagicRouter.instance.setInitialLocation(location);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) => WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    if (!settle) {
      await tester.pump(const Duration(milliseconds: 50));

      return;
    }
    await tester.pumpAndSettle();
  }

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Magic.singleton('log', () => LogManager());
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Magic.put(MagicStarterAuthController());
    Auth.fake();
  });

  tearDown(() {
    Auth.unfake();
    Http.unfake();
    MagicRouter.reset();
  });

  testWidgets('replays the mailed link once and reports success', (
    tester,
  ) async {
    final List<String> requests = <String>[];
    Http.fake((request) {
      requests.add(request.url);

      return Http.response(<String, dynamic>{'message': 'ok'});
    });

    await mount(
      tester,
      location:
          '/auth/verify-email?id=7&hash=${'a' * 40}&expires=99&signature=sig',
    );

    expect(requests, ['/email/verify/7/${'a' * 40}']);
    expect(
      find.text(trans('magic_starter.email_verification.verify_success')),
      findsOneWidget,
    );
  });

  testWidgets('verifying shows the wind spinner, not a Material one', (
    tester,
  ) async {
    final Completer<MagicResponse> pending = Completer<MagicResponse>();
    Http.fake((request) => pending.future);

    await mount(
      tester,
      location:
          '/auth/verify-email?id=7&hash=${'a' * 40}&expires=99&signature=sig',
      settle: false,
    );

    expect(find.byType(MSSpinner), findsOneWidget);
    expect(
      tester.widget<MSSpinner>(find.byType(MSSpinner)).size,
      SpinnerSize.lg,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);

    pending.complete(Http.response(<String, dynamic>{'message': 'ok'}));
    await tester.pumpAndSettle();

    expect(find.byType(MSSpinner), findsNothing);
  });

  testWidgets('a link missing its signature never reaches the API', (
    tester,
  ) async {
    final List<String> requests = <String>[];
    Http.fake((request) {
      requests.add(request.url);

      return Http.response(<String, dynamic>{'message': 'ok'});
    });

    await mount(tester, location: '/auth/verify-email?id=7&hash=abc');

    expect(requests, isEmpty);
    expect(
      find.text(trans('magic_starter.email_verification.verify_failed')),
      findsOneWidget,
    );
  });

  testWidgets('a refused link shows the failure', (tester) async {
    Http.fake(
      (request) => Http.response(<String, dynamic>{
        'message': 'Invalid signature.',
      }, 403),
    );

    await mount(
      tester,
      location:
          '/auth/verify-email?id=7&hash=${'a' * 40}&expires=99&signature=bad',
    );

    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    // The reader's wording, not the API's.
    expect(
      find.text(trans('magic_starter.email_verification.verify_failed')),
      findsOneWidget,
    );
    expect(find.text('Invalid signature.'), findsNothing);
  });

  test('the view registers only with email verification', () {
    Config.set('magic_starter.features.email_verification', false);
    expect(MagicStarterManager().view.has('auth.verify_email'), isFalse);

    Config.set('magic_starter.features.email_verification', true);
    addTearDown(
      () => Config.set('magic_starter.features.email_verification', false),
    );
    expect(MagicStarterManager().view.has('auth.verify_email'), isTrue);
  });

  testWidgets('a link whose id or hash is no key never reaches the API', (
    tester,
  ) async {
    // Dio normalises `..` out of a path, so `id=..` sent the reader's bearer
    // to another API path. Only a key-shaped id and a sha1 hash are replayed.
    final List<String> requests = <String>[];
    Http.fake((request) {
      requests.add(request.url);

      return Http.response(<String, dynamic>{'message': 'ok'});
    });

    await mount(
      tester,
      location: '/auth/verify-email?id=..&hash=..&expires=99&signature=sig',
    );

    expect(requests, isEmpty);
    expect(
      find.text(trans('magic_starter.email_verification.verify_failed')),
      findsOneWidget,
    );
  });

  testWidgets('a reader the verification signed out is told how to sign in', (
    tester,
  ) async {
    final MagicStarterAuthUser user = MagicStarterAuthUser.fromMap({'id': 7});
    Auth.fake().refreshUserUsing(() {
      unawaited(Auth.logout());

      return null;
    });
    await Auth.login({'token': 'token-1'}, user);
    Http.fake((request) => Http.response(<String, dynamic>{'message': 'ok'}));

    await mount(
      tester,
      location:
          '/auth/verify-email?id=7&hash=${'a' * 40}&expires=99&signature=sig',
    );

    expect(
      find.text(trans('magic_starter.email_verification.signed_out')),
      findsOneWidget,
    );
    expect(find.text(trans('auth.back_to_login')), findsOneWidget);
  });

  testWidgets('someone else whose session is over is not told it is theirs', (
    tester,
  ) async {
    Auth.fake().refreshUserUsing(() {
      unawaited(Auth.logout());

      return null;
    });
    await Auth.login({
      'token': 'token-1',
    }, MagicStarterAuthUser.fromMap({'id': 8}));
    Http.fake((request) => Http.response(<String, dynamic>{'message': 'ok'}));

    await mount(
      tester,
      location:
          '/auth/verify-email?id=7&hash=${'a' * 40}&expires=99&signature=sig',
    );

    expect(
      find.text(trans('magic_starter.email_verification.verify_success_other')),
      findsOneWidget,
    );
  });

  testWidgets('a reader signed in as someone else is not told it is theirs', (
    tester,
  ) async {
    Auth.fake(user: MagicStarterAuthUser.fromMap({'id': 'u-1', 'name': 'A'}));
    Http.fake((request) => Http.response(<String, dynamic>{'message': 'ok'}));

    await mount(
      tester,
      location:
          '/auth/verify-email?id=u-2&hash=${'a' * 40}&expires=99&signature=sig',
    );

    expect(
      find.text(trans('magic_starter.email_verification.verify_success_other')),
      findsOneWidget,
    );
    expect(
      find.text(trans('magic_starter.email_verification.verify_success')),
      findsNothing,
    );
  });
}
