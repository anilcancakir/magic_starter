import 'dart:async';

import 'package:magic/magic.dart';

/// The endpoint that revokes the token presenting it, on the
/// `magic-starter-laravel` API.
const String sessionRevokePath = '/auth/logout';

/// Revokes the token a dropped sign-in answer [body] carries, without waiting.
///
/// A body without one, as a two-factor challenge, sends nothing. Best effort:
/// a refusal or a transport failure is logged under [owner] by status or type
/// only, never with the token. The request presents that token on [driver],
/// which has to carry none of the app's interceptors ([bareNetworkDriver]):
/// magic's `AuthInterceptor` would write the open session's bearer over it.
void revokeDroppedSession(
  Map<String, dynamic> body, {
  required NetworkDriver Function() driver,
  required String owner,
}) {
  final Object? data = body['data'];
  final Object? token = data is Map<String, dynamic> ? data['token'] : null;
  if (token is! String || token.isEmpty) return;

  unawaited(_revokeToken(token, driver: driver, owner: owner));
}

Future<void> _revokeToken(
  String token, {
  required NetworkDriver Function() driver,
  required String owner,
}) async {
  // Nobody awaits this, so the config read sits inside the `try` too.
  try {
    final String header = Config.get<String>(
      'auth.token.header',
      'Authorization',
    )!;
    final String prefix = Config.get<String>('auth.token.prefix', 'Bearer')!;

    final MagicResponse response = await driver().post(
      sessionRevokePath,
      headers: {header: '$prefix $token'},
    );
    if (!response.successful) {
      Log.info(
        '[$owner] a dropped session token was not revoked '
        '(${response.statusCode}).',
      );
    }
  } catch (error) {
    Log.info(
      '[$owner] a dropped session token was not revoked '
      '(${error.runtimeType}).',
    );
  }
}

/// A driver on the facade driver's origin, timeout, default headers and HTTP
/// adapter, with none of its interceptors; from `network.drivers.api` when the
/// facade driver is not a [DioNetworkDriver].
///
/// The adapter is where an app pins its certificate or trusts a private CA. It
/// stays the facade's, so nothing may close this driver's Dio.
NetworkDriver bareNetworkDriver() {
  final NetworkDriver facade = Magic.make<NetworkDriver>('network');
  if (facade is DioNetworkDriver) {
    final DioNetworkDriver bare = DioNetworkDriver(
      baseUrl: facade.baseUrl,
      timeout: facade.timeout,
      defaultHeaders: facade.defaultHeaders,
    );
    facade.configureDriver((source) {
      bare.configureDriver(
        (target) => target.httpClientAdapter = source.httpClientAdapter,
      );
    });

    return bare;
  }

  final Map<String, dynamic> config =
      Config.get<Map<String, dynamic>>('network.drivers.api') ?? {};

  return DioNetworkDriver(
    baseUrl: config['base_url'] as String? ?? '',
    timeout: config['timeout'] as int? ?? 10000,
    defaultHeaders: Map<String, String>.from(
      config['headers'] as Map? ?? const <String, String>{},
    ),
  );
}
