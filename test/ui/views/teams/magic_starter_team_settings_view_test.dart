import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

import '../../../support/menu_theme_expectation.dart';

class MockNetworkDriver implements NetworkDriver {
  MagicResponse? nextResponse;

  void mockResponse({required int statusCode, dynamic data}) {
    nextResponse = MagicResponse(data: data ?? {}, statusCode: statusCode);
  }

  @override
  Future<MagicResponse> get(
    String url, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  void addInterceptor(MagicNetworkInterceptor interceptor) {}
  @override
  Future<MagicResponse> post(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> put(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> delete(
    String url, {
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> index(
    String resource, {
    Map<String, dynamic>? filters,
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> show(
    String resource,
    String id, {
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> store(
    String resource,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> update(
    String resource,
    String id,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> destroy(
    String resource,
    String id, {
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
  @override
  Future<MagicResponse> upload(
    String url, {
    required Map<String, dynamic> data,
    required Map<String, dynamic> files,
    Map<String, String>? headers,
  }) async => nextResponse ?? MagicResponse(data: {}, statusCode: 200);
}

void main() {
  Widget wrap(Widget widget) {
    final themeData = WindThemeData(
      colors: {
        'primary': Colors.indigo,
        'danger': Colors.red,
        'warning': Colors.amber,
      },
    );
    return WindTheme(
      data: themeData,
      child: MaterialApp(
        theme: themeData.toThemeData(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(width: 1200, height: 2000, child: widget),
          ),
        ),
      ),
    );
  }

  group('MagicStarterTeamSettingsView — confirm dialogs', () {
    late MagicStarterTeamController controller;

    setUp(() {
      MagicApp.reset();
      Magic.flush();
      Magic.singleton('log', () => LogManager());
      Magic.singleton('magic_starter', () => MagicStarterManager());
      Magic.singleton('network', () => MockNetworkDriver());
      Config.set('magic_starter.features.teams', true);
      Config.set('wind.colors.primary', 'indigo');
      controller = MagicStarterTeamController.instance;
    });

    tearDown(() {
      controller.members.dispose();
      controller.invitations.dispose();
      controller.currentTeamId.dispose();
    });

    testWidgets('the role select wears the menu theme', (tester) async {
      await expectSelectsWearMenuTheme(tester, () async {
        await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
        await tester.pumpAndSettle();
      });
    });

    testWidgets(
      'tapping remove member shows MagicStarterConfirmDialog with danger variant',
      (tester) async {
        controller.members.value = [
          {
            'id': 1,
            'name': 'Test User',
            'email': 'test@example.com',
            'role': 'member',
          },
        ];

        await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
        await tester.pumpAndSettle();

        // Find the close icon in the member row (remove action)
        final closeIcons = find.byIcon(Icons.close);
        expect(closeIcons, findsOneWidget);

        await tester.tap(closeIcons);
        await tester.pumpAndSettle();

        // Confirm dialog should appear with correct title and description
        expect(find.text(trans('teams.confirm_remove_member')), findsOneWidget);
        expect(find.text(trans('teams.remove')), findsOneWidget);
      },
    );

    testWidgets(
      'tapping cancel invitation shows MagicStarterConfirmDialog with danger variant',
      (tester) async {
        controller.invitations.value = [
          {'id': 42, 'email': 'invite@example.com', 'role': 'member'},
        ];

        await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
        await tester.pumpAndSettle();

        // Find the close icon in the invitation row (cancel action)
        final closeIcons = find.byIcon(Icons.close);
        expect(closeIcons, findsOneWidget);

        await tester.ensureVisible(closeIcons);
        await tester.pumpAndSettle();
        await tester.tap(closeIcons);
        await tester.pumpAndSettle();

        // Confirm dialog should appear
        expect(find.text(trans('teams.confirm_cancel_invite')), findsOneWidget);
      },
    );

    testWidgets(
      'no Material AlertDialog is used — uses ConfirmDialog instead',
      (tester) async {
        controller.members.value = [
          {
            'id': 1,
            'name': 'Test User',
            'email': 'test@example.com',
            'role': 'member',
          },
        ];

        await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        // Verify no Material AlertDialog in widget tree
        expect(find.byType(AlertDialog), findsNothing);
        // Verify MagicStarterConfirmDialog is used
        expect(find.byType(MagicStarterConfirmDialog), findsOneWidget);
      },
    );
  });

  // -------------------------------------------------------------------------
  // Slot injection tests
  // -------------------------------------------------------------------------

  group('MagicStarterTeamSettingsView — slot injection', () {
    late MagicStarterTeamController controller;

    setUp(() {
      MagicApp.reset();
      Magic.flush();
      Magic.singleton('log', () => LogManager());
      Magic.singleton('magic_starter', () => MagicStarterManager());
      Magic.singleton('network', () => MockNetworkDriver());
      Config.set('magic_starter.features.teams', true);
      Config.set('wind.colors.primary', 'indigo');
      controller = MagicStarterTeamController.instance;
    });

    tearDown(() {
      controller.members.dispose();
      controller.invitations.dispose();
      controller.currentTeamId.dispose();
    });

    testWidgets('header slot renders injected widget', (tester) async {
      MagicStarter.view.slot(
        'teams.settings',
        'header',
        (ctx) => const Text('Custom Header'),
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(find.text('Custom Header'), findsOneWidget);
    });

    testWidgets('footer slot renders injected widget', (tester) async {
      MagicStarter.view.slot(
        'teams.settings',
        'footer',
        (ctx) => const Text('Custom Footer'),
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(find.text('Custom Footer'), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  // Theme consumption tests
  // -------------------------------------------------------------------------

  group('MagicStarterTeamSettingsView — theme consumption', () {
    late MagicStarterTeamController controller;

    setUp(() {
      MagicApp.reset();
      Magic.flush();
      Magic.singleton('log', () => LogManager());
      Magic.singleton('magic_starter', () => MagicStarterManager());
      Magic.singleton('network', () => MockNetworkDriver());
      Config.set('magic_starter.features.teams', true);
      Config.set('wind.colors.primary', 'indigo');
      controller = MagicStarterTeamController.instance;
    });

    tearDown(() {
      controller.members.dispose();
      controller.invitations.dispose();
      controller.currentTeamId.dispose();
    });

    testWidgets('custom FormTheme renders without crash', (tester) async {
      MagicStarter.useFormTheme(
        const MagicStarterFormTheme(
          inputClassName: 'rounded-none border-2 border-blue-500',
          labelClassName: 'text-xs font-bold text-blue-700',
        ),
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  // -------------------------------------------------------------------------
  // Save button tap target
  // -------------------------------------------------------------------------

  group('MagicStarterTeamSettingsView, save button', () {
    late MagicStarterTeamController controller;
    late FakeNetworkDriver network;

    setUp(() {
      MagicApp.reset();
      Magic.flush();
      Magic.singleton('log', () => LogManager());
      Magic.singleton('magic_starter', () => MagicStarterManager());
      Config.set('magic_starter.features.teams', true);
      Config.set('wind.colors.primary', 'indigo');
      Auth.fake(
        user: MagicStarterAuthUser.fromMap({
          'id': 1,
          'name': 'Ada',
          'current_team_id': 1,
        }),
      );
      network = Http.fake((MagicRequest request) {
        if (request.method == 'GET' && request.url == '/teams/1/members') {
          return Http.response({'data': []});
        }
        return Http.response({
          'data': {'id': 1, 'name': 'Team X'},
        });
      });
      MagicStarter.useTeamResolver(
        currentTeam: () => const MagicStarterTeam(id: 1, name: 'Team X'),
        allTeams: () => const [MagicStarterTeam(id: 1, name: 'Team X')],
        onSwitch: (dynamic id) => MagicStarter.switchTeam('$id'),
      );
      controller = MagicStarterTeamController.instance;
    });

    tearDown(() {
      Auth.unfake();
      Http.unfake();
      controller.members.dispose();
      controller.invitations.dispose();
      controller.currentTeamId.dispose();
    });

    testWidgets('is a 44 px tap target at 390x844 and still saves', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      // The button's own node: the whole-screen guideline also trips on the
      // 28x28 header back button, which is not under test here.
      final Finder save = find.widgetWithText(MSButton, 'common.save');
      expect(save, findsOneWidget);
      expect(tester.getSemantics(save).rect.height, greaterThanOrEqualTo(44));

      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      network.assertSent((r) => r.method == 'PUT' && r.url == '/teams/1');
      semantics.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // Danger zone: delete team
  // -------------------------------------------------------------------------

  group('MagicStarterTeamSettingsView, delete team', () {
    late MagicStarterTeamController controller;
    late FakeNetworkDriver network;

    const ownerRow = {
      'id': 1,
      'name': 'Ada',
      'email': 'ada@example.com',
      'role': 'owner',
    };

    /// Boots the screen for signed-in user 1 on team 1, with [team] as the
    /// resolver's view of it, [members] as the server's member list and
    /// [deleteAnswer] as the answer to `DELETE /teams/1`.
    void boot({
      required MagicStarterTeam team,
      required List<Map<String, dynamic>> members,
      Map<String, dynamic> deleteAnswer = const {
        'data': null,
        'message': 'Team deleted.',
      },
      int deleteStatus = 200,
      Object userId = 1,
      List<MagicStarterTeam>? allTeams,
      Map<String, dynamic>? userAnswer,
    }) {
      MagicApp.reset();
      Magic.flush();
      Magic.singleton('log', () => LogManager());
      Magic.singleton('magic_starter', () => MagicStarterManager());
      Config.set('magic_starter.features.teams', true);
      Config.set('wind.colors.primary', 'indigo');
      Auth.fake(
        user: MagicStarterAuthUser.fromMap({
          'id': userId,
          'name': 'Ada',
          'current_team_id': 1,
        }),
      );
      network = Http.fake((MagicRequest request) {
        if (request.method == 'GET' && request.url == '/teams/1/members') {
          return Http.response({'data': members});
        }
        if (request.method == 'DELETE' && request.url == '/teams/1') {
          return Http.response(deleteAnswer, deleteStatus);
        }
        if (userAnswer != null &&
            request.method == 'GET' &&
            request.url == '/auth/user') {
          return Http.response(userAnswer);
        }
        return Http.response({'data': []});
      });
      MagicStarter.useTeamResolver(
        currentTeam: () => team,
        allTeams: () => allTeams ?? [team],
        onSwitch: (dynamic id) => MagicStarter.switchTeam('$id'),
      );
      controller = MagicStarterTeamController.instance;
    }

    tearDown(() {
      Auth.unfake();
      Http.unfake();
      controller.members.dispose();
      controller.invitations.dispose();
      controller.currentTeamId.dispose();
    });

    Finder deleteButton() => find.widgetWithText(MSButton, 'teams.delete_team');

    testWidgets('shows for the owner of a non-personal team', (tester) async {
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [ownerRow],
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(find.text('teams.delete_team_description'), findsOneWidget);
      expect(deleteButton(), findsOneWidget);
    });

    testWidgets('is absent on a personal team', (tester) async {
      boot(
        team: const MagicStarterTeam(
          id: 1,
          name: 'Ada\'s Team',
          isPersonalTeam: true,
        ),
        members: [ownerRow],
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(find.text('teams.delete_team_description'), findsNothing);
      expect(deleteButton(), findsNothing);
    });

    testWidgets('is absent for a member who does not own the team', (
      tester,
    ) async {
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [
          {
            'id': 10,
            'name': 'Owen',
            'email': 'owen@example.com',
            'role': 'owner',
          },
          {'id': 1, 'name': 'Ada', 'email': 'ada@example.com', 'role': 'admin'},
        ],
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(find.text('teams.delete_team_description'), findsNothing);
      expect(deleteButton(), findsNothing);
    });

    testWidgets('confirming the danger dialog deletes the team', (
      tester,
    ) async {
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [ownerRow],
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      await tester.ensureVisible(deleteButton());
      await tester.tap(deleteButton());
      await tester.pumpAndSettle();

      final Finder dialog = find.byType(MagicStarterConfirmDialog);
      expect(dialog, findsOneWidget);
      expect(
        tester.widget<MagicStarterConfirmDialog>(dialog).variant,
        ConfirmDialogVariant.danger,
      );
      network.assertNotSent((r) => r.method == 'DELETE');

      await tester.tap(
        find.descendant(of: dialog, matching: find.text('teams.delete_team')),
      );
      await tester.pumpAndSettle();

      network.assertSent((r) => r.method == 'DELETE' && r.url == '/teams/1');
    });

    // Under a real router, so the move home after the delete is observable;
    // the user read answers with the team the server switched to.
    testWidgets('a confirmed delete lands on the home route', (tester) async {
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [ownerRow],
        allTeams: const [
          MagicStarterTeam(id: 1, name: 'Team X'),
          MagicStarterTeam(id: 2, name: 'Ada', isPersonalTeam: true),
        ],
        userAnswer: const {
          'data': {'id': 1, 'name': 'Ada', 'current_team_id': 2},
        },
      );
      MagicRouter.reset();
      addTearDown(MagicRouter.reset);
      MagicRoute.page('/', () => const Text('home page'));
      MagicRoute.page(
        '/teams/settings',
        () => const SingleChildScrollView(
          child: SizedBox(
            width: 1200,
            height: 2000,
            child: MagicStarterTeamSettingsView(),
          ),
        ),
      );
      MagicRouter.instance.setInitialLocation('/teams/settings');
      final themeData = WindThemeData(
        colors: {
          'primary': Colors.indigo,
          'danger': Colors.red,
          'warning': Colors.amber,
        },
      );

      await tester.pumpWidget(
        WindTheme(
          data: themeData,
          child: MaterialApp.router(
            theme: themeData.toThemeData(),
            routerConfig: MagicRouter.instance.routerConfig,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(deleteButton());
      await tester.tap(deleteButton());
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MagicStarterConfirmDialog),
          matching: find.text('teams.delete_team'),
        ),
      );
      await tester.pumpAndSettle();

      network.assertSent((r) => r.method == 'GET' && r.url == '/auth/user');
      expect(MagicRouter.instance.currentPath, '/');
      expect(find.text('home page'), findsOneWidget);

      // Let the "team deleted" toast run out before the tree is torn down.
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('cancelling the danger dialog deletes nothing', (tester) async {
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [ownerRow],
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      await tester.ensureVisible(deleteButton());
      await tester.tap(deleteButton());
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MagicStarterConfirmDialog),
          matching: find.text('common.cancel'),
        ),
      );
      await tester.pumpAndSettle();

      network.assertNotSent((r) => r.method == 'DELETE');
    });

    testWidgets('shows for the owner when user ids are UUID strings', (
      tester,
    ) async {
      const uuid = '9b2f6c1e-4d3a-4f7b-8e21-5a6c7d8e9f01';
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [
          {...ownerRow, 'id': uuid},
        ],
        userId: uuid,
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(deleteButton(), findsOneWidget);
    });

    // The owner row belongs to team 1; offering team 2's delete off it would
    // aim the delete at a team whose owner nobody checked.
    testWidgets('is absent while the members belong to another team', (
      tester,
    ) async {
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        allTeams: const [
          MagicStarterTeam(id: 1, name: 'Team X'),
          MagicStarterTeam(id: 2, name: 'Team Y'),
        ],
        members: [ownerRow],
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();
      expect(deleteButton(), findsOneWidget);

      controller.currentTeamId.value = 2;
      controller.refreshUI();
      await tester.pump();

      expect(deleteButton(), findsNothing);
    });

    testWidgets('sits after the host\'s afterSection:members slot', (
      tester,
    ) async {
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [ownerRow],
      );
      MagicStarter.view.slot(
        'teams.settings',
        'afterSection:members',
        (ctx) => const Text('After Members'),
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('After Members')).dy,
        lessThan(tester.getTopLeft(deleteButton()).dy),
      );
    });

    testWidgets('a refused delete shows the server message on the card', (
      tester,
    ) async {
      const refusal = 'The team cannot be deleted while it is billed.';
      boot(
        team: const MagicStarterTeam(id: 1, name: 'Team X'),
        members: [ownerRow],
        deleteStatus: 422,
        deleteAnswer: const {
          'message': 'The given data was invalid.',
          'errors': {
            'team': [refusal],
          },
        },
      );

      await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
      await tester.pumpAndSettle();

      await tester.ensureVisible(deleteButton());
      await tester.tap(deleteButton());
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MagicStarterConfirmDialog),
          matching: find.text('teams.delete_team'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(refusal), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  // Session scope reset: a team switch must refresh THIS mounted screen
  // without a full app remount (see MagicStarterServiceProvider's
  // _ReloadOnAuthRestored and MagicStarterTeamController.resetForSession).
  // -------------------------------------------------------------------------

  group('MagicStarterTeamSettingsView, session scope reset', () {
    late MagicStarterTeamController controller;
    late FakeNetworkDriver network;
    dynamic activeTeamId;

    const teamX = MagicStarterTeam(id: 1, name: 'Team X');
    const teamY = MagicStarterTeam(id: 2, name: 'Team Y');

    setUp(() {
      MagicApp.reset();
      Magic.flush();
      SessionScope.detach();
      Magic.singleton('log', () => LogManager());
      Magic.singleton('magic_starter', () => MagicStarterManager());
      Config.set('magic_starter.features.teams', true);
      Config.set('wind.colors.primary', 'indigo');

      activeTeamId = 1;
      MagicStarter.useTeamResolver(
        currentTeam: () => activeTeamId == 1 ? teamX : teamY,
        allTeams: () => const [teamX, teamY],
        onSwitch: (dynamic id) => MagicStarter.switchTeam('$id'),
      );

      Auth.fake(
        user: MagicStarterAuthUser.fromMap({
          'id': 1,
          'name': 'Ada',
          'current_team_id': 1,
        }),
      );
      SessionScope.identity = () =>
          Auth.check() ? '${Auth.id()}:${MagicStarter.currentTeamId()}' : null;
      SessionScope.attach();

      // A callback stub, not a URL map: the members/invitations answer
      // depends on WHICH team the request names, and `activeTeamId` moves
      // once the PUT below lands, exactly the way a real backend would move
      // its own current-team pointer.
      network = Http.fake((MagicRequest request) {
        if (request.method == 'PUT' && request.url == '/user/current-team') {
          activeTeamId = (request.data as Map<String, dynamic>)['team_id'];
          return Http.response({
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': activeTeamId},
          });
        }
        if (request.method == 'GET' && request.url == '/teams/1/members') {
          return Http.response({
            'data': [
              {
                'id': 10,
                'name': 'Alice X',
                'email': 'alice@x.example',
                'role': 'owner',
              },
            ],
          });
        }
        if (request.method == 'GET' && request.url == '/teams/2/members') {
          return Http.response({
            'data': [
              {
                'id': 20,
                'name': 'Bob Y',
                'email': 'bob@y.example',
                'role': 'owner',
              },
            ],
          });
        }
        // Invitations: empty for both teams, and the catch-all for anything
        // else this test does not care about.
        return Http.response({'data': []});
      });

      controller = MagicStarterTeamController.instance;
    });

    tearDown(() {
      SessionScope.detach();
      Auth.unfake();
      Http.unfake();
      controller.members.dispose();
      controller.invitations.dispose();
      controller.currentTeamId.dispose();
    });

    testWidgets(
      'reseeds the name field and reloads members for the team a switch '
      'landed on, while this view stays mounted',
      (tester) async {
        await tester.pumpWidget(wrap(const MagicStarterTeamSettingsView()));
        await tester.pumpAndSettle();

        expect(find.text('Team X'), findsOneWidget);
        expect(find.text('Alice X'), findsOneWidget);

        final switched = await controller.switchTeam(2);
        expect(switched, isTrue);

        // The fake guard's `setUser` does not bump `Auth.stateNotifier` on
        // its own (only a real `login`/`logout` does), so this drives the
        // sync a real guard would have triggered from inside `setUser`.
        SessionScope.sync();
        await tester.pumpAndSettle();

        expect(find.text('Team Y'), findsOneWidget);
        expect(find.text('Bob Y'), findsOneWidget);
        expect(find.text('Team X'), findsNothing);
        expect(find.text('Alice X'), findsNothing);
        network.assertSent(
          (r) => r.method == 'GET' && r.url == '/teams/2/members',
        );
      },
    );
  });
}
