import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Records the requests the `Http` driver's interceptors see.
class _SeenByFacade extends MagicNetworkInterceptor {
  final List<String> paths = [];

  @override
  dynamic onRequest(MagicRequest request) {
    paths.add(request.url);

    return request;
  }
}

/// Real sockets to a loopback server behind magic's own `AuthInterceptor` and
/// `BearerTokenGuard`, so the 401 of a refused attempt is read the way an app
/// reads it.
void main() {
  // A sign-in offers the typed credentials for saving, which needs the binding,
  // and the binding answers every HttpClient with a canned 400.
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  late HttpServer api;
  late List<({String path, HttpHeaders headers, Object? body})> received;
  late DioNetworkDriver facade;
  late _SeenByFacade seen;
  late MagicResponse Function(String path) answer;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    Config.set('magic_starter.features.guest_auth', true);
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
    MagicStarterServiceProvider(MagicApp.instance).register();
    MagicStarterGuestClaim.instance = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.textInput, (_) async => null);

    received = [];
    answer = (_) => MagicResponse(
      statusCode: 401,
      data: <String, dynamic>{'message': 'These credentials do not match.'},
    );
    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((HttpRequest request) async {
      final String text = await utf8.decoder.bind(request).join();
      received.add((
        path: request.uri.path,
        headers: request.headers,
        body: text.isEmpty ? null : jsonDecode(text),
      ));
      final MagicResponse reply = answer(request.uri.path);
      request.response
        ..statusCode = reply.statusCode
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(reply.data));
      await request.response.close();
    });

    facade = DioNetworkDriver(
      baseUrl: 'http://${api.address.address}:${api.port}',
      timeout: 5000,
    );
    seen = _SeenByFacade();
    facade
      ..addInterceptor(AuthInterceptor())
      ..addInterceptor(seen);
    Magic.singleton('network', () => facade);
  });

  tearDown(() async {
    await api.close(force: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.textInput, null);
    MagicStarterGuestClaim.instance = null;
    Vault.unfake();
    Log.unfake();
    MagicApp.reset();
    Magic.flush();
  });

  Future<void> signInAsGuest() => Auth.login({
    'token': 'guest-token',
  }, MagicStarterAuthUser.fromMap({'id': 7, 'is_guest': true}));

  MagicStarterAuthController newController() {
    final MagicStarterAuthController controller = MagicStarterAuthController();
    addTearDown(controller.dispose);

    return controller;
  }

  Future<void> signIn(MagicStarterAuthController controller) =>
      controller.doLogin(email: 'ayse@example.com', password: 'wrong');

  Future<void> answerChallenge(MagicStarterAuthController controller) =>
      controller.doTwoFactorChallenge(
        twoFactorToken: 'challenge',
        code: '000000',
      );

  Future<void> register(MagicStarterAuthController controller) =>
      controller.doRegister(
        name: 'Ayse',
        email: 'ayse@example.com',
        password: 'Password1',
        passwordConfirmation: 'Password1',
      );

  final Map<String, Future<void> Function(MagicStarterAuthController)>
  attempts = {
    '/auth/login': signIn,
    '/auth/two-factor-challenge': answerChallenge,
    '/auth/register': register,
  };

  for (final MapEntry(key: path, value: attempt) in attempts.entries) {
    test('a refused $path does not sign a guest out', () async {
      await signInAsGuest();
      final MagicStarterAuthController controller = newController();

      await attempt(controller);

      expect(Auth.check(), isTrue);
      expect(await Auth.getToken(), 'guest-token');
      expect(Auth.id(), 7);
      expect(controller.rxStatus.message, 'These credentials do not match.');
      expect(received.map((r) => r.path), [path]);
      expect(received.single.headers.value('authorization'), isNull);
      expect(received.single.headers.value('accept-language'), isNotNull);
      expect(seen.paths, isEmpty);
    });

    test('a refused $path keeps a session whose user never loaded', () async {
      // A start with the API down and no cached user holds the token alone.
      await signInAsGuest();
      await Vault.delete('auth_user');
      Auth.manager.forgetGuards();
      final MagicResponse Function(String path) refusal = answer;
      answer = (_) => MagicResponse(
        statusCode: 503,
        data: <String, dynamic>{'message': 'Down.'},
      );
      await Auth.restore();
      expect(Auth.check(), isFalse);
      received.clear();
      seen.paths.clear();
      answer = refusal;

      await attempt(newController());

      expect(await Auth.getToken(), 'guest-token');
      expect(received.map((r) => r.path), [path]);
      expect(received.single.headers.value('authorization'), isNull);
      expect(seen.paths, isEmpty);
    });

    test('a signed-out $path goes through the Http driver', () async {
      final MagicStarterAuthController controller = newController();

      await attempt(controller);

      expect(seen.paths, [path]);
      expect(controller.isError, isTrue);
    });

    test('Http.fake() answers $path, signed out or a guest', () async {
      final FakeNetworkDriver fake = Http.fake({
        path.substring(1): Http.response({'message': 'Faked refusal.'}, 401),
      });
      final MagicStarterAuthController controller = newController();

      await attempt(controller);
      await signInAsGuest();
      await attempt(controller);

      expect(fake.recorded, hasLength(2));
      expect(received, isEmpty);
      expect(controller.rxStatus.message, 'Faked refusal.');
    });

    test('a right $path ends in the account and claims the guest', () async {
      await signInAsGuest();
      answer = (String requested) => MagicResponse(
        statusCode: 200,
        data: <String, dynamic>{
          'data': <String, dynamic>{
            'token': 'account-token',
            'user': <String, dynamic>{'id': 8, 'is_guest': false},
          },
        },
      );
      // The hook hears only the claim the sign-in started by itself.
      final Completer<GuestClaimOutcome> claimed = Completer();
      MagicStarter.useGuestClaimed(
        (GuestClaimOutcome outcome) async => claimed.complete(outcome),
      );
      final MagicStarterAuthController controller = newController();

      await attempt(controller);

      expect(
        await claimed.future.timeout(const Duration(seconds: 5)),
        GuestClaimOutcome.claimed,
      );
      expect(await Auth.getToken(), 'account-token');
      expect(Auth.id(), 8);
      expect(controller.isSuccess, isTrue);
      expect(received.map((r) => r.path), [path, MagicStarterGuestClaim.path]);
      expect(received.last.body, {'guest_token': 'guest-token'});
      expect(
        received.last.headers.value('authorization'),
        'Bearer account-token',
      );
    });
  }
}
