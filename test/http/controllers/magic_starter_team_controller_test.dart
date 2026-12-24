import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

// ---------------------------------------------------------------------------
// Mock NetworkDriver — intercepts all Http facade calls
// ---------------------------------------------------------------------------

class MockNetworkDriver implements NetworkDriver {
  final List<RecordedCall> calls = [];
  final Map<String, MagicResponse> _stubbedResponses = {};
  MagicResponse? _defaultResponse;

  /// Stub a response for a specific URL pattern.
  void stubResponse(
    String urlPattern, {
    required int statusCode,
    dynamic data,
  }) {
    _stubbedResponses[urlPattern] = MagicResponse(
      data: data ?? {},
      statusCode: statusCode,
    );
  }

  /// Set a default response for any un-stubbed URL.
  void setDefaultResponse({required int statusCode, dynamic data}) {
    _defaultResponse = MagicResponse(data: data ?? {}, statusCode: statusCode);
  }

  MagicResponse _respond(String method, String url, {dynamic data}) {
    calls.add(RecordedCall(method: method, url: url, data: data));

    // 1. Try exact match.
    if (_stubbedResponses.containsKey(url)) {
      return _stubbedResponses[url]!;
    }

    // 2. Try prefix match (for dynamic URLs like /teams/5/members).
    for (final entry in _stubbedResponses.entries) {
      if (url.startsWith(entry.key) || url.contains(entry.key)) {
        return entry.value;
      }
    }

    // 3. Fall back to default.
    return _defaultResponse ?? MagicResponse(data: {}, statusCode: 500);
  }

  @override
  void addInterceptor(MagicNetworkInterceptor interceptor) {}

  /// GETs to these urls wait on their completer before answering, so a test
  /// can hold one read in flight while it drives something else.
  final Map<String, Completer<void>> getGates = {};

  /// The same for POSTs.
  final Map<String, Completer<void>> postGates = {};

  @override
  Future<MagicResponse> get(
    String url, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async {
    final Completer<void>? gate = getGates[url];
    if (gate != null) await gate.future;
    return _respond('GET', url);
  }

  @override
  Future<MagicResponse> post(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async {
    final Completer<void>? gate = postGates[url];
    if (gate != null) await gate.future;
    return _respond('POST', url, data: data);
  }

  @override
  Future<MagicResponse> put(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async => _respond('PUT', url, data: data);

  @override
  Future<MagicResponse> delete(
    String url, {
    Map<String, String>? headers,
  }) async => _respond('DELETE', url);

  @override
  Future<MagicResponse> index(
    String resource, {
    Map<String, dynamic>? filters,
    Map<String, String>? headers,
  }) async => _respond('INDEX', resource);

  @override
  Future<MagicResponse> show(
    String resource,
    String id, {
    Map<String, String>? headers,
  }) async => _respond('SHOW', '$resource/$id');

  @override
  Future<MagicResponse> store(
    String resource,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
  }) async => _respond('STORE', resource, data: data);

  @override
  Future<MagicResponse> update(
    String resource,
    String id,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
  }) async => _respond('UPDATE', '$resource/$id', data: data);

  @override
  Future<MagicResponse> destroy(
    String resource,
    String id, {
    Map<String, String>? headers,
  }) async => _respond('DESTROY', '$resource/$id');

  @override
  Future<MagicResponse> upload(
    String url, {
    required Map<String, dynamic> data,
    required Map<String, dynamic> files,
    Map<String, String>? headers,
  }) async => _respond('UPLOAD', url, data: data);
}

class RecordedCall {
  final String method;
  final String url;
  final dynamic data;

  const RecordedCall({required this.method, required this.url, this.data});
}

// ---------------------------------------------------------------------------
// Mock Guard — tracks Auth calls
// ---------------------------------------------------------------------------

class MockGuard implements Guard {
  Authenticatable? _user;
  bool restoreCalled = false;
  bool logoutCalled = false;

  /// Thrown by [restore] when set, the way an unreadable vault throws.
  Object? restoreError;

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async {
    _user = user;
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
    _user = null;
  }

  @override
  bool check() => _user != null;

  @override
  bool get guest => !check();

  @override
  T? user<T extends Model>() => _user as T?;

  @override
  dynamic id() => _user?.authIdentifier;

  @override
  void setUser(Authenticatable user) => _user = user;

  @override
  Future<bool> hasToken() async => true;

  @override
  Future<String?> getToken() async => 'mock-token';

  @override
  Future<bool> refreshToken() async => true;

  @override
  Future<void> restore() async {
    restoreCalled = true;
    final Object? error = restoreError;
    if (error != null) throw error;
  }

  @override
  ValueNotifier<int> get stateNotifier => ValueNotifier(0);
}

/// A [BaseGuard] with its own user endpoint, whose payload nests the user
/// under `data.user`, the shape [BaseGuard.extractUserData] reads first.
class _ShapedGuard extends BaseGuard {
  _ShapedGuard() : super(userEndpoint: '/api/me');

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async {
    setUser(user);
  }

  @override
  Future<void> logout() async {}

  @override
  Future<void> restore() async {}
}

/// A [SessionScoped] controller standing in for billing or a host screen.
class _ScopedProbe extends MagicController implements SessionScoped {
  int resets = 0;

  @override
  Future<void> resetForSession() async => resets++;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('MagicStarterTeamController', () {
    late MockNetworkDriver mockDriver;
    late MockGuard mockGuard;
    late MagicStarterTeamController controller;

    setUp(() {
      // 1. Reset IoC container.
      MagicApp.reset();
      Magic.flush();

      // 2. Bind mock network driver for Http facade.
      Magic.singleton('network', () => MockNetworkDriver());

      // 3. Bind LogManager so Log.error() works in catch blocks.
      Magic.singleton('log', () => LogManager());
      Config.set('logging', {
        'default': 'console',
        'channels': {
          'console': {'driver': 'console', 'level': 'debug'},
        },
      });

      // 4. Bind mock guard for Auth facade.
      mockGuard = MockGuard();
      Magic.singleton('auth', () => AuthManager());
      Auth.manager.forgetGuards();
      Auth.manager.extend('mock', (_) => mockGuard);
      Config.set('auth.defaults.guard', 'mock');
      Config.set('auth.guards', {
        'mock': {'driver': 'mock'},
      });

      // 5. Bind MagicStarterManager for MagicStarter facade.
      Magic.singleton('magic_starter', () => MagicStarterManager());

      // 6. Resolve mock driver.
      mockDriver = Magic.make<NetworkDriver>('network') as MockNetworkDriver;

      // 7. Create a fresh controller instance.
      controller = MagicStarterTeamController();
    });

    tearDown(() {
      controller.dispose();
      Auth.manager.forgetGuards();
    });

    // A switch answer is applied only when it is the signed-in user, so the
    // tests that apply one start from a session for user 1.
    void signIn() => mockGuard.setUser(
      MagicStarter.createUser({'id': 1, 'name': 'Ada', 'current_team_id': 5}),
    );

    test('every refused call says why, or its own sentence', () async {
      controller.currentTeamId.value = 5;

      for (final (int status, Map<String, dynamic> body, String? sentence)
          in <(int, Map<String, dynamic>, String?)>[
            (
              429,
              {'message': 'Too Many Attempts.'},
              'Too many attempts. Please wait a moment and try again.',
            ),
            (
              503,
              {'code': 'feature_switched_off', 'message': 'Back at noon.'},
              'Back at noon.',
            ),
            (500, {'message': 'Server Error'}, null),
            (409, {'message': 'It is locked.'}, 'It is locked.'),
          ]) {
        mockDriver.setDefaultResponse(statusCode: status, data: body);

        for (final (String own, Future<bool> Function() call)
            in <(String, Future<bool> Function())>[
              (
                'teams.cancel_invite_failed',
                () => controller.cancelInvitation(1),
              ),
              ('teams.create_failed', () => controller.doCreate(name: 'A')),
              ('teams.update_failed', () => controller.doUpdate(name: 'A')),
              ('teams.delete_failed', controller.deleteTeam),
              (
                'teams.invite_failed',
                () => controller.doInvite(email: 'a@b.com', role: 'member'),
              ),
              ('teams.member_remove_failed', () => controller.removeMember(1)),
              ('teams.switch_failed', () => controller.switchTeam(6)),
            ]) {
          expect(await call(), isFalse, reason: '$own $status');
          expect(
            controller.rxStatus.message,
            sentence ?? own,
            reason: '$own $status',
          );
        }
      }
    });

    // ---------------------------------------------------------------------
    // doCreate
    // ---------------------------------------------------------------------

    group('doCreate', () {
      test(
        'success — returns true, sets success, calls Auth.restore()',
        () async {
          mockDriver.stubResponse(
            '/teams',
            statusCode: 200,
            data: {
              'data': {'id': 10, 'name': 'New Team'},
            },
          );
          // doCreate switches the backend current team to the new one. No
          // `data.data` in the answer, so there is no fresh user to apply and
          // it falls back to Auth.restore().
          mockDriver.stubResponse(
            '/user/current-team',
            statusCode: 200,
            data: {},
          );

          final result = await controller.doCreate(name: 'New Team');

          expect(result, isTrue);
          expect(controller.isSuccess, isTrue);
          expect(controller.currentTeamId.value, equals(10));
          expect(mockGuard.restoreCalled, isTrue);

          // Verify POST was made to /teams.
          final postCalls = mockDriver.calls.where(
            (c) => c.method == 'POST' && c.url == '/teams',
          );
          expect(postCalls, hasLength(1));
        },
      );

      // Round 2 review: `doCreate` used to switch the backend then always
      // await `Auth.restore()`, which re-applies the CACHED user, still on
      // the OLD team, before a background sync catches up (or never does).
      // When the switch answer carries the fresh user, `doCreate` must apply
      // it the same way `switchTeam` does, with no restore in between.
      test('success with the fresh user in the switch answer leaves Auth.user '
          'on the new team without a restore', () async {
        mockDriver.stubResponse(
          '/teams',
          statusCode: 200,
          data: {
            'data': {'id': 10, 'name': 'New Team'},
          },
        );
        signIn();
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': 10},
          },
        );

        final result = await controller.doCreate(name: 'New Team');

        expect(result, isTrue);
        expect(Auth.user<Model>()?.getAttribute('current_team_id'), 10);
        expect(mockGuard.restoreCalled, isFalse);
      });

      // REPORT #14: after creating a team, the team settings view opens the
      // OLD team's settings. The settings view pre-fills its name field from
      // [activeTeamName]. The seam is the divergence between
      // [activeTeamId] (prefers the local currentTeamId notifier) and
      // [activeTeamName] (reads only the resolver, which still points at the
      // previously active team because the new team is not yet the resolver's
      // current team). After create, both getters must agree on the new team.
      test(
        'after create: activeTeamName reflects the new team, not the old one',
        () async {
          // The resolver simulates the consumer wiring: its "current team" is
          // still the OLD team (id 1) because the resolver keys off a list that
          // has not re-pointed at the freshly created team yet. The new team
          // IS present in allTeams (the user belongs to it server-side).
          const oldTeam = MagicStarterTeam(id: 1, name: 'Old Team');
          const newTeam = MagicStarterTeam(id: 10, name: 'New Team');
          MagicStarter.manager.teamResolver = MagicStarterTeamResolverConfig(
            currentTeam: () => oldTeam,
            allTeams: () => const [oldTeam, newTeam],
            onSwitch: (_) async {},
          );

          mockDriver.stubResponse(
            '/teams',
            statusCode: 200,
            data: {
              'data': {'id': 10, 'name': 'New Team'},
            },
          );
          mockDriver.stubResponse(
            '/user/current-team',
            statusCode: 200,
            data: {'data': {}},
          );

          await controller.doCreate(name: 'New Team');

          // activeTeamId already prefers the local notifier and is correct.
          expect(controller.activeTeamId, equals(10));

          // The bug: activeTeamName returns 'Old Team' because it reads only
          // the resolver's currentTeam(). It must reflect the new team so the
          // settings view opens the new team, not the old one.
          expect(controller.activeTeamName, equals('New Team'));
        },
      );

      test('an empty switch answer after create keeps the session user and '
          'falls back to Auth.restore()', () async {
        signIn();
        mockDriver.stubResponse(
          '/teams',
          statusCode: 200,
          data: {
            'data': {'id': 10, 'name': 'New Team'},
          },
        );
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {'data': <String, dynamic>{}},
        );

        final result = await controller.doCreate(name: 'New Team');

        expect(result, isTrue);
        expect(Auth.id(), 1);
        expect(mockGuard.restoreCalled, isTrue);
      });

      test('failure (422) — returns false, sets error', () async {
        mockDriver.stubResponse(
          '/teams',
          statusCode: 422,
          data: {
            'message': 'Validation failed',
            'errors': {
              'name': ['Team name is required.'],
            },
          },
        );

        final result = await controller.doCreate(name: '');

        expect(result, isFalse);
        expect(controller.isSuccess, isFalse);
      });
    });

    // ---------------------------------------------------------------------
    // doUpdate
    // ---------------------------------------------------------------------

    group('doUpdate', () {
      test('returns false when no active team', () async {
        // No team ID set.
        final result = await controller.doUpdate(name: 'Updated');

        expect(result, isFalse);
        expect(controller.isError, isTrue);
      });

      test('success — returns true, calls Auth.restore()', () async {
        controller.currentTeamId.value = 5;

        mockDriver.stubResponse(
          '/teams/5',
          statusCode: 200,
          data: {
            'data': {'id': 5, 'name': 'Updated Team'},
          },
        );

        final result = await controller.doUpdate(name: 'Updated Team');

        expect(result, isTrue);
        expect(controller.isSuccess, isTrue);
        expect(mockGuard.restoreCalled, isTrue);
      });

      test('failure — returns false, sets error', () async {
        controller.currentTeamId.value = 5;

        mockDriver.stubResponse(
          '/teams/5',
          statusCode: 422,
          data: {
            'message': 'Validation failed',
            'errors': {
              'name': ['Too short.'],
            },
          },
        );

        final result = await controller.doUpdate(name: 'A');

        expect(result, isFalse);
        expect(controller.isSuccess, isFalse);
      });
    });

    // ---------------------------------------------------------------------
    // deleteTeam
    // ---------------------------------------------------------------------

    group('deleteTeam', () {
      // A resolver that reads the current team off the signed-in user, the
      // way a host's resolver does, so a fresh user moves it.
      void useUserTeamResolver() {
        MagicStarter.useTeamResolver(
          currentTeam: () {
            final Object? id = Auth.user<Model>()?.getAttribute(
              'current_team_id',
            );
            return id == null ? null : MagicStarterTeam(id: id, name: 'T$id');
          },
          allTeams: () => const [
            MagicStarterTeam(id: 5, name: 'T5'),
            MagicStarterTeam(id: 6, name: 'T6'),
          ],
          onSwitch: (_) async {},
        );
      }

      test('returns false when no active team', () async {
        final result = await controller.deleteTeam();

        expect(result, isFalse);
        expect(controller.isError, isTrue);
        expect(mockDriver.calls, isEmpty);
      });

      test('sends DELETE to the active team', () async {
        controller.currentTeamId.value = 5;
        mockDriver.setDefaultResponse(statusCode: 200, data: {});

        await controller.deleteTeam();

        expect(
          mockDriver.calls.where(
            (c) => c.method == 'DELETE' && c.url == '/teams/5',
          ),
          hasLength(1),
        );
        // No user came back and no resolver lists a team to switch to.
        expect(mockGuard.restoreCalled, isTrue);
      });

      // The delete answer carries no user, while the server has already
      // moved current_team_id to the next team. `Auth.restore()` would put
      // the CACHED user back, still on the deleted team, so the user is read
      // back from the server and applied before deleteTeam returns.
      test('success applies the server user and lands on the team the server '
          'switched to', () async {
        signIn();
        useUserTeamResolver();
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse(
          '/teams/5',
          statusCode: 200,
          data: {'data': null, 'message': 'Team deleted.'},
        );
        mockDriver.stubResponse(
          '/auth/user',
          statusCode: 200,
          data: {
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': 6},
          },
        );

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(controller.isSuccess, isTrue);
        expect(Auth.user<Model>()?.getAttribute('current_team_id'), 6);
        expect(controller.currentTeamId.value, 6);
        expect(controller.activeTeamId, 6);
        expect(mockGuard.restoreCalled, isFalse);
        expect(
          mockDriver.calls.where(
            (c) => c.method == 'GET' && c.url == '/auth/user',
          ),
          hasLength(1),
        );
      });

      // `Auth.restore()` would put back the CACHED user, still on the deleted
      // team, and the session identity would never move. A failed read
      // switches to a remaining team instead, the personal one first.
      test('a failed user read after the delete switches to the personal '
          'team rather than restoring the cached user', () async {
        signIn();
        MagicStarter.useTeamResolver(
          currentTeam: () {
            final Object? id = Auth.user<Model>()?.getAttribute(
              'current_team_id',
            );
            return id == null ? null : MagicStarterTeam(id: id, name: 'T$id');
          },
          allTeams: () => const [
            MagicStarterTeam(id: 5, name: 'T5'),
            MagicStarterTeam(id: 6, name: 'T6'),
            MagicStarterTeam(id: 7, name: 'T7', isPersonalTeam: true),
          ],
          onSwitch: (_) async {},
        );
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse('/teams/5', statusCode: 200, data: {});
        mockDriver.stubResponse('/auth/user', statusCode: 500, data: {});
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': 7},
          },
        );

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(mockGuard.restoreCalled, isFalse);
        expect(
          mockDriver.calls
              .where((c) => c.method == 'PUT' && c.url == '/user/current-team')
              .map((c) => c.data),
          [
            {'team_id': 7},
          ],
        );
        expect(Auth.user<Model>()?.getAttribute('current_team_id'), 7);
        expect(controller.activeTeamId, 7);
      });

      // The resolver still calls the deleted team current: the switch answer
      // carried no user, so it fell back to a restore of the cached one.
      test('never ends on the deleted team when the resolver still calls it '
          'current', () async {
        signIn();
        MagicStarter.useTeamResolver(
          currentTeam: () => const MagicStarterTeam(id: 5, name: 'T5'),
          allTeams: () => const [
            MagicStarterTeam(id: 5, name: 'T5'),
            MagicStarterTeam(id: 6, name: 'T6'),
          ],
          onSwitch: (_) async {},
        );
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse('/teams/5', statusCode: 200, data: {});
        mockDriver.stubResponse('/auth/user', statusCode: 500, data: {});
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {},
        );

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(controller.currentTeamId.value, 6);
        expect(controller.activeTeamId, 6);
      });

      // The connection that lost the user read usually loses the switch too.
      // Nothing else would start a user sync then, so the restore queues one.
      test('a failed read and a failed switch hand the session to a restore '
          'so a user sync is queued', () async {
        signIn();
        useUserTeamResolver();
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse('/teams/5', statusCode: 200, data: {});
        mockDriver.stubResponse('/auth/user', statusCode: 0, data: {});
        mockDriver.stubResponse('/user/current-team', statusCode: 0, data: {});

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(mockGuard.restoreCalled, isTrue);
        expect(controller.currentTeamId.value, 6);
      });

      test('a restore that throws still leaves the deleted team', () async {
        signIn();
        useUserTeamResolver();
        mockGuard.restoreError = StateError('vault unreadable');
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse('/teams/5', statusCode: 200, data: {});
        mockDriver.stubResponse('/auth/user', statusCode: 0, data: {});
        mockDriver.stubResponse('/user/current-team', statusCode: 0, data: {});

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(controller.activeTeamId, 6);
      });

      // A BaseGuard names its own user endpoint and payload shape; the read
      // after the delete has to follow both, as the guard's own sync does.
      test('the user read follows a BaseGuard endpoint and payload '
          'shape', () async {
        final _ShapedGuard shaped = _ShapedGuard();
        Auth.manager.forgetGuards();
        Auth.manager.extend('mock', (_) => shaped);
        shaped.setUser(
          MagicStarter.createUser({
            'id': 1,
            'name': 'Ada',
            'current_team_id': 5,
          }),
        );
        useUserTeamResolver();
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse('/teams/5', statusCode: 200, data: {});
        mockDriver.stubResponse(
          '/api/me',
          statusCode: 200,
          data: {
            'data': {
              'user': {'id': 1, 'name': 'Ada', 'current_team_id': 6},
            },
          },
        );

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(Auth.user<Model>()?.getAttribute('current_team_id'), 6);
        expect(controller.activeTeamId, 6);
        expect(
          mockDriver.calls.where((c) => c.method == 'GET').map((c) => c.url),
          ['/api/me'],
        );
        expect(mockDriver.calls.where((c) => c.method == 'PUT'), isEmpty);
      });

      test('a user read that names another account is not applied', () async {
        signIn();
        useUserTeamResolver();
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse('/teams/5', statusCode: 200, data: {});
        mockDriver.stubResponse(
          '/auth/user',
          statusCode: 200,
          data: {
            'data': {'id': 2, 'name': 'Grace', 'current_team_id': 6},
          },
        );
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': 6},
          },
        );

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(Auth.id(), 1);
        expect(controller.activeTeamId, 6);
        expect(mockDriver.calls.where((c) => c.method == 'PUT'), hasLength(1));
      });

      // The team is gone on the server once the DELETE succeeds, so a
      // failure while settling the session afterwards is logged, not
      // reported as a failed delete with the card still up.
      test('a throw after a successful delete still reports the delete and '
          'leaves the deleted team', () async {
        signIn();
        MagicStarter.useTeamResolver(
          currentTeam: () => throw StateError('resolver broke'),
          allTeams: () => throw StateError('resolver broke'),
          onSwitch: (_) async {},
        );
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse('/teams/5', statusCode: 200, data: {});
        mockDriver.stubResponse('/auth/user', statusCode: 500, data: {});

        final result = await controller.deleteTeam();

        expect(result, isTrue);
        expect(controller.isSuccess, isTrue);
        expect(controller.currentTeamId.value, isNot(5));
      });

      test(
        'a 422 on team returns false and surfaces the server message',
        () async {
          controller.currentTeamId.value = 5;
          mockDriver.stubResponse(
            '/teams/5',
            statusCode: 422,
            data: {
              'message': 'You may not delete your personal team.',
              'errors': {
                'team': ['You may not delete your personal team.'],
              },
            },
          );

          final result = await controller.deleteTeam();

          expect(result, isFalse);
          expect(controller.isError, isTrue);
          expect(
            controller.getError('team'),
            'You may not delete your personal team.',
          );
          expect(
            controller.rxStatus.message,
            'You may not delete your personal team.',
          );
          expect(controller.currentTeamId.value, 5);
          expect(mockDriver.calls.where((c) => c.url == '/auth/user'), isEmpty);
        },
      );
    });

    // ---------------------------------------------------------------------
    // doInvite
    // ---------------------------------------------------------------------

    group('doInvite', () {
      test('returns false when no active team', () async {
        final result = await controller.doInvite(
          email: 'user@example.com',
          role: 'member',
        );

        expect(result, isFalse);
        expect(controller.isError, isTrue);
      });

      test('success — returns true', () async {
        controller.currentTeamId.value = 5;

        // Stub both invitations POST and the subsequent
        // loadMembersAndInvitations GET calls.
        mockDriver.setDefaultResponse(statusCode: 200, data: {'data': []});

        final result = await controller.doInvite(
          email: 'new@example.com',
          role: 'editor',
        );

        expect(result, isTrue);

        // Verify POST was made to /teams/5/invitations.
        final postCalls = mockDriver.calls.where(
          (c) => c.method == 'POST' && c.url == '/teams/5/invitations',
        );
        expect(postCalls, hasLength(1));
      });

      test('failure — returns false', () async {
        controller.currentTeamId.value = 5;

        mockDriver.stubResponse(
          '/teams/5/invitations',
          statusCode: 422,
          data: {
            'message': 'Already invited',
            'errors': {
              'email': ['User already invited.'],
            },
          },
        );

        final result = await controller.doInvite(
          email: 'existing@example.com',
          role: 'member',
        );

        expect(result, isFalse);
      });
    });

    // ---------------------------------------------------------------------
    // removeMember
    // ---------------------------------------------------------------------

    group('removeMember', () {
      test('returns false when no active team', () async {
        final result = await controller.removeMember(42);

        expect(result, isFalse);
      });

      test('success — removes member from list, returns true', () async {
        controller.currentTeamId.value = 5;
        controller.members.value = [
          {'id': 1, 'name': 'Alice'},
          {'id': 2, 'name': 'Bob'},
        ];

        mockDriver.setDefaultResponse(statusCode: 200, data: {});

        final result = await controller.removeMember(1);

        expect(result, isTrue);
        expect(controller.members.value, hasLength(1));
        expect(controller.members.value.first['name'], equals('Bob'));
      });
    });

    // ---------------------------------------------------------------------
    // switchTeam
    // ---------------------------------------------------------------------

    group('switchTeam', () {
      test('success — sets currentTeamId and calls Auth.restore()', () async {
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {},
        );

        final result = await controller.switchTeam(7);

        expect(result, isTrue);
        expect(controller.currentTeamId.value, equals(7));
        expect(mockGuard.restoreCalled, isTrue);
        expect(controller.isSuccess, isTrue);
      });

      test(
        'success with the fresh user in the body applies it before returning',
        () async {
          // The switch answer already carries the user on the new team. Waiting
          // on Auth.restore() instead would re-apply the CACHED user (still on
          // the old team) and leave the tenant change to a background sync.
          signIn();
          mockDriver.stubResponse(
            '/user/current-team',
            statusCode: 200,
            data: {
              'data': {'id': 1, 'name': 'Ada', 'current_team_id': 7},
            },
          );

          final result = await controller.switchTeam(7);

          expect(result, isTrue);
          expect(Auth.user<Model>()?.getAttribute('current_team_id'), 7);
          expect(mockGuard.restoreCalled, isFalse);
        },
      );

      // A switch no longer dispatches AuthRestored at all: that dispatch used
      // to drive `_ReloadOnAuthRestored`'s `Magic.reload()`, which remounted
      // the whole app on every switch and cost a live check on iOS a "switched
      // team" toast that a push deeplink had just shown. `guard.setUser`
      // still bumps `Auth.stateNotifier` synchronously, and an app that calls
      // `SessionScope.attach()` resets its team screens off that bump
      // instead, with no remount.
      test('success with the fresh user in the body does NOT dispatch '
          'AuthRestored, and still flips Auth.user to the new team', () async {
        signIn();
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': 7},
          },
        );

        final restoredEvents = <AuthRestored>[];
        final remove = Event.listenAny((event) {
          if (event is AuthRestored) restoredEvents.add(event);
        });
        addTearDown(remove);

        final result = await controller.switchTeam(7);

        expect(result, isTrue);
        expect(restoredEvents, isEmpty);
        expect(Auth.user<Model>()?.getAttribute('current_team_id'), 7);
      });

      // `data` is only applied when it is the signed-in user: an empty map or
      // a team record would otherwise become a user with no id, cached, and
      // the session identity would read `null:<team>`.
      for (final MapEntry<String, Map<String, dynamic>> reply
          in <String, Map<String, dynamic>>{
            'an empty data map': {'data': <String, dynamic>{}},
            'a team record': {
              'data': {'id': 7, 'name': 'Walk Team'},
            },
            'another user': {
              'data': {'id': 2, 'name': 'Grace', 'current_team_id': 7},
            },
          }.entries) {
        test('a switch answer carrying ${reply.key} keeps the session user '
            'and falls back to Auth.restore()', () async {
          signIn();
          mockDriver.stubResponse(
            '/user/current-team',
            statusCode: 200,
            data: reply.value,
          );

          final result = await controller.switchTeam(7);

          expect(result, isTrue);
          expect(Auth.id(), 1);
          expect(Auth.user<Model>()?.getAttribute('current_team_id'), 5);
          expect(mockGuard.restoreCalled, isTrue);
        });
      }

      test('failure — returns false, does not change currentTeamId', () async {
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 422,
          data: {'message': 'Invalid team'},
        );

        final result = await controller.switchTeam(999);

        expect(result, isFalse);
        expect(controller.currentTeamId.value, isNot(equals(999)));
      });
    });

    // ---------------------------------------------------------------------
    // doAcceptInvitation
    // ---------------------------------------------------------------------

    group('doAcceptInvitation', () {
      test('success — returns true, calls Auth.restore()', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 200,
          data: {},
        );

        final result = await controller.doAcceptInvitation(token: 'abc123');

        expect(result, isTrue);
        expect(controller.isSuccess, isTrue);
        expect(mockGuard.restoreCalled, isTrue);
      });

      test('failure — returns false', () async {
        mockDriver.stubResponse(
          '/invitations/expired/accept',
          statusCode: 422,
          data: {'message': 'Invitation expired'},
        );

        final result = await controller.doAcceptInvitation(token: 'expired');

        expect(result, isFalse);
        expect(controller.isSuccess, isFalse);
      });

      test('posts no body until the mismatch is confirmed', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 200,
          data: {},
        );

        await controller.doAcceptInvitation(token: 'abc123');
        await controller.doAcceptInvitation(
          token: 'abc123',
          confirmEmailMismatch: true,
        );

        final posts = mockDriver.calls
            .where((c) => c.method == 'POST')
            .toList();
        expect(posts, hasLength(2));
        expect(posts.first.data, isNull);
        expect(posts.last.data, {'confirm_email_mismatch': true});
      });

      test('success drops an intended url that points back at the '
          'invitation', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 200,
          data: {
            'data': {'team_id': 7},
            'message': 'Joined',
          },
        );
        MagicRouter.instance.setIntendedUrl('/invitations/abc123/accept');

        await controller.doAcceptInvitation(token: 'abc123');

        expect(MagicRouter.instance.pullIntendedUrl(), isNull);
      });

      test('success keeps an intended url that points elsewhere', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 200,
          data: {},
        );
        MagicRouter.instance.setIntendedUrl('/monitors/42');

        await controller.doAcceptInvitation(token: 'abc123');

        expect(MagicRouter.instance.pullIntendedUrl(), '/monitors/42');
      });

      test('409 email_mismatch asks for confirmation, not an error', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 409,
          data: {
            'code': 'email_mismatch',
            'requires_confirmation': true,
            'masked_email': 'a***@example.com',
            'message': 'This invitation was sent to another address.',
          },
        );

        final result = await controller.doAcceptInvitation(token: 'abc123');

        expect(result, isFalse);
        expect(
          controller.invitationIssue,
          MagicStarterInvitationIssue.emailMismatch,
        );
        expect(controller.invitationMaskedEmail, 'a***@example.com');
        expect(controller.isError, isFalse);
        expect(mockGuard.restoreCalled, isFalse);
      });

      test('403 wrong_email surfaces the server message', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 403,
          data: {
            'code': 'wrong_email',
            'message': 'Sign in with the invited address.',
          },
        );

        final result = await controller.doAcceptInvitation(
          token: 'abc123',
          confirmEmailMismatch: true,
        );

        expect(result, isFalse);
        expect(
          controller.invitationIssue,
          MagicStarterInvitationIssue.wrongEmail,
        );
        expect(controller.isError, isTrue);
        expect(
          controller.rxStatus.message,
          'Sign in with the invited address.',
        );
      });

      test("403 wrong_email with the framework's own sentence shows the "
          'translated one', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 403,
          data: {
            'code': 'wrong_email',
            'message': 'This action is unauthorized.',
          },
        );

        await controller.doAcceptInvitation(
          token: 'abc123',
          confirmEmailMismatch: true,
        );

        expect(
          controller.rxStatus.message,
          trans('teams.invitation_wrong_email'),
        );
      });

      test('410 marks the invitation expired', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 410,
          data: {'code': 'expired', 'message': 'Expired'},
        );

        final result = await controller.doAcceptInvitation(token: 'abc123');

        expect(result, isFalse);
        expect(controller.invitationIssue, MagicStarterInvitationIssue.expired);
        expect(controller.isError, isTrue);
      });

      test('404 marks the invitation not found', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 404,
          data: {'message': 'Not Found'},
        );

        final result = await controller.doAcceptInvitation(token: 'abc123');

        expect(result, isFalse);
        expect(
          controller.invitationIssue,
          MagicStarterInvitationIssue.notFound,
        );
      });

      test('a retry after a 409 clears the mismatch on success', () async {
        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 409,
          data: {
            'code': 'email_mismatch',
            'requires_confirmation': true,
            'masked_email': 'a***@example.com',
          },
        );
        await controller.doAcceptInvitation(token: 'abc123');

        mockDriver.stubResponse(
          '/invitations/abc123/accept',
          statusCode: 200,
          data: {},
        );
        final result = await controller.doAcceptInvitation(
          token: 'abc123',
          confirmEmailMismatch: true,
        );

        expect(result, isTrue);
        expect(controller.invitationIssue, isNull);
      });
    });

    // ---------------------------------------------------------------------
    // fetchInvitationPreview
    // ---------------------------------------------------------------------

    group('fetchInvitationPreview', () {
      test('200 exposes the team, inviter and invited email', () async {
        mockDriver.stubResponse(
          '/invitations/abc123',
          statusCode: 200,
          data: {
            'data': {
              'team': {'name': 'Acme'},
              'inviter': {'name': 'Ada'},
              'email': 'grace@example.com',
              'role': 'admin',
              'expires_at': '2026-12-11T00:00:00Z',
            },
          },
        );

        await controller.fetchInvitationPreview('abc123');

        final preview = controller.invitationPreview;
        expect(preview, isNotNull);
        expect(preview!.teamName, 'Acme');
        expect(preview.inviterName, 'Ada');
        expect(preview.email, 'grace@example.com');
        expect(preview.role, 'admin');
        expect(controller.invitationIssue, isNull);
        expect(controller.isError, isFalse);
        expect(mockDriver.calls.map((c) => '${c.method} ${c.url}'), [
          'GET /invitations/abc123',
        ]);
      });

      test('200 without an inviter leaves the inviter null', () async {
        mockDriver.stubResponse(
          '/invitations/abc123',
          statusCode: 200,
          data: {
            'data': {
              'team': {'name': 'Acme'},
              'inviter': null,
              'email': 'grace@example.com',
              'role': 'member',
              'expires_at': null,
            },
          },
        );

        await controller.fetchInvitationPreview('abc123');

        expect(controller.invitationPreview?.inviterName, isNull);
      });

      test('404 marks the invitation not found', () async {
        mockDriver.stubResponse(
          '/invitations/abc123',
          statusCode: 404,
          data: {'message': 'Not Found'},
        );

        await controller.fetchInvitationPreview('abc123');

        expect(controller.invitationPreview, isNull);
        expect(
          controller.invitationIssue,
          MagicStarterInvitationIssue.notFound,
        );
        expect(controller.isError, isTrue);
      });

      test('410 marks the invitation expired', () async {
        mockDriver.stubResponse(
          '/invitations/abc123',
          statusCode: 410,
          data: {'code': 'expired', 'message': 'Expired'},
        );

        await controller.fetchInvitationPreview('abc123');

        expect(controller.invitationPreview, isNull);
        expect(controller.invitationIssue, MagicStarterInvitationIssue.expired);
      });

      for (final (String name, int statusCode) in <(String, int)>[
        ('preview', 200),
        ('refusal', 404),
      ]) {
        test("a late $name of an earlier invitation is dropped", () async {
          Map<String, dynamic> invitationTo(String team) => {
            'data': {
              'team': {'name': team},
              'inviter': null,
              'email': 'grace@example.com',
              'role': 'member',
              'expires_at': null,
            },
          };
          final Completer<void> gate = Completer<void>();
          mockDriver.getGates['/invitations/first'] = gate;
          mockDriver.stubResponse(
            '/invitations/first',
            statusCode: statusCode,
            data: invitationTo('First'),
          );
          mockDriver.stubResponse(
            '/invitations/second',
            statusCode: 200,
            data: invitationTo('Second'),
          );

          final Future<void> late = controller.fetchInvitationPreview('first');
          await controller.fetchInvitationPreview('second');
          gate.complete();
          await late;

          // The page of the second one accepts the second one.
          expect(controller.invitationPreview?.teamName, 'Second');
          expect(controller.invitationIssue, isNull);
          expect(controller.isError, isFalse);
        });
      }

      for (final (String name, int statusCode, Map<String, dynamic> data)
          in <(String, int, Map<String, dynamic>)>[
            ('dead invitation', 404, <String, dynamic>{}),
            (
              'email mismatch',
              409,
              <String, dynamic>{
                'code': 'email_mismatch',
                'masked_email': 'a***@example.com',
              },
            ),
            ('server error', 500, <String, dynamic>{}),
          ]) {
        test('a late refused accept ($name) stays off the invitation opened '
            'since', () async {
          final Completer<void> gate = Completer<void>();
          mockDriver.postGates['/invitations/first/accept'] = gate;
          mockDriver.stubResponse(
            '/invitations/first/accept',
            statusCode: statusCode,
            data: data,
          );
          mockDriver.stubResponse(
            '/invitations/second',
            statusCode: 200,
            data: {
              'data': {
                'team': {'name': 'Second'},
                'inviter': null,
                'email': 'grace@example.com',
                'role': 'member',
                'expires_at': null,
              },
            },
          );

          final Future<bool> late = controller.doAcceptInvitation(
            token: 'first',
          );
          await controller.fetchInvitationPreview('second');
          gate.complete();

          expect(await late, isFalse);
          expect(controller.invitationPreview?.teamName, 'Second');
          expect(controller.invitationIssue, isNull);
          expect(controller.invitationMaskedEmail, isNull);
          expect(controller.isError, isFalse);
          expect(controller.isSubmitting, isFalse);
        });
      }

      test('another failure is an error without an issue', () async {
        mockDriver.stubResponse(
          '/invitations/abc123',
          statusCode: 500,
          data: {},
        );

        await controller.fetchInvitationPreview('abc123');

        expect(controller.invitationPreview, isNull);
        expect(controller.invitationIssue, isNull);
        expect(controller.isError, isTrue);
      });
    });

    // ---------------------------------------------------------------------
    // useAnotherAccount
    // ---------------------------------------------------------------------

    group('useAnotherAccount', () {
      test('signs the current account out', () async {
        signIn();

        await controller.useAnotherAccount('abc123');

        expect(mockGuard.logoutCalled, isTrue);
      });
    });

    // ---------------------------------------------------------------------
    // cancelInvitation
    // ---------------------------------------------------------------------

    group('cancelInvitation', () {
      test('returns false when no active team', () async {
        final result = await controller.cancelInvitation(10);

        expect(result, isFalse);
      });

      test('success — removes invitation from list, returns true', () async {
        controller.currentTeamId.value = 5;
        controller.invitations.value = [
          {'id': 10, 'email': 'a@b.com'},
          {'id': 20, 'email': 'c@d.com'},
        ];

        mockDriver.setDefaultResponse(statusCode: 200, data: {});

        final result = await controller.cancelInvitation(10);

        expect(result, isTrue);
        expect(controller.invitations.value, hasLength(1));
        expect(controller.invitations.value.first['email'], equals('c@d.com'));
      });
    });

    // ---------------------------------------------------------------------
    // loadMembersAndInvitations
    // ---------------------------------------------------------------------

    group('loadMembersAndInvitations', () {
      test('populates members and invitations on success', () async {
        controller.currentTeamId.value = 5;

        mockDriver.stubResponse(
          '/teams/5/members',
          statusCode: 200,
          data: {
            'data': [
              {'id': 1, 'name': 'Alice'},
              {'id': 2, 'name': 'Bob'},
            ],
          },
        );
        mockDriver.stubResponse(
          '/teams/5/invitations',
          statusCode: 200,
          data: {
            'data': [
              {'id': 10, 'email': 'pending@example.com'},
            ],
          },
        );

        await controller.loadMembersAndInvitations();

        expect(controller.members.value, hasLength(2));
        expect(controller.invitations.value, hasLength(1));
        expect(controller.isSuccess, isTrue);
      });

      test('records the team the members were loaded for, and a session '
          'reset forgets it', () async {
        controller.currentTeamId.value = 5;
        mockDriver.setDefaultResponse(
          statusCode: 200,
          data: {
            'data': [
              {'id': 1, 'name': 'Alice'},
            ],
          },
        );

        await controller.loadMembersAndInvitations();
        expect(controller.membersTeamId, 5);

        await controller.resetForSession();
        expect(controller.membersTeamId, isNull);
      });

      test('does nothing when no active team', () async {
        await controller.loadMembersAndInvitations();

        expect(controller.members.value, isEmpty);
        expect(controller.invitations.value, isEmpty);
      });

      test('a switch in an app that never attached SessionScope still clears the previous team\'s members', () async {
        expect(SessionScope.isAttached, isFalse);
        controller.members.value = [
          {'id': 1, 'name': 'Alice'},
        ];
        signIn();
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': 7},
          },
        );

        await controller.switchTeam(7);

        expect(controller.members.value, isEmpty);
      });

      // Billing is the scoped controller the starter ships besides this one;
      // it is registered with `Magic.put`, the same way the probe is, and so
      // are a host's own team-scoped controllers.
      test('a switch in an app that never attached SessionScope resets every scoped controller Magic holds', () async {
        expect(SessionScope.isAttached, isFalse);
        final _ScopedProbe probe = Magic.put(_ScopedProbe());
        signIn();
        mockDriver.stubResponse(
          '/user/current-team',
          statusCode: 200,
          data: {
            'data': {'id': 1, 'name': 'Ada', 'current_team_id': 7},
          },
        );

        await controller.switchTeam(7);

        expect(probe.resets, 1);
      });

      test('a read for the previous team that lands after a session reset publishes nothing', () async {
        controller.currentTeamId.value = 5;
        mockDriver.stubResponse(
          '/teams/5/members',
          statusCode: 200,
          data: {
            'data': [
              {'id': 1, 'name': 'Alice'},
            ],
          },
        );
        mockDriver.stubResponse(
          '/teams/5/invitations',
          statusCode: 200,
          data: {'data': <dynamic>[]},
        );
        final Completer<void> gate = Completer<void>();
        mockDriver.getGates['/teams/5/members'] = gate;

        // Team 5's read is in flight when the session moves: its members
        // must not land on the next team's screen, where a removal would
        // send DELETE /teams/<next>/members/<id>.
        final Future<void> pending = controller.loadMembersAndInvitations();
        await controller.resetForSession();
        gate.complete();
        await pending;

        expect(controller.members.value, isEmpty);
      });

      test('a session reset with a settings screen mounted reads the new team even while the old read is in flight', () async {
        MagicStarter.useTeamResolver(
          currentTeam: () => const MagicStarterTeam(id: 6, name: 'Team Y'),
          allTeams: () => const [MagicStarterTeam(id: 6, name: 'Team Y')],
          onSwitch: (_) async {},
        );
        controller.currentTeamId.value = 5;
        controller.settingsViewMountCount = 1;
        mockDriver.setDefaultResponse(
          statusCode: 200,
          data: {'data': <dynamic>[]},
        );
        final Completer<void> gate = Completer<void>();
        mockDriver.getGates['/teams/5/members'] = gate;

        final Future<void> pending = controller.loadMembersAndInvitations();
        await controller.resetForSession();
        gate.complete();
        await pending;

        expect(
          mockDriver.calls.where((c) => c.url == '/teams/6/members'),
          hasLength(1),
        );
      });
    });

    // ---------------------------------------------------------------------
    // Concurrent submission guard
    // ---------------------------------------------------------------------

    group('submission guard', () {
      test('prevents double submission on doCreate', () async {
        controller.currentTeamId.value = 5;
        mockDriver.setDefaultResponse(
          statusCode: 200,
          data: {
            'data': {'id': 10},
          },
        );

        final future1 = controller.doCreate(name: 'Team A');
        final future2 = controller.doCreate(name: 'Team B');

        await Future.wait([future1, future2]);

        // Only one POST should have been made.
        final postCalls = mockDriver.calls.where((c) => c.method == 'POST');
        expect(postCalls, hasLength(1));
      });
    });
  });
}
