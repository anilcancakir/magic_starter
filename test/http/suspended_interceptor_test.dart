import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/support/suspension_gate.dart';

/// Real sockets to a loopback server behind magic's own `AuthInterceptor` and
/// `BearerTokenGuard`, so a refusal is judged by the credential that was sent.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  const Map<String, dynamic> refusal = <String, dynamic>{
    'code': 'account_suspended',
    'reason': 'spam',
    'message': 'Your account is suspended for sending spam.',
    'until': null,
    'appeal_url': null,
  };

  late HttpServer api;
  late FutureOr<MagicResponse> Function(HttpRequest request) answer;
  late FakeLogManager log;

  MagicResponse json(int status, Object body) =>
      MagicResponse(statusCode: status, data: body);

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Kernel.flush();
    SuspensionGate.resetForTesting();
    Config.set('magic_starter.features.suspensions', true);
    log = Log.fake();
    Vault.fake();
    Magic.singleton('auth', () => AuthManager());
    Auth.manager.forgetGuards();
    Auth.manager.extend(
      'bearer',
      (_) => BearerTokenGuard(
        userEndpoint: '/auth/user',
        userFactory: MagicStarterAuthUser.fromMap,
      ),
    );
    Config.set('auth.defaults.guard', 'bearer');
    Config.set('auth.guards', {
      'bearer': {'driver': 'bearer'},
    });

    answer = (_) => json(403, refusal);
    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((HttpRequest request) async {
      await request.drain<void>();
      final MagicResponse reply = await answer(request);
      request.response
        ..statusCode = reply.statusCode
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(reply.data));
      await request.response.close();
    });

    final driver = DioNetworkDriver(
      baseUrl: 'http://${api.address.address}:${api.port}',
      timeout: 5000,
    )..addInterceptor(AuthInterceptor());
    Magic.singleton('network', () => driver);

    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();
  });

  tearDown(() async {
    SuspensionGate.resetForTesting();
    await api.close(force: true);
    Auth.manager.forgetGuards();
    Config.set('magic_starter.features.suspensions', null);
    Config.set('auth.token.header', null);
    Vault.unfake();
    Log.unfake();
    MagicRouter.reset();
    Kernel.flush();
    MagicApp.reset();
    Magic.flush();
  });

  Future<void> signIn(int id, String token, {bool guest = false}) => Auth.login(
    <String, dynamic>{'token': token},
    MagicStarterAuthUser.fromMap(<String, dynamic>{
      'id': id,
      if (guest) 'is_guest': true,
    }),
  );

  test('an account_suspended refusal closes the gate, and the caller still '
      'gets it', () async {
    await signIn(1, 'token-1');

    final MagicResponse response = await Http.get('/recipes');

    expect(response.statusCode, 403);
    expect(response['code'], 'account_suspended');
    expect(SuspensionGate.isClosed, isTrue);
    expect(Auth.check(), isTrue);
    expect(await Auth.hasToken(), isTrue);
  });

  for (final (String what, int status, Object body) in <(String, int, Object)>[
    ('a 403 with another code', 403, {'code': 'forbidden'}),
    ('a 403 without a code', 403, {'message': 'This action is unauthorized.'}),
    ('a 403 that is no object', 403, ['account_suspended']),
    ('the code under another status', 422, refusal),
    ('a success that carries the code', 200, refusal),
  ]) {
    test('$what leaves it open', () async {
      await signIn(1, 'token-1');
      answer = (_) => json(status, body);

      await Http.get('/recipes');

      expect(SuspensionGate.isClosed, isFalse);
    });
  }

  test('a 401 leaves it open', () async {
    await signIn(1, 'token-1');
    answer = (_) => json(401, refusal);

    await Http.get('/recipes');

    expect(SuspensionGate.isClosed, isFalse);
  });

  test(
    'a refusal of a request that carried no session leaves it open',
    () async {
      await Http.get('/recipes');
      expect(SuspensionGate.isClosed, isFalse);

      await signIn(1, 'token-1');
      await Http.withoutSession.get('/recipes');
      expect(SuspensionGate.isClosed, isFalse);
    },
  );

  group('a late refusal of a session that is over leaves it open after', () {
    for (final (String what, Future<void> Function() change)
        in <(String, Future<void> Function())>[
          ('a sign-out', Auth.logout),
          ('another account signed in', () => signIn(2, 'token-2')),
          (
            'a sign-out and the same account signing in again',
            () async {
              await Auth.logout();
              await signIn(1, 'token-3');
            },
          ),
        ]) {
      test(what, () async {
        final reached = Completer<void>();
        final release = Completer<void>();
        await signIn(1, 'token-1', guest: true);
        answer = (request) async {
          if (request.uri.path != '/slow') {
            return json(200, <String, dynamic>{});
          }
          reached.complete();
          await release.future;

          return json(403, refusal);
        };

        final Future<MagicResponse> late = Http.get('/slow');
        await reached.future;
        await change();
        release.complete();

        expect((await late).statusCode, 403);
        expect(SuspensionGate.isClosed, isFalse);
      });
    }
  });

  test('the header and the scheme are the ones the app configured', () async {
    Config.set('auth.token.header', 'X-Session');
    await signIn(1, 'token-1');

    await Http.get('/recipes');

    expect(SuspensionGate.isClosed, isTrue);
  });

  test('a refusal older than the read that lifted it leaves it open', () async {
    final reached = Completer<void>();
    final release = Completer<void>();
    await signIn(1, 'token-1');
    await Http.get('/recipes');
    expect(SuspensionGate.isClosed, isTrue);

    answer = (request) async {
      if (request.uri.path == '/auth/user') {
        return json(200, <String, dynamic>{
          'data': <String, dynamic>{'id': 1},
        });
      }
      reached.complete();
      await release.future;

      return json(403, refusal);
    };
    final Future<MagicResponse> late = Http.get('/slow');
    await reached.future;

    expect(
      await SuspensionGate.checkAgain(),
      MagicStarterSuspensionCheck.lifted,
    );
    release.complete();
    await late;

    expect(SuspensionGate.isClosed, isFalse);
  });

  test('a suspended account that signs in stays signed in behind it', () async {
    await Auth.login(
      <String, dynamic>{'token': 'token-1'},
      MagicStarterAuthUser.fromMap(<String, dynamic>{
        'id': 1,
        'suspension': Map<String, dynamic>.of(refusal)..remove('code'),
      }),
    );

    expect(SuspensionGate.isClosed, isTrue);
    expect(Auth.check(), isTrue);

    await Auth.logout();
    expect(SuspensionGate.isClosed, isFalse);
  });

  test('the cached user of a restore closes it before the server answers, '
      'and only the server opens it', () async {
    Map<String, dynamic> account({required bool suspended}) =>
        <String, dynamic>{
          'id': 1,
          if (suspended) 'suspension': <String, dynamic>{'reason': 'spam'},
        };
    await signIn(1, 'token-1');
    await Http.get('/recipes');
    expect(SuspensionGate.isClosed, isTrue);

    // The cached copy was written before the suspension and has no key.
    final reached = Completer<void>();
    final release = Completer<void>();
    answer = (_) async {
      if (!reached.isCompleted) reached.complete();
      await release.future;

      return json(200, <String, dynamic>{'data': account(suspended: false)});
    };
    await Auth.restore();
    await reached.future;
    expect(SuspensionGate.isClosed, isTrue);

    release.complete();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(SuspensionGate.isClosed, isFalse);
  });

  test('nothing of the suspension, the token or the user is logged', () async {
    await signIn(1, 'token-1');
    await Http.get('/recipes');
    answer = (_) => json(500, <String, dynamic>{});
    await SuspensionGate.checkAgain();

    final String written = log.entries.map((e) => e.message).join('\n');
    expect(written, isNot(contains('sending spam')));
    expect(written, isNot(contains('token-1')));
  });
}
