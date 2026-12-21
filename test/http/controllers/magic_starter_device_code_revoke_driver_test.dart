import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Stands in for what an app's facade driver carries: an interceptor that
/// writes the open session's bearer, the way magic's `AuthInterceptor` does,
/// and records every request it sees, the way a devtools recorder does.
class _SessionInterceptor extends MagicNetworkInterceptor {
  final List<String> seen = [];

  @override
  dynamic onRequest(MagicRequest request) {
    seen.add(request.url);
    request.headers['Authorization'] = 'Bearer open-session-token';

    return request;
  }
}

/// Real sockets to a loopback server, so this file never initialises the test
/// binding: its `HttpClient` override answers every request with a canned 400.
void main() {
  late HttpServer api;
  late Completer<HttpHeaders> revoked;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    setUpMagicStarterForTests();
    Config.set('magic_starter.features.device_code', true);
    Config.set('magic_starter.features.device_code_signed_in', true);
    Log.fake();
    Auth.fake(user: MagicStarter.createUser({'id': 'user-bob', 'name': 'Bob'}));

    revoked = Completer<HttpHeaders>();
    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((HttpRequest request) async {
      await utf8.decoder.bind(request).join();
      final Object body = switch (request.uri.path) {
        '/auth/device/code' => {
          'device_code': 'dvc_code',
          'user_code': 'BCDF-GHJK',
          'verification_uri': 'https://watchools.com/device',
          'verification_uri_complete':
              'https://watchools.com/device?code=BCDFGHJK',
          'expires_in': 600,
          'interval': 1,
        },
        '/auth/device/token' => {
          'data': {
            'token': '42|dropped',
            'user': {'id': 'user-ada', 'name': 'Ada'},
          },
        },
        _ => <String, dynamic>{},
      };
      if (request.uri.path == '/auth/logout' && !revoked.isCompleted) {
        revoked.complete(request.headers);
      }
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    });
  });

  tearDown(() async {
    await api.close(force: true);
    Auth.unfake();
    Log.unfake();
    MagicApp.reset();
    Magic.flush();
  });

  test('revokes a dropped session on its own bearer, past the facade '
      'interceptors', () async {
    // 1. The facade driver an app boots with, carrying the open session's
    //    bearer interceptor.
    final DioNetworkDriver facade = DioNetworkDriver(
      baseUrl: 'http://${api.address.address}:${api.port}',
      timeout: 5000,
      defaultHeaders: {'Accept': 'application/json'},
    );
    final _SessionInterceptor interceptor = _SessionInterceptor();
    facade.addInterceptor(interceptor);
    Magic.singleton('network', () => facade);

    // 2. A held session: the code is issued, polled once a second and
    //    approved.
    final MagicStarterDeviceCodeController controller =
        MagicStarterDeviceCodeController();
    final Completer<void> held = Completer<void>();
    controller.addListener(() {
      if (controller.status == MagicStarterDeviceCodeStatus.signedIn &&
          !held.isCompleted) {
        held.complete();
      }
    });
    await controller.start();
    await held.future.timeout(const Duration(seconds: 10));
    interceptor.seen.clear();

    // 3. Dropping it revokes the held token, not the open session's.
    controller.cancel();
    final HttpHeaders headers = await revoked.future.timeout(
      const Duration(seconds: 10),
    );

    expect(headers.value('authorization'), 'Bearer 42|dropped');
    expect(interceptor.seen, isEmpty);

    controller.dispose();
  });
}
