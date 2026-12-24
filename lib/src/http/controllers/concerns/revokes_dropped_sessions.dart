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

/// Posts a public sign-in request, one that asks for a session instead of using
/// the open one.
///
/// A guest is signed in while it signs in to an account, and magic's
/// `AuthInterceptor` would read the 401 of a refused attempt as the end of that
/// session and sign the guest out. A device that holds a session therefore
/// posts on [driver] without the app's interceptors, keeping the locale
/// headers: the server words the refusal and sets up a new account by them.
///
/// A held token counts without its user: a start that could not load the user
/// keeps the token, and a refusal would delete it all the same.
///
/// Only a [DioNetworkDriver] is stepped around. Anything else bound as the
/// network driver, `Http.fake()` above all, is what the app means to send by.
Future<MagicResponse> postPublicSignIn(
  String path,
  Map<String, dynamic> data, {
  NetworkDriver Function() driver = bareNetworkDriver,
}) {
  final Guard guard = Auth.guard();
  final bool holdsSession =
      Auth.check() ||
      (guard is BaseGuard && (guard.cachedToken ?? '').isNotEmpty);
  if (!holdsSession ||
      Magic.make<NetworkDriver>('network') is! DioNetworkDriver) {
    return Http.post(path, data: data);
  }

  final NetworkDriver bare = driver()
    ..addInterceptor(LocalizationInterceptor());

  return bare.post(path, data: data);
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
