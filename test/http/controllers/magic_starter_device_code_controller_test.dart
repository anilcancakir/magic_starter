import 'dart:async';

import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The secret half of the pair: it only travels in the poll body.
const String _deviceCode = 'dvc_Zm9yVGhlVGVzdFN1aXRlT25seQ';

/// The session token the poll finally answers with.
const String _token = '42|AbCdEfGhIjKlMnOpQrStUvWxYz0123456789abcd';

/// `POST /auth/device/code`'s answer, in the backend's shape.
MagicResponse _issued({int interval = 5, int expiresIn = 600}) {
  return Http.response({
    'device_code': _deviceCode,
    'user_code': 'BCDF-GHJK',
    'verification_uri': 'https://watchools.com/device',
    'verification_uri_complete': 'https://watchools.com/device?code=BCDFGHJK',
    'expires_in': expiresIn,
    'interval': interval,
  });
}

/// A poll that is not decided yet, or never will be: HTTP 400 `{error}`.
MagicResponse _error(String error) => Http.response({'error': error}, 400);

/// `POST /auth/device/token`'s answer for an approved code.
MagicResponse _session() {
  return Http.response({
    'data': {
      'token': _token,
      'user': {'id': 'user-ada', 'name': 'Ada', 'email': 'ada@example.com'},
    },
  });
}

/// Counts how often a sign-in navigated home.
class _CountingController extends MagicStarterDeviceCodeController {
  _CountingController({super.driver});

  int homes = 0;

  /// Makes the navigation that follows a login throw.
  bool failHome = false;

  @override
  void navigateHome() {
    homes++;
    if (failHome) throw StateError('no such route');
    super.navigateHome();
  }
}

/// Holds `Auth.login` open until [gate] completes, the way a slow user fetch
/// does.
class _HoldLogin extends MagicListener<AuthLogin> {
  _HoldLogin(this.gate);

  final Completer<void> gate;

  @override
  Future<void> handle(AuthLogin event) => gate.future;
}

/// An auth service whose guard cannot answer at all.
class _BrokenAuth extends FakeAuthManager {
  @override
  Guard guard([String? name]) => throw StateError('no guard');
}

/// A signed-in guest whose stored token never comes back from the store.
class _HangingTokenAuth extends FakeAuthManager {
  @override
  Guard guard([String? name]) => _HangingTokenGuard();
}

class _HangingTokenGuard extends Fake implements Guard {
  @override
  bool check() => true;

  @override
  Future<String?> getToken() => Completer<String?>().future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAuthManager auth;
  late FakeLogManager log;
  late FakeNetworkDriver server;

  /// The driver the controller revokes on, apart from the facade `server`.
  late FakeNetworkDriver revoker;
  late _CountingController controller;

  /// The poll answers in order, the last one repeating; the issue request
  /// answers [issue].
  void arrange({
    required List<MagicResponse> polls,
    MagicResponse? issue,
    int interval = 5,
  }) {
    int next = 0;
    server = Http.fake((MagicRequest request) {
      if (request.url == MagicStarterDeviceCodeController.issuePath) {
        return issue ?? _issued(interval: interval);
      }

      return polls[next < polls.length ? next++ : polls.length - 1];
    });
  }

  /// Answers every revoke with [answer], or throws [error].
  void arrangeRevoke({MagicResponse? answer, Object? error}) {
    revoker = FakeNetworkDriver(
      stubs: (MagicRequest request) {
        if (error != null) throw error;

        return answer ?? Http.response({'message': 'Logged out.'});
      },
    );
  }

  List<MagicRequest> revokes() => [
    for (final entry in revoker.recorded) entry.$1,
  ];

  int pollsSent() => server.recorded
      .where(
        (entry) => entry.$1.url == MagicStarterDeviceCodeController.tokenPath,
      )
      .length;

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.device_code', true);
    setUpMagicStarterForTests();
    log = Log.fake();
    auth = Auth.fake();
    arrangeRevoke();
    controller = _CountingController(driver: () => revoker);
  });

  tearDown(() {
    EventDispatcher.instance.clear();
    controller.dispose();
    Http.unfake();
    Auth.unfake();
    Log.unfake();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  group('issuing a code', () {
    testWidgets('asks for a code with the platform label and shows it', (
      tester,
    ) async {
      arrange(polls: [_error('authorization_pending')]);

      controller.start();
      await tester.pump();

      expect(controller.status, MagicStarterDeviceCodeStatus.waiting);
      expect(controller.userCode, 'BCDF-GHJK');
      expect(controller.verificationUri, 'https://watchools.com/device');
      expect(
        controller.verificationUriComplete,
        'https://watchools.com/device?code=BCDFGHJK',
      );
      expect(controller.secondsRemaining, 600);

      final request = server.recorded.first.$1;
      expect(request.url, MagicStarterDeviceCodeController.issuePath);
      expect(request.data, isA<Map<String, dynamic>>());
      final String deviceName =
          (request.data as Map<String, dynamic>)['device_name'] as String;
      expect(deviceName, isNotEmpty);
      expect(deviceName.length, lessThanOrEqualTo(60));

      // A waiting code keeps a ticker alive, which the binding refuses.
      controller.cancel();
    });

    testWidgets('a refused issue request ends in failed, not in a poll', (
      tester,
    ) async {
      arrange(polls: [_error('authorization_pending')], issue: _error('x'));

      controller.start();
      await tester.pump();

      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      expect(controller.userCode, isNull);
      await tester.pump(const Duration(seconds: 30));
      expect(pollsSent(), 0);
    });
  });

  group('polling', () {
    testWidgets('waits the interval, keeps going while pending, then signs in '
        'once through the shared sign-in path', (tester) async {
      arrange(
        polls: [
          _error('authorization_pending'),
          _error('authorization_pending'),
          _session(),
        ],
      );

      controller.start();
      await tester.pump();
      expect(pollsSent(), 0);

      await tester.pump(const Duration(seconds: 4));
      expect(pollsSent(), 0);

      await tester.pump(const Duration(seconds: 1));
      expect(pollsSent(), 1);
      await tester.pump(const Duration(seconds: 6));
      expect(pollsSent(), 2);
      expect(controller.status, MagicStarterDeviceCodeStatus.waiting);
      auth.assertLoginCount(0);

      await tester.pump(const Duration(seconds: 6));
      expect(pollsSent(), 3);
      auth.assertLoginCount(1);
      auth.assertLoggedIn();

      await tester.pump(const Duration(seconds: 60));
      expect(pollsSent(), 3);
      auth.assertLoginCount(1);
    });

    testWidgets('waits a whole interval after an answer before the next poll', (
      tester,
    ) async {
      arrange(polls: [_error('authorization_pending')]);

      controller.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(pollsSent(), 1);

      // The answer lands partway through a tick; five ticks later is less
      // than five seconds after it, which the server answers with slow_down.
      await tester.pump(const Duration(seconds: 5));
      expect(pollsSent(), 1);
      await tester.pump(const Duration(seconds: 1));
      expect(pollsSent(), 2);

      controller.cancel();
    });

    testWidgets('posts the device code and nothing else', (tester) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));

      final poll = server.recorded.last.$1;
      expect(poll.url, MagicStarterDeviceCodeController.tokenPath);
      expect(poll.data, {'device_code': _deviceCode});
    });

    testWidgets('slow_down lengthens every later wait by five seconds', (
      tester,
    ) async {
      arrange(polls: [_error('slow_down'), _error('authorization_pending')]);

      controller.start();
      await tester.pump();

      await tester.pump(const Duration(seconds: 5));
      expect(pollsSent(), 1);

      await tester.pump(const Duration(seconds: 10));
      expect(pollsSent(), 1);
      await tester.pump(const Duration(seconds: 1));
      expect(pollsSent(), 2);

      // The step is kept: the next wait is ten seconds again, not five.
      await tester.pump(const Duration(seconds: 10));
      expect(pollsSent(), 2);
      await tester.pump(const Duration(seconds: 1));
      expect(pollsSent(), 3);

      controller.cancel();
    });

    testWidgets('expired_token stops polling and waits for a new code', (
      tester,
    ) async {
      arrange(polls: [_error('expired_token')]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));

      expect(controller.status, MagicStarterDeviceCodeStatus.expired);
      expect(pollsSent(), 1);

      await tester.pump(const Duration(seconds: 120));
      expect(pollsSent(), 1);
      expect(
        server.recorded.where(
          (e) => e.$1.url == MagicStarterDeviceCodeController.issuePath,
        ),
        hasLength(1),
        reason: 'a new code is only issued when the viewer asks for one',
      );
      auth.assertLoginCount(0);
    });

    testWidgets('access_denied stops polling', (tester) async {
      arrange(polls: [_error('access_denied')]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));

      expect(controller.status, MagicStarterDeviceCodeStatus.denied);
      await tester.pump(const Duration(seconds: 120));
      expect(pollsSent(), 1);
      auth.assertLoginCount(0);
    });

    testWidgets('a transport failure keeps polling', (tester) async {
      int polls = 0;
      server = Http.fake((MagicRequest request) {
        if (request.url == MagicStarterDeviceCodeController.issuePath) {
          return _issued();
        }
        polls++;
        if (polls == 1) throw StateError('connection reset');

        return _session();
      });

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(controller.status, MagicStarterDeviceCodeStatus.waiting);

      await tester.pump(const Duration(seconds: 6));
      auth.assertLoginCount(1);
    });

    testWidgets('a session body that does not read as one ends in failed', (
      tester,
    ) async {
      arrange(
        polls: [
          Http.response({'data': <Object?>[]}),
        ],
      );

      controller.start();
      await tester.pump(const Duration(seconds: 5));

      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      auth.assertLoginCount(0);
      await tester.pump(const Duration(seconds: 60));
      expect(pollsSent(), 1);
    });

    testWidgets('a sign-in that throws past the body read ends in failed', (
      tester,
    ) async {
      MagicStarter.useUserModel(
        (Map<String, dynamic> data) => throw const FormatException('bad user'),
      );
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));

      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      expect(
        revokes(),
        hasLength(1),
        reason: 'the poll minted a token that never became a session',
      );
    });

    testWidgets('the countdown reaching zero expires the code', (tester) async {
      arrange(
        polls: [_error('authorization_pending')],
        issue: _issued(expiresIn: 12),
      );

      controller.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 7));
      expect(controller.secondsRemaining, 5);

      await tester.pump(const Duration(seconds: 5));
      expect(controller.secondsRemaining, 0);
      expect(controller.status, MagicStarterDeviceCodeStatus.expired);
    });
  });

  // The device-code route is a guest page, and the router re-runs its guest
  // redirect on every auth change: a session logged in on approval would send
  // the screen home before it could say who signed in. The opt-in state holds
  // the session until the viewer continues.
  group('with the signed-in state on', () {
    setUp(() {
      Config.set('magic_starter.features.device_code_signed_in', true);
    });

    testWidgets('an approved poll stops the loop and holds the session', (
      tester,
    ) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));

      expect(controller.status, MagicStarterDeviceCodeStatus.signedIn);
      expect(controller.signedInName, 'Ada');
      expect(controller.signedInEmail, 'ada@example.com');
      auth.assertLoginCount(0);

      await tester.pump(const Duration(seconds: 60));
      expect(pollsSent(), 1);
    });

    testWidgets('names the held account photo, and none when it has none', (
      tester,
    ) async {
      arrange(
        polls: [
          Http.response({
            'data': {
              'token': _token,
              'user': {
                'id': 'user-ada',
                'name': 'Ada',
                'profile_photo_url': 'https://example.com/ada.jpg',
              },
            },
          }),
        ],
      );

      controller.start();
      await tester.pump(const Duration(seconds: 5));

      expect(controller.signedInPhotoUrl, 'https://example.com/ada.jpg');

      arrange(polls: [_session()]);
      controller.start();
      await tester.pump(const Duration(seconds: 5));

      expect(controller.status, MagicStarterDeviceCodeStatus.signedIn);
      expect(controller.signedInPhotoUrl, isNull);
    });

    testWidgets('continuing concludes the held session once, through the '
        'shared sign-in path', (tester) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      await controller.continueSignIn();
      await controller.continueSignIn();

      auth.assertLoginCount(1);
      auth.assertLoggedIn();
      expect(controller.homes, 1);
    });

    testWidgets('cancel while the login is in flight keeps the session, goes '
        'nowhere and revokes nothing', (tester) async {
      final Completer<void> gate = Completer<void>();
      Event.listen<AuthLogin>(() => _HoldLogin(gate));
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      final Future<void> continuing = controller.continueSignIn();
      await tester.pump();
      auth.assertLoginCount(1);

      controller.cancel();
      gate.complete();
      await continuing;
      await tester.pump();

      auth.assertLoggedIn();
      expect(controller.homes, 0);
      expect(controller.status, MagicStarterDeviceCodeStatus.issuing);
      expect(revokes(), isEmpty);
    });

    testWidgets('a login that fails after cancel still revokes the held '
        'token', (tester) async {
      MagicStarter.useUserModel(
        (Map<String, dynamic> data) => throw const FormatException('bad user'),
      );
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      final Future<void> continuing = controller.continueSignIn();
      controller.cancel();
      await continuing;
      await tester.pump();

      auth.assertLoginCount(0);
      expect(controller.homes, 0);
      expect(revokes(), hasLength(1));
    });

    testWidgets('a held session that does not conclude ends in failed', (
      tester,
    ) async {
      MagicStarter.useUserModel(
        (Map<String, dynamic> data) => throw const FormatException('bad user'),
      );
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(controller.status, MagicStarterDeviceCodeStatus.signedIn);

      await controller.continueSignIn();

      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      expect(controller.signedInName, isNull);
    });

    testWidgets('a login that fails with the screen still open revokes the '
        'held token', (tester) async {
      MagicStarter.useUserModel(
        (Map<String, dynamic> data) => throw const FormatException('bad user'),
      );
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      await controller.continueSignIn();
      await tester.pump();

      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      expect(revokes(), hasLength(1));
      expect(revokes().single.headers['Authorization'], 'Bearer $_token');
    });

    testWidgets('a login that fails while the token store hangs still ends in '
        'failed', (tester) async {
      MagicStarter.useUserModel(
        (Map<String, dynamic> data) => throw const FormatException('bad user'),
      );
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      Magic.singleton('auth', _HangingTokenAuth.new);
      unawaited(controller.continueSignIn());
      await tester.pump();

      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      expect(revokes(), isEmpty);
    });

    testWidgets('a login that fails with a broken auth service lets no error '
        'escape the cleanup', (tester) async {
      MagicStarter.useUserModel(
        (Map<String, dynamic> data) => throw const FormatException('bad user'),
      );
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      Magic.singleton('auth', _BrokenAuth.new);
      await controller.continueSignIn();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      expect(revokes(), isEmpty);
    });

    testWidgets('a failure after the login opened the session revokes '
        'nothing: the token is the session', (tester) async {
      arrange(polls: [_session()]);
      controller.failHome = true;

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      await controller.continueSignIn();
      await tester.pump();

      auth.assertLoggedIn();
      expect(controller.homes, 1);
      expect(revokes(), isEmpty);
    });

    testWidgets('two continues started together conclude the session once', (
      tester,
    ) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      await Future.wait([
        controller.continueSignIn(),
        controller.continueSignIn(),
      ]);

      auth.assertLoginCount(1);
    });

    testWidgets('cancel drops the held session', (tester) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      controller.cancel();
      await controller.continueSignIn();

      auth.assertLoginCount(0);
      expect(controller.signedInName, isNull);
    });

    testWidgets('cancel while held revokes the held token once, with its own '
        'bearer', (tester) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(controller.status, MagicStarterDeviceCodeStatus.signedIn);

      controller.cancel();
      await tester.pump();

      expect(revokes(), hasLength(1));
      expect(revokes().single.url, MagicStarterDeviceCodeController.revokePath);
      expect(revokes().single.method, 'POST');
      expect(revokes().single.headers['Authorization'], 'Bearer $_token');

      controller.cancel();
      await tester.pump();
      expect(
        revokes(),
        hasLength(1),
        reason: 'the held answer is gone after the first cancel',
      );
    });

    testWidgets('a refused revoke is logged by status, never with the token', (
      tester,
    ) async {
      arrange(polls: [_session()]);
      arrangeRevoke(
        answer: Http.response({'message': 'Unauthenticated.'}, 401),
      );

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      controller.cancel();
      await tester.pump();

      expect(
        log.entries.where((e) => e.message.contains('revoked')),
        isNotEmpty,
      );
      for (final FakeLogEntry entry in log.entries) {
        expect('${entry.message} ${entry.context}', isNot(contains('AbCdEf')));
      }
    });

    testWidgets('a revoke that throws is logged by type and swallowed', (
      tester,
    ) async {
      arrange(polls: [_session()]);
      arrangeRevoke(error: StateError('connection reset'));

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      controller.cancel();
      await tester.pump();

      expect(
        log.entries.where((e) => e.message.contains('StateError')),
        isNotEmpty,
      );
    });

    testWidgets('cancel puts the status back to issuing for the next visit', (
      tester,
    ) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(controller.status, MagicStarterDeviceCodeStatus.signedIn);

      controller.cancel();

      expect(controller.status, MagicStarterDeviceCodeStatus.issuing);
      expect(controller.signedInName, isNull);
    });

    testWidgets('continuing revokes nothing: the held token is the session', (
      tester,
    ) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      await controller.continueSignIn();
      controller.cancel();
      await tester.pump();

      expect(revokes(), isEmpty);
    });

    testWidgets('a two-factor answer opens the challenge and logs nobody in', (
      tester,
    ) async {
      MagicRoute.page('/', () => const Text('home-page'));
      MagicRoute.page(
        MagicStarterConfig.twoFactorChallengeRoute(),
        () => const Text('challenge-page'),
      );
      MagicRouter.instance.setInitialLocation('/');
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: MagicRouter.instance.routerConfig),
      );
      await tester.pumpAndSettle();
      arrange(
        polls: [
          Http.response({'two_factor': true, 'two_factor_token': 'tf-token'}),
        ],
      );

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(controller.status, isNot(MagicStarterDeviceCodeStatus.signedIn));
      auth.assertLoginCount(0);
      expect(
        MagicRouter.instance.currentPath,
        MagicStarterConfig.twoFactorChallengeRoute(),
      );
      expect(
        MagicRouter.instance.queryParameter('two_factor_token'),
        'tf-token',
      );
    });
  });

  group('cancel without a held session', () {
    testWidgets('revokes nothing while waiting', (tester) async {
      arrange(polls: [_error('authorization_pending')]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      controller.cancel();
      await tester.pump();

      expect(revokes(), isEmpty);
    });

    testWidgets('revokes nothing after an approval concluded at once', (
      tester,
    ) async {
      arrange(polls: [_session()]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      auth.assertLoginCount(1);
      controller.cancel();
      await tester.pump();

      expect(revokes(), isEmpty);
    });
  });

  group('closing and renewing', () {
    testWidgets('cancel stops the loop for good', (tester) async {
      arrange(polls: [_error('authorization_pending')]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(pollsSent(), 1);

      controller.cancel();
      await tester.pump(const Duration(seconds: 60));

      expect(pollsSent(), 1);
    });

    testWidgets('dispose stops the loop', (tester) async {
      arrange(polls: [_error('authorization_pending')]);

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      controller.dispose();
      await tester.pump(const Duration(seconds: 60));

      expect(pollsSent(), 1);
    });

    // The fake records a request only once it is answered, so the polls
    // asked are counted here.
    int pollsAsked = 0;

    /// Holds every poll's answer until the returned completer is released.
    Completer<MagicResponse> holdPolls() {
      final Completer<MagicResponse> held = Completer<MagicResponse>();
      pollsAsked = 0;
      server = Http.fake((MagicRequest request) async {
        if (request.url == MagicStarterDeviceCodeController.issuePath) {
          return _issued();
        }
        pollsAsked++;

        return held.future;
      });

      return held;
    }

    testWidgets('a poll in flight at cancel signs nobody in', (tester) async {
      final Completer<MagicResponse> held = holdPolls();

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(pollsAsked, 1);

      controller.cancel();
      held.complete(_session());
      await tester.pump(const Duration(seconds: 1));

      auth.assertLoginCount(0);
    });

    // The server minted the token as it answered, and spent the code: an
    // answer dropped without a revoke leaves a live token nobody holds.
    testWidgets('an approval that lands after cancel revokes its token', (
      tester,
    ) async {
      final Completer<MagicResponse> held = holdPolls();

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      controller.cancel();
      held.complete(_session());
      await tester.pump(const Duration(seconds: 1));

      expect(revokes(), hasLength(1));
      expect(revokes().single.url, MagicStarterDeviceCodeController.revokePath);
      expect(revokes().single.headers['Authorization'], 'Bearer $_token');
    });

    testWidgets('an approval with an empty token has nothing to revoke', (
      tester,
    ) async {
      arrange(
        polls: [
          Http.response({
            'data': {
              'token': '',
              'user': {'id': 'user-ada'},
            },
          }),
        ],
      );

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 1));

      expect(controller.status, MagicStarterDeviceCodeStatus.failed);
      expect(revokes(), isEmpty);
    });

    testWidgets('an approval that lands after a new code was asked for revokes '
        'its token and leaves the new code waiting', (tester) async {
      final Completer<MagicResponse> held = holdPolls();

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      controller.start();
      await tester.pump();
      held.complete(_session());
      await tester.pump(const Duration(seconds: 1));

      expect(revokes(), hasLength(1));
      expect(controller.status, MagicStarterDeviceCodeStatus.waiting);
      auth.assertLoginCount(0);

      controller.cancel();
    });

    testWidgets('a late answer that carries no session revokes nothing', (
      tester,
    ) async {
      for (final MagicResponse answer in [
        Http.response({'two_factor': true, 'two_factor_token': 'tf-token'}),
        Http.response({
          'data': {'two_factor': true, 'two_factor_token': 'tf-token'},
        }),
        _error('authorization_pending'),
      ]) {
        final Completer<MagicResponse> held = holdPolls();

        controller.start();
        await tester.pump(const Duration(seconds: 5));
        controller.cancel();
        held.complete(answer);
        await tester.pump(const Duration(seconds: 1));

        expect(revokes(), isEmpty);
      }
    });

    testWidgets('the same held poll signs in when nothing cancels it', (
      tester,
    ) async {
      final Completer<MagicResponse> held = holdPolls();

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(pollsAsked, 1);

      held.complete(_session());
      await tester.pump(const Duration(seconds: 1));

      auth.assertLoginCount(1);
    });

    testWidgets('start again issues a fresh code and polls anew', (
      tester,
    ) async {
      arrange(
        polls: [_error('expired_token'), _error('authorization_pending')],
      );

      controller.start();
      await tester.pump(const Duration(seconds: 5));
      expect(controller.status, MagicStarterDeviceCodeStatus.expired);

      controller.start();
      await tester.pump();

      expect(controller.status, MagicStarterDeviceCodeStatus.waiting);
      expect(
        server.recorded.where(
          (e) => e.$1.url == MagicStarterDeviceCodeController.issuePath,
        ),
        hasLength(2),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(pollsSent(), 2);

      controller.cancel();
    });

    // `remaining` notifies its listeners synchronously, inside the
    // controller's own step, so a listener can end or replace the flow there.
    testWidgets('a countdown listener that cancels on the first value leaves '
        'no ticker behind', (tester) async {
      arrange(polls: [_error('authorization_pending')]);
      controller.remaining.addListener(controller.cancel);

      controller.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));

      expect(pollsSent(), 0);
      // A ticker left running fails the test as a pending timer.
    });

    testWidgets('a countdown listener that restarts on a tick never lets the '
        'old tick poll', (tester) async {
      arrange(polls: [_error('authorization_pending')], interval: 2);
      bool restarted = false;
      void restartOnce() {
        if (restarted || controller.secondsRemaining != 598) return;
        restarted = true;
        controller.start();
      }

      controller.remaining.addListener(restartOnce);

      controller.start();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(restarted, isTrue);
      await tester.pump(const Duration(seconds: 2));

      final List<Object?> sentCodes = [
        for (final entry in server.recorded)
          if (entry.$1.url == MagicStarterDeviceCodeController.tokenPath)
            (entry.$1.data as Map<String, dynamic>)['device_code'],
      ];
      expect(sentCodes, [_deviceCode]);

      controller.remaining.removeListener(restartOnce);
      controller.cancel();
    });
  });

  group('secrets', () {
    testWidgets('neither code nor token reaches a log line', (tester) async {
      arrange(
        polls: [_error('authorization_pending'), _error('mystery'), _session()],
      );

      controller.start();
      await tester.pump(const Duration(seconds: 17));

      expect(log.entries, isNotEmpty);
      for (final FakeLogEntry entry in log.entries) {
        final String line = '${entry.message} ${entry.context}';
        expect(line, isNot(contains(_deviceCode)));
        expect(line, isNot(contains('BCDF-GHJK')));
        expect(line, isNot(contains('AbCdEfGhIjKl')));
      }
    });
  });

  group('the route', () {
    RouteDefinition? deviceRoute() {
      return [
            ...MagicRouter.instance.routes,
            for (final layout in MagicRouter.instance.mergedLayouts)
              ...layout.children,
          ]
          .where(
            (route) => route.fullPath == MagicStarterConfig.deviceCodeRoute(),
          )
          .firstOrNull;
    }

    test('is absent while the feature is off', () {
      Config.set('magic_starter.features.device_code', false);

      registerMagicStarterAuthRoutes();

      expect(deviceRoute(), isNull);
      expect(MagicStarterManager().view.has('auth.device_code'), isFalse);
    });

    test('is a titled guest page while the feature is on', () {
      registerMagicStarterAuthRoutes();

      final RouteDefinition? route = deviceRoute();

      expect(route, isNotNull);
      expect(route!.routeTitle, 'magic_starter.titles.device_code');
      expect(route.middlewares, contains('guest'));
      expect(MagicStarterManager().view.has('auth.device_code'), isTrue);
    });
  });
}
