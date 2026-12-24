import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Real sockets to a loopback server behind magic's own `AuthInterceptor` and
/// `BearerTokenGuard`, so this file never initialises the test binding: its
/// `HttpClient` override answers every request with a canned 400.
void main() {
  late HttpServer api;
  late List<HttpHeaders> received;
  late DioNetworkDriver facade;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    setUpMagicStarterForTests();
    Log.fake();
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

    received = [];
    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((HttpRequest request) async {
      received.add(request.headers);
      await utf8.decoder.bind(request).join();
      request.response
        ..statusCode = 401
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'message': 'The code is invalid.'}));
      await request.response.close();
    });

    facade = DioNetworkDriver(
      baseUrl: 'http://${api.address.address}:${api.port}',
      timeout: 5000,
    );
    facade.addInterceptor(AuthInterceptor());
    Magic.singleton('network', () => facade);
  });

  tearDown(() async {
    await api.close(force: true);
    Vault.unfake();
    Log.unfake();
    MagicApp.reset();
    Magic.flush();
  });

  test('a wrong code does not sign a guest out', () async {
    await Auth.login({
      'token': 'guest-token',
    }, MagicStarterAuthUser.fromMap({'id': 7, 'is_guest': true}));
    final MagicStarterOtpController controller = MagicStarterOtpController();
    addTearDown(controller.dispose);

    await controller.verifyOtp(email: 'ayse@example.com', code: '000000');

    expect(Auth.check(), isTrue);
    expect(await Auth.getToken(), 'guest-token');
    expect(controller.lastFailure, MagicStarterOtpFailure.invalidCode);
    expect(controller.rxStatus.message, 'The code is invalid.');
    expect(received, hasLength(1));
    expect(received.single.value('accept-language'), isNotNull);
  });

  test('a guest verifies through the adapter the app configured, which '
      'stays open', () async {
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
    await Auth.login({
      'token': 'guest-token',
    }, MagicStarterAuthUser.fromMap({'id': 7, 'is_guest': true}));
    final MagicStarterOtpController controller = MagicStarterOtpController();
    addTearDown(controller.dispose);

    await controller.verifyOtp(email: 'ayse@example.com', code: '000000');

    expect(clients, 1);
    expect(controller.lastFailure, MagicStarterOtpFailure.invalidCode);

    // The shared adapter still serves the facade driver.
    final MagicResponse later = await facade.get('/auth/user');

    expect(later.statusCode, 401);
    expect(clients, 1);
  });

  test(
    'a guest claim goes out through the adapter the app configured',
    () async {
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
    },
  );
}
