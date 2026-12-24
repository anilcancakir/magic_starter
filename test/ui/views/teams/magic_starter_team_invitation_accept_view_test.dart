import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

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

/// The public preview `GET /invitations/{token}` answers with.
Map<String, dynamic> _preview({Object? inviter = const {'name': 'Ada'}}) {
  return {
    'data': {
      'team': {'name': 'Acme'},
      'inviter': inviter,
      'email': 'grace@example.com',
      'role': 'member',
      'expires_at': '2026-12-11T00:00:00Z',
    },
  };
}

void main() {
  late MagicStarterTeamController controller;
  late List<MagicRequest> posted;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Magic.singleton('log', () => LogManager());
    Config.set('magic_starter.features.teams', true);
    Config.set('magic_starter.features.registration', true);
    setUpMagicStarterForTests();
    Auth.fake();
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
    controller = MagicStarterTeamController.instance;
    posted = <MagicRequest>[];
  });

  tearDown(() {
    MagicRouter.instance.pullIntendedUrl();
    Http.unfake();
    Auth.unfake();
    Translator.reset();
    controller.members.dispose();
    controller.invitations.dispose();
    controller.currentTeamId.dispose();
    MagicRouter.reset();
  });

  /// Answers the preview with [preview] and [previewStatus], and every accept
  /// with [accept], recording each accept in [posted].
  void serve({
    Map<String, dynamic>? preview,
    int previewStatus = 200,
    MagicResponse? accept,
  }) {
    Http.fake((MagicRequest request) {
      if (request.method == 'GET') {
        return Http.response(preview ?? _preview(), previewStatus);
      }
      posted.add(request);

      return accept ?? Http.response(<String, dynamic>{});
    });
  }

  void signInAs(String email, {bool guest = false}) {
    Auth.fake(
      user: MagicStarter.createUser({
        'id': 1,
        'name': 'Someone',
        'email': email,
        if (guest) 'is_guest': true,
      }),
    );
  }

  Future<void> mount(
    WidgetTester tester, {
    Widget view = const MagicStarterTeamInvitationAcceptView(),
    Widget Function(Widget child)? frame,
  }) async {
    MagicRoute.page('/', () => const Text('home-page'));
    MagicRoute.page('/auth/login', () => const Text('login-page'));
    MagicRoute.page('/auth/register', () => const Text('register-page'));
    MagicRoute.page('/invitations/:token/accept', () => view);
    MagicRouter.instance.setInitialLocation('/invitations/tok1/accept');

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) => WindTheme(
          data: WindThemeData(),
          child: frame == null
              ? Scaffold(body: SingleChildScrollView(child: child))
              : frame(child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The router's location, split into path and query.
  Uri location() => Uri.parse(MagicRouter.instance.currentLocation!);

  Finder button(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(WButton));

  group('MagicStarterTeamInvitationAcceptView — slot injection', () {
    testWidgets('renders header slot when registered', (tester) async {
      serve();
      MagicStarter.view.slot(
        'teams.invitation_accept',
        'header',
        (ctx) => const Text('Custom Header'),
      );

      await mount(tester);

      expect(find.text('Custom Header'), findsOneWidget);
    });

    testWidgets('renders footer slot when registered', (tester) async {
      serve();
      MagicStarter.view.slot(
        'teams.invitation_accept',
        'footer',
        (ctx) => const Text('Custom Footer'),
      );

      await mount(tester);

      expect(find.text('Custom Footer'), findsOneWidget);
    });

    testWidgets('renders both slots on an expired invitation', (tester) async {
      serve(previewStatus: 410, preview: {'code': 'expired'});
      MagicStarter.view.slot(
        'teams.invitation_accept',
        'header',
        (ctx) => const Text('Custom Header'),
      );
      MagicStarter.view.slot(
        'teams.invitation_accept',
        'footer',
        (ctx) => const Text('Custom Footer'),
      );

      await mount(tester);

      expect(find.text('Custom Header'), findsOneWidget);
      expect(find.text('Custom Footer'), findsOneWidget);
    });
  });

  group('MagicStarterTeamInvitationAcceptView — a short viewport', () {
    testWidgets('scrolls itself instead of overflowing a bounded height', (
      tester,
    ) async {
      // A host whose content box does not scroll (`flex-1 min-h-0`, which
      // every app with a stacked route needs) hands it a bounded height, and
      // a landscape phone makes that height short.
      serve();
      await tester.binding.setSurfaceSize(const Size(390, 300));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await mount(tester, frame: (child) => Scaffold(body: child));

      expect(tester.takeException(), isNull);
    });
  });

  group('MagicStarterTeamInvitationAcceptView — page container', () {
    Finder cardInsideContainer() => find.descendant(
      of: find.byType(MSPageContainer),
      matching: find.byType(MagicStarterAuthFormCard),
    );

    testWidgets('wraps the card in the page container by default', (
      tester,
    ) async {
      serve();
      await mount(tester);

      expect(cardInsideContainer(), findsOneWidget);
    });

    testWidgets('wraps the card in the page container on success', (
      tester,
    ) async {
      serve();
      await mount(tester);

      controller.setSuccess(true);
      await tester.pumpAndSettle();

      expect(cardInsideContainer(), findsOneWidget);
    });

    testWidgets('wraps the card in the page container on error', (
      tester,
    ) async {
      serve();
      await mount(tester);

      controller.setError('Invitation expired');
      await tester.pumpAndSettle();

      expect(cardInsideContainer(), findsOneWidget);
    });
  });

  group('MagicStarterTeamInvitationAcceptView — a guest', () {
    testWidgets('sees who invited them, to which team, and which email', (
      tester,
    ) async {
      serve();

      await mount(tester);

      expect(
        find.text(
          trans('teams.invitation_invited_by', {
            'team': 'Acme',
            'inviter': 'Ada',
          }),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          trans('teams.invitation_sent_to', {'email': 'grace@example.com'}),
        ),
        findsOneWidget,
      );
      expect(
        button(trans('teams.invitation_join', {'team': 'Acme'})),
        findsNothing,
      );
      expect(posted, isEmpty, reason: 'nothing is accepted without a click');
    });

    testWidgets('without an inviter names the team alone', (tester) async {
      serve(preview: _preview(inviter: null));

      await mount(tester);

      expect(
        find.text(trans('teams.invitation_invited', {'team': 'Acme'})),
        findsOneWidget,
      );
    });

    testWidgets('creates an account for the invited email and comes back', (
      tester,
    ) async {
      serve();
      await mount(tester);

      await tester.tap(button(trans('auth.register_title')));
      await tester.pumpAndSettle();

      expect(find.text('register-page'), findsOneWidget);
      expect(location().path, '/auth/register');
      expect(location().queryParameters, {
        'next': '/invitations/tok1/accept',
        'email': 'grace@example.com',
        'invitation': 'tok1',
      });
    });

    testWidgets('signs in and comes back', (tester) async {
      serve();
      await mount(tester);

      await tester.tap(button(trans('auth.sign_in')));
      await tester.pumpAndSettle();

      expect(find.text('login-page'), findsOneWidget);
      expect(location().path, '/auth/login');
      expect(location().queryParameters, {'next': '/invitations/tok1/accept'});
    });

    testWidgets('is offered no account creation while registration is off', (
      tester,
    ) async {
      Config.set('magic_starter.features.registration', false);
      serve();

      await mount(tester);

      expect(button(trans('auth.register_title')), findsNothing);
      expect(button(trans('auth.sign_in')), findsOneWidget);
    });

    testWidgets('on an anonymous guest-auth session is treated as signed out', (
      tester,
    ) async {
      signInAs('device-123@guest.local', guest: true);
      serve();

      await mount(tester);

      expect(button(trans('auth.sign_in')), findsOneWidget);
      expect(
        find.text(
          trans('teams.invitation_mismatch', {
            'email': 'grace@example.com',
            'account': 'device-123@guest.local',
          }),
        ),
        findsNothing,
      );
    });
  });

  group('MagicStarterTeamInvitationAcceptView — signed in as the invitee', () {
    testWidgets('joins with one click, ignoring email case', (tester) async {
      signInAs('Grace@Example.com');
      serve();
      await mount(tester);

      expect(posted, isEmpty);

      await tester.tap(
        button(trans('teams.invitation_join', {'team': 'Acme'})),
      );
      await tester.pumpAndSettle();
      // The toast's own timer.
      await tester.pump(const Duration(seconds: 3));

      expect(posted, hasLength(1));
      expect(posted.single.url, '/invitations/tok1/accept');
      expect(posted.single.data, isNull);
      expect(find.text('home-page'), findsOneWidget);
    });

    testWidgets('a server mismatch asks to confirm, naming the masked email', (
      tester,
    ) async {
      signInAs('grace@example.com');
      serve(
        accept: Http.response(<String, dynamic>{
          'code': 'email_mismatch',
          'requires_confirmation': true,
          'masked_email': 'g***@example.com',
          'message': 'Mismatch',
        }, 409),
      );
      await mount(tester);

      await tester.tap(
        button(trans('teams.invitation_join', {'team': 'Acme'})),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          trans('teams.invitation_mismatch', {
            'email': 'g***@example.com',
            'account': 'grace@example.com',
          }),
        ),
        findsOneWidget,
      );
      expect(button(trans('teams.invitation_join_anyway')), findsOneWidget);
    });
  });

  group('MagicStarterTeamInvitationAcceptView — signed in as someone else', () {
    testWidgets('names both addresses before anything is sent', (tester) async {
      signInAs('bob@example.com');
      serve();

      await mount(tester);

      expect(
        find.text(
          trans('teams.invitation_mismatch', {
            'email': 'grace@example.com',
            'account': 'bob@example.com',
          }),
        ),
        findsOneWidget,
      );
      expect(posted, isEmpty);
    });

    testWidgets('joins with this account by confirming the mismatch', (
      tester,
    ) async {
      signInAs('bob@example.com');
      serve();
      await mount(tester);

      await tester.tap(button(trans('teams.invitation_join_anyway')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));

      expect(posted, hasLength(1));
      expect(posted.single.data, {'confirm_email_mismatch': true});
      expect(find.text('home-page'), findsOneWidget);
    });

    testWidgets('uses another account: signs out, then sign-in comes back', (
      tester,
    ) async {
      signInAs('bob@example.com');
      serve();
      await mount(tester);

      await tester.tap(button(trans('teams.invitation_use_another_account')));
      await tester.pumpAndSettle();

      expect(Auth.check(), isFalse);
      expect(posted, isEmpty);
      expect(location().path, '/auth/login');
      expect(location().queryParameters, {'next': '/invitations/tok1/accept'});
    });

    testWidgets('a refused mismatch shows the server message', (tester) async {
      signInAs('bob@example.com');
      serve(
        accept: Http.response(<String, dynamic>{
          'code': 'wrong_email',
          'message': 'Sign in with the invited address.',
        }, 403),
      );
      await mount(tester);

      await tester.tap(button(trans('teams.invitation_join_anyway')));
      await tester.pumpAndSettle();

      expect(find.text('Sign in with the invited address.'), findsOneWidget);
      expect(button(trans('teams.invitation_join_anyway')), findsNothing);
      expect(
        button(trans('teams.invitation_use_another_account')),
        findsOneWidget,
      );
    });
  });

  group('MagicStarterTeamInvitationAcceptView — a dead invitation', () {
    for (final (int status, String title, String body) in [
      (410, 'teams.invitation_expired_title', 'teams.invitation_expired'),
      (404, 'teams.invitation_not_found_title', 'teams.invitation_not_found'),
    ]) {
      testWidgets('$status explains itself and sends a guest to sign in', (
        tester,
      ) async {
        serve(previewStatus: status, preview: {'message': 'Gone'});
        await mount(tester);

        expect(find.text(trans(title)), findsOneWidget);
        expect(find.text(trans(body)), findsOneWidget);
        expect(find.text(trans('common.go_to_dashboard')), findsNothing);

        await tester.tap(find.text(trans('auth.sign_in')));
        await tester.pumpAndSettle();

        expect(location().path, '/auth/login');
        expect(location().queryParameters, isEmpty);
      });

      testWidgets('$status sends a signed-in user to the dashboard', (
        tester,
      ) async {
        signInAs('grace@example.com');
        serve(previewStatus: status, preview: {'message': 'Gone'});
        await mount(tester);

        expect(find.text(trans(body)), findsOneWidget);

        await tester.tap(find.text(trans('common.go_to_dashboard')));
        await tester.pumpAndSettle();

        expect(find.text('home-page'), findsOneWidget);
      });
    }
  });

  group('MagicStarterTeamInvitationAcceptView, opened over a mounted page', () {
    for (final (String name, Widget under) in <(String, Widget)>[
      ('another invitation', const MagicStarterTeamInvitationAcceptView()),
      ('team settings', const MagicStarterTeamSettingsView()),
      ('team create', const MagicStarterTeamCreateView()),
    ]) {
      testWidgets('over $name it notifies nobody mid-build', (tester) async {
        signInAs('grace@example.com');
        serve();
        MagicRoute.page('/under', () => Scaffold(body: under));
        // With a transition the page beneath is still on stage while this one
        // is built, so it takes a notification at once.
        MagicRoute.page(
          '/invitations/:token/accept',
          () => const Scaffold(body: MagicStarterTeamInvitationAcceptView()),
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
        controller.setError('stale refusal');
        await tester.pump();

        MagicRouter.instance.routerConfig.push('/invitations/tok2/accept');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        // The page beneath is offstage now, so what is found is the new one.
        expect(
          find.byType(MagicStarterTeamInvitationAcceptView),
          findsOneWidget,
        );
        expect(find.text('stale refusal'), findsNothing);
      });
    }
  });

  group('MagicStarterTeamInvitationAcceptView, uncovered again', () {
    testWidgets('names the team its own button joins', (tester) async {
      signInAs('grace@example.com');
      final List<String> sent = <String>[];
      Http.fake((MagicRequest request) {
        sent.add('${request.method} ${request.url}');
        if (request.method != 'GET') return Http.response(<String, dynamic>{});

        final Map<String, dynamic> preview = _preview();
        (preview['data'] as Map<String, dynamic>)['team'] = {
          'name': request.url.contains('tok2') ? 'Second' : 'First',
        };

        return Http.response(preview);
      });
      MagicRoute.page('/', () => const Text('home-page'));
      MagicRoute.page(
        '/invitations/:token/accept',
        () => const Scaffold(body: MagicStarterTeamInvitationAcceptView()),
      ).transition(RouteTransition.fade);
      MagicRouter.instance.setInitialLocation('/invitations/tok1/accept');
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
          builder: (context, child) =>
              WindTheme(data: WindThemeData(), child: child!),
        ),
      );
      await tester.pumpAndSettle();
      MagicRouter.instance.routerConfig.push('/invitations/tok2/accept');
      await tester.pumpAndSettle();
      expect(find.textContaining('Second'), findsWidgets);

      MagicRouter.instance.routerConfig.pop();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Second'), findsNothing);
      expect(find.textContaining('First'), findsWidgets);

      await tester.tap(find.byType(WButton));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));

      expect(sent, contains('POST /invitations/tok1/accept'));
      expect(sent, isNot(contains('POST /invitations/tok2/accept')));
    });

    testWidgets('a dialog over it reads nothing again', (tester) async {
      signInAs('grace@example.com');
      int reads = 0;
      Http.fake((MagicRequest request) {
        if (request.method == 'GET') reads++;

        return Http.response(_preview());
      });
      await mount(tester);

      final BuildContext context = tester.element(
        find.byType(MagicStarterTeamInvitationAcceptView),
      );
      showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (_) => const Text('A dialog'),
      );
      await tester.pumpAndSettle();
      Navigator.of(context).pop();
      await tester.pumpAndSettle();

      expect(reads, 1);
    });
  });

  group('MagicStarterTeamInvitationAcceptView — the invitation token', () {
    testWidgets('accepts the token of its own route across two shells', (
      tester,
    ) async {
      // The invitation route is not stacked, so a push over a page in another
      // shell makes the router build the page underneath after this one; a read
      // of the router's last-built state named that page's token.
      signInAs('grace@example.com');
      final List<String> sent = <String>[];
      Http.fake((MagicRequest request) {
        sent.add('${request.method} ${request.url}');

        return Http.response(
          request.method == 'GET' ? _preview() : <String, dynamic>{},
        );
      });

      MagicRoute.page('/', () => const Text('home-page'));
      MagicRoute.group(
        layout: (child) => Column(children: [Expanded(child: child)]),
        routes: () {
          MagicRoute.page('/elsewhere/:token', () => const Text('Elsewhere'));
        },
      );
      MagicRoute.group(
        layoutId: 'app',
        layout: (child) => Column(children: [Expanded(child: child)]),
        routes: () {
          MagicRoute.page(
            '/invitations/:token/accept',
            () => const MagicStarterTeamInvitationAcceptView(),
          );
        },
      );
      MagicRouter.instance.setInitialLocation('/elsewhere/tok1');
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
          builder: (context, child) =>
              WindTheme(data: WindThemeData(), child: child!),
        ),
      );
      await tester.pumpAndSettle();

      MagicRouter.instance.routerConfig.push('/invitations/tok2/accept');
      await tester.pumpAndSettle();

      await tester.tap(find.byType(WButton));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));

      expect(sent, contains('GET /invitations/tok2'));
      expect(sent, isNot(contains('GET /invitations/tok1')));
      expect(sent, contains('POST /invitations/tok2/accept'));
      expect(sent, isNot(contains('POST /invitations/tok1/accept')));
    });
  });
}
