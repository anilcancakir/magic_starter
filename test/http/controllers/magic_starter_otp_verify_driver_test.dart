import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Records the requests the `Http` driver's interceptors see.
class _SeenByFacade extends MagicNetworkInterceptor {
  final List<MagicRequest> requests = [];

  @override
  dynamic onRequest(MagicRequest request) {
    requests.add(request);

    return request;
  }
}

/// Counts the refreshes asked of the session.
class _CountingGuard extends BearerTokenGuard {
  _CountingGuard(this.onRefresh)
    : super(
        userEndpoint: '/auth/user',
        userFactory: MagicStarterAuthUser.fromMap,
      );

  final void Function() onRefresh;

  @override
  Future<bool> refreshToken() {
    onRefresh();

    return super.refreshToken();
  }
}

/// A driver of an app's own, which implements [NetworkDriver] alone and so
/// cannot leave a session out of a request.
class _PlainDriver implements NetworkDriver {
  final List<String> posts = [];

  @override
  Future<MagicResponse> post(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async {
    posts.add(url);

    return MagicResponse(
      statusCode: 401,
      data: <String, dynamic>{'message': 'Refused by the app driver.'},
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Real sockets to a loopback server behind magic's own `AuthInterceptor` and
/// `BearerTokenGuard`, so this file never initialises the test binding: its
/// `HttpClient` override answers every request with a canned 400.
void main() {
  late HttpServer api;
  late List<HttpHeaders> received;
  late DioNetworkDriver facade;
  late _SeenByFacade seen;
  late FakeVaultService vault;
  late int refreshes;
  late int status;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    setUpMagicStarterForTests();
    Log.fake();
    vault = Vault.fake();
    Magic.singleton('auth', () => AuthManager());
    Auth.manager.forgetGuards();
    refreshes = 0;
    Auth.manager.extend('bearer', (_) => _CountingGuard(() => refreshes++));
    Config.set('auth.defaults.guard', 'bearer');
    Config.set('auth.guards', {
      'bearer': {'driver': 'bearer'},
    });

    received = [];
    status = 401;
    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((HttpRequest request) async {
      received.add(request.headers);
      await utf8.decoder.bind(request).join();
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'message': 'The code is invalid.'}));
      await request.response.close();
    });

    facade = DioNetworkDriver(
      baseUrl: 'http://${api.address.address}:${api.port}',
      timeout: 5000,
    );
    seen = _SeenByFacade();
    facade
      ..addInterceptor(AuthInterceptor())
      ..addInterceptor(LocalizationInterceptor())
      ..addInterceptor(seen);
    Magic.singleton('network', () => facade);
  });

  tearDown(() async {
    await api.close(force: true);
    Vault.unfake();
    Log.unfake();
    MagicApp.reset();
    Magic.flush();
  });

  Future<void> signInAsGuest() => Auth.login({
    'token': 'guest-token',
  }, MagicStarterAuthUser.fromMap({'id': 7, 'is_guest': true}));

  MagicStarterOtpController newController() {
    final MagicStarterOtpController controller = MagicStarterOtpController();
    addTearDown(controller.dispose);

    return controller;
  }

  Future<void> verify(MagicStarterOtpController controller) =>
      controller.verifyOtp(email: 'ayse@example.com', code: '000000');

  /// A wrong code over a held session: the app's interceptor saw it marked, no
  /// credential went on the wire, the 401 asked for no refresh, and nothing was
  /// written to the vault after [vaultMark].
  Future<void> expectSessionLeftAlone(int vaultMark) async {
    expect(seen.requests.map((r) => (r.url, r.withoutSession)), [
      ('/auth/otp/verify', true),
    ]);
    expect(received, hasLength(1));
    expect(received.single.value('authorization'), isNull);
    expect(received.single.value('accept-language'), isNotNull);
    expect(await Auth.getToken(), 'guest-token');
    expect(refreshes, 0);
    expect(
      vault.recorded.skip(vaultMark).where((o) => o.operation != 'get'),
      isEmpty,
    );
  }

  test('a wrong code does not sign a guest out', () async {
    await signInAsGuest();
    final MagicStarterOtpController controller = newController();
    final int vaultMark = vault.recorded.length;

    await verify(controller);

    expect(Auth.check(), isTrue);
    expect(Auth.id(), 7);
    expect(controller.lastFailure, MagicStarterOtpFailure.invalidCode);
    expect(controller.rxStatus.message, 'The code is invalid.');
    await expectSessionLeftAlone(vaultMark);
  });

  test('a wrong code keeps a session whose user never loaded', () async {
    // A start with the API down and no cached user holds the token alone.
    await signInAsGuest();
    await Vault.delete('auth_user');
    Auth.manager.forgetGuards();
    status = 503;
    await Auth.restore();
    expect(Auth.check(), isFalse);
    received.clear();
    seen.requests.clear();
    status = 401;
    final MagicStarterOtpController controller = newController();
    final int vaultMark = vault.recorded.length;

    await verify(controller);

    expect(controller.lastFailure, MagicStarterOtpFailure.invalidCode);
    expect(controller.rxStatus.message, 'The code is invalid.');
    await expectSessionLeftAlone(vaultMark);
  });

  test('a driver that cannot leave a session out gets a plain post', () async {
    await signInAsGuest();
    final _PlainDriver plain = _PlainDriver();
    Magic.singleton('network', () => plain);
    final MagicStarterOtpController controller = newController();

    await verify(controller);

    expect(plain.posts, ['/auth/otp/verify']);
    expect(controller.rxStatus.message, 'Refused by the app driver.');
  });

  test('a guest verifies through the adapter the app configured', () async {
    // What certificate pinning sets: the client the app's adapter connects
    // with. Dio is not a direct dependency, so its adapter type stays unnamed.
    int clients = 0;
    facade.configureDriver((dio) {
      final dynamic adapter = dio.httpClientAdapter;
      adapter.createHttpClient = () {
        clients++;

        return HttpClient();
      };
    });
    await signInAsGuest();
    final MagicStarterOtpController controller = newController();

    await verify(controller);

    expect(clients, 1);
    expect(controller.lastFailure, MagicStarterOtpFailure.invalidCode);
  });

  test('a guest claim goes out through the adapter the app configured, which '
      'stays open', () async {
    int clients = 0;
    facade.configureDriver((dio) {
      final dynamic adapter = dio.httpClientAdapter;
      adapter.createHttpClient = () {
        clients++;

        return HttpClient();
      };
    });
    await Vault.put(MagicStarterGuestClaim.tokenKey, 'guest-token');
    await Vault.put(MagicStarterGuestClaim.userKey, '7');
    await Auth.login({
      'token': 'account-token',
    }, MagicStarterAuthUser.fromMap({'id': 8, 'is_guest': false}));

    await MagicStarterGuestClaim().claimIfPending();

    expect(clients, 1);
    expect(received.single.value('authorization'), 'Bearer account-token');
    // A 401 on the claim is no word on the account's session.
    expect(Auth.check(), isTrue);

    // The claim's bare driver borrowed the adapter: it still serves the facade
    // driver.
    final MagicResponse later = await facade.get('/auth/user');

    expect(later.statusCode, 401);
    expect(clients, 1);
  });
}
